import {verifyFirebaseIdentity} from './auth.mjs';
import {Firestore, timestamp, geoPoint} from './firestore.mjs';
import {Cloudinary,photoId} from './cloudinary.mjs';
import validation from '../../functions/validation.js';
import {tripRequest} from './trip_services.mjs';
import {packingShareRequest} from './packing_sharing.mjs';
import {planShareRequest} from './plan_sharing.mjs';
import {AvatarImages,profileAvatarRequest,cleanupAvatars} from './profile_avatar.mjs';

class ApiError extends Error { constructor(status,code,message) { super(message); this.status=status; this.code=code; } }
const fail = (status,code,message) => {throw new ApiError(status,code,message);};
function configured(env) { return !!(env.CLOUDINARY_API_KEY && env.CLOUDINARY_API_SECRET && env.FIREBASE_SERVICE_ACCOUNT); }
const sameInput = (a,b) => Object.keys(b).every((key)=>a?.[key] === b[key]);
async function body(request) {
  if (!request.headers.get('Content-Type')?.startsWith('application/json')) fail(415,'invalid-argument','Send JSON.');
  const reader = request.body?.getReader();
  if (!reader) fail(400,'invalid-argument','Missing request.');
  let length=0; const chunks=[];
  for (;;) {
    const {done,value}=await reader.read(); if (done) break;
    length+=value.byteLength;
    if (length>16384) {await reader.cancel();fail(413,'invalid-argument','Request is too large.');}
    chunks.push(value);
  }
  const bytes = new Uint8Array(length); let offset=0;
  for (const chunk of chunks) {bytes.set(chunk,offset);offset+=chunk.length;}
  try {return JSON.parse(new TextDecoder().decode(bytes));} catch {fail(400,'invalid-argument','Invalid JSON.');}
}
async function activeUser(tx,uid) {
  const [user,deleting]=await Promise.all([tx.get(`users/${uid}`),tx.get(`account_deletions/${uid}`)]);
  if (!user || deleting) fail(403,'failed-precondition','An active profile is required.');
}

