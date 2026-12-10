import {signature} from './cloudinary.mjs';
import {timestamp} from './firestore.mjs';

const maxBytes=5*1024*1024;
const marker=/^cloudinary:avatar:[a-f0-9]{32}:([1-9][0-9]{0,15})$/;
export async function avatarId(env,uid) {
  const hash=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(`${env.FIREBASE_PROJECT_ID}:${uid}`));
  return 'travelmate/avatars/'+[...new Uint8Array(hash)].map(n=>n.toString(16).padStart(2,'0')).join('');
}
export async function deliverySignature(path,secret) {
  const hash=await crypto.subtle.digest('SHA-1',new TextEncoder().encode(path+secret));
  return btoa(String.fromCharCode(...new Uint8Array(hash))).replace(/\+/g,'-').replace(/\//g,'_').slice(0,8);
}
export class AvatarImages {
  constructor(env,transport=(...args)=>fetch(...args)) {this.env=env;this.transport=transport;}
  async upload(uid,bytes,mime) {
    const id=await avatarId(this.env,uid);
    const parameters={public_id:id,timestamp:Math.floor(Date.now()/1000),overwrite:true,invalidate:true,type:'authenticated',format:'jpg',
      transformation:'c_limit,w_512,h_512/f_jpg,fl_force_strip'};
    const form=new FormData();
    for(const [key,value] of Object.entries(parameters))form.set(key,String(value));
    form.set('api_key',this.env.CLOUDINARY_API_KEY);
    form.set('signature',await signature(parameters,this.env.CLOUDINARY_API_SECRET));
    form.set('file',new Blob([bytes],{type:mime}),'avatar');
    const response=await this.transport(`https://api.cloudinary.com/v1_1/${this.env.CLOUDINARY_CLOUD_NAME}/image/upload`,{
      method:'POST',body:form,signal:AbortSignal.timeout(45000)});
    if(!response.ok) {
      const detail=await response.json().catch(()=>({}));
      const message=typeof detail.error?.message==='string'?detail.error.message:'';
      const kind=message.includes('Invalid Signature')?'signature':message.includes('Unknown API key')?'key':
        message.includes('Invalid image')?'image':message.includes('Unknown API action')?'action':'request';
      const error=new Error('Avatar upload unavailable.');error.reason=`avatar-upload-${kind}-http-${response.status}`;throw error;
    }
    const resource=await response.json();
    if(resource.public_id!==id || resource.type!=='authenticated' || resource.resource_type!=='image' ||
      resource.format!=='jpg' || !Number.isSafeInteger(resource.version) || resource.version<1 ||
      !(resource.bytes>0&&resource.bytes<=maxBytes) || !(resource.width>0&&resource.width<=512) ||
      !(resource.height>0&&resource.height<=512)) {
      const error=new Error('Invalid avatar response.');
      error.reason=resource.type!=='authenticated'?'avatar-invalid-type':resource.format!=='jpg'?'avatar-invalid-format':'avatar-invalid-response';throw error;
    }
    return resource.version;
  }
  async read(uid,version) {
    const path=`${await avatarId(this.env,uid)}.jpg`;
    // Match the official SDK: sign the asset/transform path, while the
    // separate version segment provides cache busting after replacement.
    const signed=await deliverySignature(path,this.env.CLOUDINARY_API_SECRET);
    let response;
    try {
      response=await this.transport(`https://res.cloudinary.com/${this.env.CLOUDINARY_CLOUD_NAME}/image/authenticated/s--${signed}--/v${version}/${path}`,{
        redirect:'manual',signal:AbortSignal.timeout(15000)});
    } catch (_) {
      const error=new Error('Avatar request unavailable.');error.reason='avatar-read-transport';throw error;
    }
    if(!response.ok) {
      const error=new Error('Avatar unavailable.');error.reason=`avatar-read-http-${response.status}`;throw error;
    }
    const bytes=new Uint8Array(await response.arrayBuffer());
    if(!bytes.length||bytes.length>maxBytes) {
      const error=new Error('Invalid avatar size.');error.reason='avatar-read-size';throw error;
    }
    return bytes;
  }
  async destroy(uid) {
    const parameters={public_id:await avatarId(this.env,uid),type:'authenticated',invalidate:true,timestamp:Math.floor(Date.now()/1000)};
    const response=await this.transport(`https://api.cloudinary.com/v1_1/${this.env.CLOUDINARY_CLOUD_NAME}/image/destroy`,{
      method:'POST',body:new URLSearchParams({...parameters,api_key:this.env.CLOUDINARY_API_KEY,
        signature:await signature(parameters,this.env.CLOUDINARY_API_SECRET)}),signal:AbortSignal.timeout(15000)});
    if(!response.ok)throw new Error('Avatar cleanup unavailable.');
    const data=await response.json();
    if(!['ok','not found'].includes(data.result))throw new Error('Avatar cleanup incomplete.');
  }
}

async function active(get,uid,fail) {
  const [profile,deleting]=await Promise.all([get(`users/${uid}`),get(`account_deletions/${uid}`)]);
  if(!profile||deleting)fail(403,'permission-denied','An active profile is required.');
  return profile;
}
async function imageBytes(request,fail) {
  const mime=request.headers.get('Content-Type')?.split(';')[0];
  if(!['image/jpeg','image/png','image/webp'].includes(mime))fail(415,'invalid-argument','Choose a JPEG, PNG or WebP photo.');
  if(Number(request.headers.get('Content-Length'))>maxBytes)fail(413,'invalid-argument','Choose a photo smaller than 5 MB.');
  const reader=request.body?.getReader();
  if(!reader)fail(400,'invalid-argument','Choose a photo.');
  const chunks=[];let size=0;
  for(;;) {
    const {done,value}=await reader.read();if(done)break;
    size+=value.length;
    if(size>maxBytes){await reader.cancel();fail(413,'invalid-argument','Choose a photo smaller than 5 MB.');}
    chunks.push(value);
  }
  const bytes=new Uint8Array(size);let offset=0;
  for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.length;}
  const jpeg=size>=3&&bytes[0]===255&&bytes[1]===216&&bytes[2]===255;
  const png=size>=8&&[137,80,78,71,13,10,26,10].every((n,i)=>bytes[i]===n);
  const webp=size>=12&&String.fromCharCode(...bytes.slice(0,4))==='RIFF'&&String.fromCharCode(...bytes.slice(8,12))==='WEBP';
  if(!((mime==='image/jpeg'&&jpeg)||(mime==='image/png'&&png)||(mime==='image/webp'&&webp)))fail(400,'invalid-argument','Choose a valid photo.');
  return {bytes,mime};
}

