import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createWorker} from '../src/index.mjs';
import {AvatarImages,avatarId,deliverySignature,cleanupAvatars} from '../src/profile_avatar.mjs';

const env={FIREBASE_PROJECT_ID:'demo',CLOUDINARY_CLOUD_NAME:'euivpndz',CLOUDINARY_API_KEY:'test-key',CLOUDINARY_API_SECRET:'test-secret',FIREBASE_SERVICE_ACCOUNT:'configured'};
const jpeg=new Uint8Array([255,216,255,1,2,3]);
function harness() {
  const docs=new Map([['users/alice',{displayName:'Alice',email:'alice@example.com',photoPath:''}],['users/bob',{displayName:'Bob',photoPath:''}]]);
  const calls=[];
  const db={get:async path=>structuredClone(docs.get(path)||null),async transaction(fn){
    const writes=[];const result=await fn({get:db.get,set:(p,v)=>writes.push(()=>docs.set(p,structuredClone(v))),delete:p=>writes.push(()=>docs.delete(p))});
    writes.forEach(write=>write());return result;
  },avatarChecks:async()=>[...docs].filter(([p])=>p.startsWith('avatar_limits/')).map(([p,v])=>({id:p.split('/')[1],...v}))};
  const images={upload:async(uid,bytes,mime)=>{calls.push(['upload',uid,bytes.length,mime]);return 12345;},
    read:async(uid,version)=>{calls.push(['read',uid,version]);return jpeg;},destroy:async uid=>calls.push(['destroy',uid])};
  const worker=createWorker({db,avatars:images,verify:async token=>{if(token==='invalid')throw Error();return token;}});
  const call=(path,{uid='alice',bytes=jpeg,type='image/jpeg',input}={})=>worker.fetch(new Request('https://worker.test/v1/profile/avatar'+path,{
    method:'POST',headers:{...(uid?{Authorization:`Bearer ${uid}`} : {}),'Content-Type':input?'application/json':type},body:input?JSON.stringify(input):bytes}),env);
  return {docs,calls,db,images,call};
}

test('avatar upload is authenticated, private, size limited, and preserves profile fields',async()=>{
  const h=harness();
  assert.equal((await h.call('',{uid:null})).status,401);
  assert.equal((await h.call('',{uid:'invalid'})).status,401);
  assert.equal((await h.call('',{uid:'missing'})).status,403);
  assert.equal((await h.call('',{type:'text/plain'})).status,415);
  assert.equal((await h.call('',{bytes:new Uint8Array([1,2,3])})).status,400);
  assert.equal((await h.call('',{bytes:new Uint8Array(5*1024*1024+1)})).status,413);
  assert.equal(h.calls.length,0);
  const response=await h.call('');assert.equal(response.status,200);
  const {photoPath}=await response.json();
  assert.match(photoPath,/^cloudinary:avatar:[a-f0-9]{32}:12345$/);
  assert.equal(h.docs.get('users/alice').email,'alice@example.com');
  assert.equal(h.docs.get('users/alice').photoPath,photoPath);
  assert.equal(h.docs.get('users/bob').photoPath,'');
  const read=await h.call('/read',{input:{photoPath}});
  assert.equal(read.status,200);assert.equal(read.headers.get('Cache-Control'),'no-store');
  assert.deepEqual(new Uint8Array(await read.arrayBuffer()),jpeg);
  assert.equal((await h.call('/read',{uid:'bob',input:{photoPath}})).status,404);
  assert.equal((await h.call('/read',{input:{photoPath:'https://evil.test/avatar.jpg'}})).status,404);
  assert.deepEqual(h.calls.filter(c=>c[0]==='read'),[['read','alice',12345]]);
});

test('rate limits and upload leases stop duplicate uploads before image-service calls',async()=>{
  const h=harness();
  h.docs.set('avatar_limits/alice',{leaseUntil:{$timestamp:new Date(Date.now()+60000).toISOString()}});
  assert.equal((await h.call('')).status,409);
  h.docs.set('avatar_limits/alice',{day:new Date().toISOString().slice(0,10),count:10});
  assert.equal((await h.call('')).status,429);
  assert.equal(h.calls.length,0);
});

test('failed uploads retain the previous photo and release the upload lease',async()=>{
  const h=harness();h.docs.get('users/alice').photoPath='previous';
  h.images.upload=async()=>{throw Error('private upstream details');};
  const response=await h.call('');assert.equal(response.status,503);
  assert.ok(!(await response.text()).includes('private upstream details'));
  assert.equal(h.docs.get('users/alice').photoPath,'previous');
  assert.equal(h.docs.get('avatar_limits/alice').lease,'');
});

test('account deletion blocks reads and late upload completion; cleanup removes its private asset',async()=>{
  const h=harness();
  h.images.upload=async()=>{h.docs.set('account_deletions/alice',{started:true});return 12345;};
  assert.equal((await h.call('')).status,403);
  assert.equal(h.docs.get('users/alice').photoPath,'');
  assert.equal((await h.call('/read',{input:{photoPath:'previous'}})).status,403);
  await cleanupAvatars(h.db,h.images);
  assert.ok(h.calls.some(c=>c[0]==='destroy'&&c[1]==='alice'));
  assert.equal(h.docs.has('avatar_limits/alice'),false);
});

test('Cloudinary upload uses authenticated assets and matches the documented delivery signature',async()=>{
  assert.equal(await deliverySignature('c_fill,w_300,h_250/e_grayscale/sample-authenticated.png','abcd'),'iDy_JeBq');
  assert.notEqual(await avatarId(env,'alice'),await avatarId(env,'bob'));
  assert.ok(!(await avatarId(env,'alice')).includes('alice'));
  const id=await avatarId(env,'alice');
  const images=new AvatarImages(env,async(url,options)=>{
    assert.ok(url.endsWith('/image/upload'));
    assert.equal(options.body.get('type'),'authenticated');
    assert.equal(options.body.get('format'),'jpg');
    assert.equal(options.body.get('public_id'),id);
    assert.equal(options.body.get('overwrite'),'true');
    assert.equal(options.body.get('transformation'),'c_limit,w_512,h_512/f_jpg,fl_force_strip');
    assert.ok(options.body.get('signature'));
    return Response.json({public_id:id,type:'authenticated',resource_type:'image',format:'jpg',version:12345,bytes:100,width:100,height:100});
  });
  assert.equal(await images.upload('alice',jpeg,'image/jpeg'),12345);
  const reader=new AvatarImages(env,async(url,options)=>{
    assert.equal(options.redirect,'manual');
    const signed=await deliverySignature(id+'.jpg',env.CLOUDINARY_API_SECRET);
    assert.ok(url.endsWith(`/s--${signed}--/v12345/${id}.jpg`));
    return new Response(jpeg, {headers:{'Content-Type':'image/jpeg'}});
  });
  assert.deepEqual(await reader.read('alice',12345),jpeg);
});