export function createWorker(dependencies = {}) {
  return {
    async fetch(request,env) {
      const headers = {'Content-Type':'application/json','Cache-Control':'no-store',
        'Access-Control-Allow-Origin':env.ALLOWED_ORIGIN||`https://${env.FIREBASE_PROJECT_ID}.web.app`,
        'Access-Control-Allow-Headers':'Authorization,Content-Type','Access-Control-Allow-Methods':'POST,GET,OPTIONS','Vary':'Origin'};
      const json = (data,status=200)=>new Response(JSON.stringify(data),{status,headers});
      try {
        if (request.method === 'OPTIONS') return new Response(null,{status:204,headers});
        const path = new URL(request.url).pathname;
        if (path === '/health' && request.method === 'GET') return json({ready:configured(env),cloudName:env.CLOUDINARY_CLOUD_NAME,projectId:env.FIREBASE_PROJECT_ID,version:2,profilePhotos:configured(env)});
        const tripPath=path==='/v1/plans/locations'||path==='/v1/plans/route';
        const packingPath=/^\/v1\/packing\/(share|remove|update|begin-delete)$/.test(path);
        const planSharingPath=/^\/v1\/plan-sharing\/(share|remove|delete)$/.test(path);
        const avatarPath=path==='/v1/profile/avatar'||path==='/v1/profile/avatar/read';
        if (request.method !== 'POST' || !(avatarPath || planSharingPath || packingPath || tripPath || path === '/v1/places/begin' || /^\/v1\/places\/[A-Za-z0-9]{20}\/publish$/.test(path))) return json({error:{code:'not-found',message:'Not found.'}},404);
        if (!configured(env)) fail(503,'unavailable','Photo upload setup is incomplete.');
        const authorization = request.headers.get('Authorization')||'';
        if (!authorization.startsWith('Bearer ') || authorization.length > 8192) fail(401,'unauthenticated','Sign in first.');
        let identity;
        try {identity=await (dependencies.verify||verifyFirebaseIdentity)(authorization.slice(7),env.FIREBASE_PROJECT_ID);}
        catch {fail(401,'unauthenticated','Please sign in again.');}
        const uid=typeof identity==='string'?identity:identity.uid;
        const actorPhone=typeof identity==='string'?null:identity.phoneNumber;
        const db=dependencies.db||new Firestore(env);
        if(avatarPath) {
          const result=await profileAvatarRequest(path,request,{db,uid,fail,
            images:dependencies.avatars||new AvatarImages(env,dependencies.transport),
            input:path.endsWith('/read')?await body(request):null,now:dependencies.now});
          return result.bytes?new Response(result.bytes,{headers:{...headers,'Content-Type':'image/jpeg',
            'X-Content-Type-Options':'nosniff'}}):json(result);
        }
        if(planSharingPath)return json(await planShareRequest(path,await body(request),{
          db,uid,actorPhone,env,fail,lookup:dependencies.lookupFriend,transport:dependencies.transport,
        }));
        if(packingPath)return json(await packingShareRequest(path,await body(request),{
          db,uid,actorPhone,env,fail,lookup:dependencies.lookupFriend,transport:dependencies.transport,
        }));
        if(tripPath) return json(await tripRequest(path,await body(request),{db,uid,env,fail,transport:dependencies.transport,now:dependencies.now}));
        const images=dependencies.images||new Cloudinary(env);
        if (path === '/v1/places/begin') {
          const input = await body(request); let place;
          try {place=validation.placeInput(input);} catch {fail(400,'invalid-argument','Check your place details and photo count.');}
          const id=input.requestId;
          const state=await db.transaction(async (tx)=>{
            const [draft,published,counter]=await Promise.all([
              tx.get(`place_drafts/${id}`),tx.get(`places/${id}`),tx.get(`upload_limits/${uid}`),activeUser(tx,uid),
            ]);
            if (draft) {
              if (draft.ownerUid !== uid) fail(403,'permission-denied','Upload unavailable.');
              if (draft.mediaProvider !== 'cloudinary' || !sameInput(draft.input,place)) fail(409,'failed-precondition','Retry the original submission, or start a new one.');
              if (published) return {published:true,retry:true};
              if (new Date(draft.expiresAt.$timestamp).getTime() < Date.now()) fail(409,'failed-precondition','Upload expired. Start a new submission.');
              return {published:false,retry:true};
            }
            if (published) fail(409,'already-exists','This submission has finished.');
            const day=new Date().toISOString().slice(0,10);
            const count=counter?.day === day ? counter.count : 0;
            if (count>=10) fail(429,'resource-exhausted','Daily place limit reached.');
            tx.set(`upload_limits/${uid}`,{day,count:count+1});
            tx.set(`place_drafts/${id}`,{...place,input:place,ownerUid:uid,mediaProvider:'cloudinary',status:'uploading',
              createdAt:timestamp(),expiresAt:timestamp(new Date(Date.now()+86400000).toISOString())});
            tx.set(`place_owners/${id}`,{ownerUid:uid,createdAt:timestamp()});
            return {published:false,retry:false};
          });
          if (state.published) return json({placeId:id,published:true});
          const uploads=[];
          for (let index=0;index<place.imageCount;index++) {
            const existing=state.retry ? await images.resource(photoId(id,index)) : null;
            if (existing && !images.valid(existing,photoId(id,index))) fail(409,'failed-precondition','A photo is invalid. Start a new submission.');
            uploads.push(existing ? {index,uploaded:true} : await images.authorize(id,index));
          }
          return json({placeId:id,published:false,cloudName:env.CLOUDINARY_CLOUD_NAME,uploads});
        }
        await body(request);
        const id=path.split('/')[3];
        const draft=await db.get(`place_drafts/${id}`);
        if (!draft || draft.ownerUid!==uid || draft.mediaProvider!=='cloudinary') fail(403,'permission-denied','Upload unavailable.');
        // Perform authorization before spending Cloudinary Admin API quota.
        await activeUser({get:(path)=>db.get(path)},uid);
        if (new Date(draft.expiresAt.$timestamp).getTime()<Date.now()) fail(409,'failed-precondition','Upload expired.');
        const imageUrls=[];
        for (let index=0;index<draft.imageCount;index++) {
          const publicId=photoId(id,index);
          const resource=await images.resource(publicId);
          if (!images.valid(resource,publicId)) fail(409,'failed-precondition','Complete all photo uploads before publishing.');
          imageUrls.push(images.url(resource));
        }
        await db.transaction(async (tx)=>{
          const [current,published]=await Promise.all([tx.get(`place_drafts/${id}`),tx.get(`places/${id}`),activeUser(tx,uid)]);
          if (!current || current.ownerUid!==uid) fail(403,'permission-denied','Upload unavailable.');
          if (published) return;
          if (new Date(current.expiresAt.$timestamp).getTime()<Date.now()) fail(409,'failed-precondition','Upload expired.');
          const place=validation.publicPlace(current,[],timestamp(),geoPoint(current.latitude,current.longitude));
          delete place.thumbnailPath;
          tx.set(`places/${id}`,{...place,imageUrls,thumbnailUrl:imageUrls[0]});
          tx.set(`place_drafts/${id}`,{...current,status:'published'});
        });
        return json({placeId:id,published:true});
      } catch (error) {
        return json({error:{code:error instanceof ApiError ? error.code : 'unavailable',
          message:error instanceof ApiError ? error.message : 'The service could not finish. Please retry.',
          ...(!(error instanceof ApiError) && new URL(request.url).pathname.startsWith('/v1/profile/')
            ? {reason:typeof error.reason==='string'&&/^avatar-[a-z0-9-]+$/.test(error.reason)?error.reason:
              Number.isInteger(error.status)?`backend-http-${error.status}`:'backend-error'}:{}),
          ...(!(error instanceof ApiError) && new URL(request.url).pathname.startsWith('/v1/plans/')
            ? {reason:Number.isInteger(error.status)?`backend-http-${error.status}`:'backend-error'} : {})}},
          error instanceof ApiError ? error.status : 503);
      }
    },
    async scheduled(event,env,ctx) {
      if (!configured(env)) return;
      const db=dependencies.db||new Firestore(env), images=dependencies.images||new Cloudinary(env);
      if(typeof db.avatarChecks==='function')await cleanupAvatars(db,dependencies.avatars||new AvatarImages(env,dependencies.transport),dependencies.now);
      for (const draft of await db.expiredDrafts()) {
        if (draft.mediaProvider!=='cloudinary') continue;
        // Let every previously issued one-hour Cloudinary signature expire
        // before removing orphan assets, so a late upload cannot recreate them.
        if (new Date(draft.expiresAt.$timestamp).getTime()>=Date.now()-2*3600000) continue;
        const published=await db.get(`places/${draft.id}`);
        if (!published) for (let index=0;index<draft.imageCount;index++) await images.destroy(photoId(draft.id,index));
        await db.transaction(async(tx)=>{
          const current=await tx.get(`place_drafts/${draft.id}`);
          if (!current || new Date(current.expiresAt.$timestamp).getTime()>=Date.now()-2*3600000) return;
          tx.delete(`place_drafts/${draft.id}`);
          if (!published) tx.delete(`place_owners/${draft.id}`);
        });
      }
    },
  };
}
export default createWorker();