export async function profileAvatarRequest(path,request,{db,uid,images,fail,input,now=Date.now}) {
  const profile=await active(p=>db.get(p),uid,fail);
  if(path.endsWith('/read')) {
    const match=typeof input?.photoPath==='string'&&marker.exec(input.photoPath);
    if(!match||input.photoPath!==profile.photoPath)fail(404,'not-found','Photo no longer available.');
    return {bytes:await images.read(uid,Number(match[1]))};
  }
  const {bytes,mime}=await imageBytes(request,fail);
  const lease=crypto.randomUUID(),counterPath=`avatar_limits/${uid}`;
  await db.transaction(async tx=>{
    const [counter]=await Promise.all([tx.get(counterPath),active(p=>tx.get(p),uid,fail)]);
    if(new Date(counter?.leaseUntil?.$timestamp||0).getTime()>now())fail(409,'failed-precondition','A photo is already uploading. Please wait.');
    const day=new Date(now()).toISOString().slice(0,10),count=counter?.day===day?counter.count:0;
    if(count>=10)fail(429,'resource-exhausted','Daily photo limit reached. Try again tomorrow.');
    tx.set(counterPath,{day,count:count+1,lease,leaseUntil:timestamp(new Date(now()+120000).toISOString()),
      checkAfter:timestamp(new Date(now()+86400000).toISOString())});
  });
  try {
    const version=await images.upload(uid,bytes,mime);
    const photoPath=`cloudinary:avatar:${crypto.randomUUID().replaceAll('-','')}:${version}`;
    await db.transaction(async tx=>{
      const [current,counter]=await Promise.all([active(p=>tx.get(p),uid,fail),tx.get(counterPath)]);
      if(counter?.lease!==lease)fail(409,'failed-precondition','Retry the photo upload.');
      tx.set(`users/${uid}`,{...current,photoPath,updatedAt:timestamp()});
    });
    return {photoPath};
  } finally {
    await db.transaction(async tx=>{
      const counter=await tx.get(counterPath);
      if(counter?.lease===lease)tx.set(counterPath,{...counter,lease:'',leaseUntil:timestamp(new Date(0).toISOString())});
    }).catch(()=>{});
  }
}

export async function cleanupAvatars(db,images,now=Date.now) {
  for(const entry of await db.avatarChecks()) {
    if(new Date(entry.leaseUntil?.$timestamp||0).getTime()>now())continue;
    const [profile,deleting]=await Promise.all([db.get(`users/${entry.id}`),db.get(`account_deletions/${entry.id}`)]);
    if(!profile||deleting) {
      await images.destroy(entry.id);
      await db.transaction(async tx=>{await tx.get(`avatar_limits/${entry.id}`);tx.delete(`avatar_limits/${entry.id}`);});
    } else {
      await db.transaction(async tx=>{
        const current=await tx.get(`avatar_limits/${entry.id}`);
        if(current)tx.set(`avatar_limits/${entry.id}`,{...current,checkAfter:timestamp(new Date(now()+86400000).toISOString())});
      });
    }
  }
}
