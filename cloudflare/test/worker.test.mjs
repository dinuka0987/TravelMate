import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {generateKeyPair,exportJWK,SignJWT,createLocalJWKSet} from 'jose';
import {verifyFirebaseIdentity,verifyFirebaseToken} from '../src/auth.mjs';
import {createWorker} from '../src/index.mjs';
import {Cloudinary,photoId,incomingTransformation} from '../src/cloudinary.mjs';
import {fields,object,timestamp,geoPoint} from '../src/firestore.mjs';

const env={FIREBASE_PROJECT_ID:'demo-travelmate',CLOUDINARY_CLOUD_NAME:'euivpndz',CLOUDINARY_API_KEY:'public-key',
  CLOUDINARY_API_SECRET:'test-secret',FIREBASE_SERVICE_ACCOUNT:'test-only'};
const input={requestId:'a'.repeat(20),name:'Ella',description:'A place in the hills.',category:'Mountain',
  address:'Ella',city:'Badulla',country:'Sri Lanka',latitude:6.8,longitude:81,imageCount:2};

class MemoryDB {
  constructor() {this.docs=new Map([['users/alice',{displayName:'Private name'}],['users/bob',{displayName:'Other name'}]]);}
  async get(path) {return structuredClone(this.docs.get(path)||null);}
  async transaction(callback) {
    const writes=[];
    const result=await callback({get:(path)=>this.get(path),set:(path,data)=>writes.push([path,data]),delete:(path)=>writes.push([path,null])});
    for (const [path,data] of writes) {if(data===null)this.docs.delete(path);else this.docs.set(path,structuredClone(data));}
    return result;
  }
  async expiredDrafts() {return [...this.docs].filter(([path,data])=>path.startsWith('place_drafts/')&&new Date(data.expiresAt.$timestamp)<new Date()).map(([path,data])=>({id:path.split('/')[1],...data}));}
}
class MemoryImages extends Cloudinary {
  constructor() {super(env);this.resources=new Map();this.deleted=[];}
  async resource(id) {return this.resources.get(id)||null;}
  async destroy(id) {this.deleted.push(id);this.resources.delete(id);}
  add(id) {this.resources.set(id,{public_id:id,version:123,resource_type:'image',type:'upload',format:'jpg',bytes:500,width:400,height:300});}
}
function harness() {
  const db=new MemoryDB(), images=new MemoryImages();
  const worker=createWorker({db,images,verify:async(token)=>{if(!['alice','bob'].includes(token))throw new Error('invalid');return token;}});
  async function call(path,data,user='alice',configuration=env) {
    const response=await worker.fetch(new Request('https://worker.test'+path,{
      method:'POST',headers:{'Content-Type':'application/json',...(user?{Authorization:`Bearer ${user}`}:{})},body:JSON.stringify(data),
    }),configuration);
    return {status:response.status,data:await response.json()};
  }
  return {db,images,worker,call};
}

test('signed upload parameters bind neutral IDs, metadata stripping and no-overwrite without exposing secrets',async()=>{
  const cloud=new Cloudinary(env);
  const authorization=await cloud.authorize(input.requestId,0);
  const {signature,api_key,...parameters}=authorization.fields;
  const expected=Object.keys(parameters).sort().map((key)=>`${key}=${parameters[key]}`).join('&')+env.CLOUDINARY_API_SECRET;
  assert.equal(signature,createHash('sha1').update(expected).digest('hex'));
  assert.equal(parameters.public_id,photoId(input.requestId,0));
  assert.equal(parameters.transformation,incomingTransformation);
  assert.equal(parameters.overwrite,false);
  assert.ok(!JSON.stringify(authorization).includes('test-secret'));
  assert.ok(!JSON.stringify(authorization).includes('alice'));
});

test('missing credentials/auth, author injection and foreign ownership are denied',async()=>{
  const {call}=harness();
  assert.equal((await call('/v1/places/begin',input,'alice',{})).status,503);
  assert.equal((await call('/v1/places/begin',input,null)).status,401);
  assert.equal((await call('/v1/places/begin',input,'invalid')).status,401);
  assert.equal((await call('/v1/places/begin',{...input,ownerUid:'alice'})).status,400);
  assert.equal((await call('/v1/places/begin',input)).status,200);
  assert.equal((await call('/v1/places/begin',input,'bob')).status,403);
  assert.equal((await call(`/v1/places/${input.requestId}/publish`,{},'bob')).status,403);
});

