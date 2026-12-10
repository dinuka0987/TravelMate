import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPair,exportPKCS8} from 'jose';
import {Firestore} from '../src/firestore.mjs';
import {Cloudinary,photoId} from '../src/cloudinary.mjs';
import {createWorker} from '../src/index.mjs';

test('Cloudflare REST transactions publish anonymously to the real Firestore emulator',{
  skip:!process.env.FIRESTORE_EMULATOR_HOST,timeout:60000,
},async()=>{
  const {privateKey}=await generateKeyPair('RS256',{extractable:true});
  const env={FIREBASE_PROJECT_ID:'demo-travelmate',CLOUDINARY_CLOUD_NAME:'euivpndz',
    CLOUDINARY_API_KEY:'public-test-key',CLOUDINARY_API_SECRET:'test-secret',
    FIREBASE_SERVICE_ACCOUNT:JSON.stringify({project_id:'demo-travelmate',client_email:'test@example.com',private_key:await exportPKCS8(privateKey)})};
  let oauthCalls=0;
  const transport=async(url,options)=>{
    if(url==='https://oauth2.googleapis.com/token'){oauthCalls++;return Response.json({access_token:'owner',expires_in:3600});}
    const response=await fetch(url.replace('https://firestore.googleapis.com',`http://${process.env.FIRESTORE_EMULATOR_HOST}`),options);
    if (!response.ok && response.status!==404) console.error('Firestore emulator diagnostic',response.status,await response.clone().text());
    return response;
  };
  const db=new Firestore(env,transport);
  const transaction=db.transaction.bind(db);
  db.transaction=async(callback)=>{try{return await transaction(callback);}catch(error){console.error('Transaction diagnostic',error.stack);throw error;}};
  await db.transaction(async(tx)=>{tx.set('users/rest-test-user',{displayName:'Private name'});});
  const images=new Cloudinary(env);
  const id='RestTest123456789012';
  images.resource=async(publicId)=>({public_id:publicId,resource_type:'image',type:'upload',format:'jpg',version:123,width:600,height:400,bytes:2000});
  const worker=createWorker({db,images,verify:async()=> 'rest-test-user'});
  const call=async(path,data)=>worker.fetch(new Request('https://worker.test'+path,{
    method:'POST',headers:{Authorization:'Bearer test-token','Content-Type':'application/json'},body:JSON.stringify(data),
  }),env);
  const input={requestId:id,name:'REST Beach',description:'A beach for integration verification.',category:'Beach',
    address:'Test coast',city:'Matara',country:'Sri Lanka',latitude:5.95,longitude:80.45,imageCount:1};
  const begin=await call('/v1/places/begin',input);
  assert.equal(begin.status,200,JSON.stringify(await begin.json()));
  const publish=await call(`/v1/places/${id}/publish`,{});
  assert.equal(publish.status,200,JSON.stringify(await publish.json()));
  const place=await db.get(`places/${id}`);
  assert.equal(place.status,'active');
  assert.deepEqual(place.location,{$geoPoint:{latitude:5.95,longitude:80.45}});
  assert.equal(place.imageUrls[0],images.url(await images.resource(photoId(id,0))));
  assert.ok(!JSON.stringify(place).includes('rest-test-user'));
  assert.equal(oauthCalls,1);
});