test('complete upload workflow is idempotent and publishes only anonymous verified image URLs',async()=>{
  const {db,images,call}=harness();
  const first=await call('/v1/places/begin',input);
  assert.equal(first.data.uploads.length,2);
  assert.equal(db.docs.get('upload_limits/alice').count,1);
  assert.equal((await call(`/v1/places/${input.requestId}/publish`,{})).status,409);
  images.add(photoId(input.requestId,0));
  const retry=await call('/v1/places/begin',input);
  assert.equal(retry.data.uploads[0].uploaded,true);
  assert.equal(db.docs.get('upload_limits/alice').count,1);
  images.add(photoId(input.requestId,1));
  assert.equal((await call(`/v1/places/${input.requestId}/publish`,{})).status,200);
  assert.equal((await call('/v1/places/begin',input)).data.published,true);
  const place=db.docs.get(`places/${input.requestId}`);
  assert.equal(place.imageUrls.length,2);
  assert.equal(place.status,'active');
  assert.ok(place.imageUrls.every((url)=>url.startsWith('https://res.cloudinary.com/euivpndz/image/upload/')));
  assert.ok(!JSON.stringify(place).includes('alice'));
  assert.ok(!JSON.stringify(place).includes('Private name'));
  assert.equal(db.docs.get(`place_owners/${input.requestId}`).ownerUid,'alice');
});

test('invalid Cloudinary resources, daily quotas and account deletion block publishing',async()=>{
  const {db,images,call}=harness();
  db.docs.set('upload_limits/alice',{day:new Date().toISOString().slice(0,10),count:10});
  assert.equal((await call('/v1/places/begin',input)).status,429);
  db.docs.delete('upload_limits/alice');
  await call('/v1/places/begin',input);
  for(let index=0;index<2;index++)images.add(photoId(input.requestId,index));
  images.resources.get(photoId(input.requestId,0)).format='svg';
  assert.equal((await call(`/v1/places/${input.requestId}/publish`,{})).status,409);
  images.add(photoId(input.requestId,0));
  db.docs.set('account_deletions/alice',{startedAt:timestamp()});
  assert.equal((await call(`/v1/places/${input.requestId}/publish`,{})).status,403);
  assert.equal((await call('/v1/places/begin',{...input,requestId:'b'.repeat(20)})).status,403);
});

test('cleanup removes abandoned images and private drafts but retains published community photos',async()=>{
  const {db,images,call,worker}=harness();
  await call('/v1/places/begin',input);
  const expired=timestamp(new Date(Date.now()-3*3600000).toISOString());
  db.docs.get(`place_drafts/${input.requestId}`).expiresAt=expired;
  images.add(photoId(input.requestId,0));
  await worker.scheduled({},env,{});
  assert.equal(db.docs.has(`place_drafts/${input.requestId}`),false);
  assert.equal(images.deleted.length,2);
  assert.equal(db.docs.has(`place_owners/${input.requestId}`),false);
  const publishedId='b'.repeat(20);
  await call('/v1/places/begin',{...input,requestId:publishedId});
  for(let index=0;index<2;index++)images.add(photoId(publishedId,index));
  await call(`/v1/places/${publishedId}/publish`,{});
  db.docs.get(`place_drafts/${publishedId}`).expiresAt=expired;
  await worker.scheduled({},env,{});
  assert.equal(images.deleted.length,2);
  assert.equal(images.resources.has(photoId(publishedId,0)),true);
  assert.equal(db.docs.has(`place_owners/${publishedId}`),true);
});

test('Firebase verification rejects wrong project, future auth time and forged tokens',async()=>{
  const {privateKey,publicKey}=await generateKeyPair('RS256');
  const jwk=await exportJWK(publicKey);jwk.kid='test-key';
  const resolver=createLocalJWKSet({keys:[jwk]});
  const make=(audience='demo-travelmate',auth_time=Math.floor(Date.now()/1000))=>new SignJWT({auth_time,phone_number:'+447700900111'})
    .setProtectedHeader({alg:'RS256',kid:'test-key'}).setIssuer('https://securetoken.google.com/demo-travelmate')
    .setAudience(audience).setSubject('alice').setIssuedAt().setExpirationTime('1h').sign(privateKey);
  assert.equal(await verifyFirebaseToken(await make(),'demo-travelmate',resolver),'alice');
  assert.deepEqual(await verifyFirebaseIdentity(await make(),'demo-travelmate',resolver),{uid:'alice',phoneNumber:'+447700900111'});
  await assert.rejects(verifyFirebaseToken(await make('another-project'),'demo-travelmate',resolver));
  await assert.rejects(verifyFirebaseToken(await make('demo-travelmate',Date.now()/1000+500),'demo-travelmate',resolver));
  await assert.rejects(verifyFirebaseToken('invalid','demo-travelmate',resolver));
});

test('Firestore encoding retains timestamps, coordinate types and URL arrays',()=>{
  const data={name:'Ella',location:geoPoint(6.8,81),createdAt:timestamp('2026-11-21T00:00:00.000Z'),
    imageUrls:['https://res.cloudinary.com/euivpndz/image/upload/photo.jpg'],imageCount:2,active:true};
  assert.deepEqual(object(fields(data)),data);
});
