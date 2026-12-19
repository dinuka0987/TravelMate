import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createWorker} from '../src/index.mjs';
import {planGrantPath} from '../src/packing_sharing.mjs';
const plan='P'.repeat(20),list='L'.repeat(20);
function harness() {
  const data=new Map([
    ['users/owner',{displayName:'Owner'}],['users/friend',{displayName:'Friend'}],['users/stranger',{displayName:'Stranger'}],
    [`users/owner/travel_plans/${plan}`,{title:'Plan',stops:[],notes:'',departure:{$timestamp:new Date().toISOString()}}],
    [`users/owner/packing_lists/${list}`,{title:'Packing',participants:3,planId:plan,deleting:false}],
  ]);
  const db={async transaction(callback){const writes=[];const result=await callback({
    get:async path=>structuredClone(data.get(path)||null),set:(path,value)=>writes.push(()=>data.set(path,structuredClone(value))),
    delete:path=>writes.push(()=>data.delete(path)),
  });for(const write of writes)write();return result;}};
  const worker=createWorker({db,verify:async token=>({
    uid:token==='verified-owner'?'owner':token,
    phoneNumber:token==='verified-owner'?'+447700900111':null,
  }),lookupFriend:async (value,env,transport,field)=>{
    if(field==='phoneNumber')return value==='+447700900123'?{uid:'friend',email:''}:null;
    return value==='friend@example.com'?{uid:'friend',email:value}:null;
  }});
  const call=(area,operation,body,uid='owner')=>worker.fetch(new Request(`https://worker.test/v1/${area}/${operation}`,{
    method:'POST',headers:{Authorization:`Bearer ${uid}`,'Content-Type':'application/json'},body:JSON.stringify(body)}),
    {FIREBASE_PROJECT_ID:'demo-travelmate',FIREBASE_SERVICE_ACCOUNT:'configured',CLOUDINARY_API_KEY:'configured',CLOUDINARY_API_SECRET:'configured'});
  return {data,call};
}
test('direct plan sharing resolves registered users and creates private discovery and viewing grants',async()=>{
  const {data,call}=harness();
  assert.equal((await call('plan-sharing','share',{planId:plan,email:'FRIEND@EXAMPLE.COM'})).status,200);
  assert.deepEqual(data.get(`users/owner/travel_plans/${plan}`).friendUids,['friend']);
  assert.equal(data.get(`users/friend/shared_plans/owner_${plan}`).planId,plan);
  assert.equal(data.get(`users/owner/travel_plans/${plan}/members/friend`).email,'friend@example.com');
  assert.equal(data.get(planGrantPath('owner',plan,'friend')).direct,true);
  await call('plan-sharing','share',{planId:plan,email:'friend@example.com'});
  assert.deepEqual(data.get(`users/owner/travel_plans/${plan}`).friendUids,['friend']);
});
test('direct plan access and packing-based plan access are revoked independently',async()=>{
  const {data,call}=harness();
  await call('plan-sharing','share',{planId:plan,email:'friend@example.com'});
  await call('packing','share',{listId:list,email:'friend@example.com'});
  await call('packing','remove',{ownerUid:'owner',listId:list,friendUid:'friend'});
  assert.equal(data.get(planGrantPath('owner',plan,'friend')).direct,true);
  assert.deepEqual(data.get(planGrantPath('owner',plan,'friend')).listIds,[]);
  await call('packing','share',{listId:list,email:'friend@example.com'});
  await call('plan-sharing','remove',{ownerUid:'owner',planId:plan,friendUid:'friend'});
  assert.equal(data.get(planGrantPath('owner',plan,'friend')).direct,false);
  assert.deepEqual(data.get(planGrantPath('owner',plan,'friend')).listIds,[list]);
  await call('packing','remove',{ownerUid:'owner',listId:list,friendUid:'friend'});
  assert.equal(data.has(planGrantPath('owner',plan,'friend')),false);
});
test('only owners manage plan friends; friends may leave idempotently',async()=>{
  const {data,call}=harness();
  await call('plan-sharing','share',{planId:plan,email:'friend@example.com'});
  assert.equal((await call('plan-sharing','share',{planId:plan,email:'friend@example.com'},'stranger')).status,404);
  assert.equal((await call('plan-sharing','remove',{ownerUid:'owner',planId:plan,friendUid:'friend'},'stranger')).status,403);
  assert.equal((await call('plan-sharing','delete',{planId:plan},'friend')).status,404);
  assert.equal((await call('plan-sharing','remove',{ownerUid:'owner',planId:plan,friendUid:'friend'},'friend')).status,200);
  assert.equal((await call('plan-sharing','remove',{ownerUid:'owner',planId:plan,friendUid:'friend'},'friend')).status,200);
  assert.equal(data.has(`users/friend/shared_plans/owner_${plan}`),false);
});
test('deleting a shared plan removes direct member emails and indexes',async()=>{
  const {data,call}=harness();
  await call('plan-sharing','share',{planId:plan,email:'friend@example.com'});
  assert.equal((await call('plan-sharing','delete',{planId:plan})).status,200);
  assert.equal(data.has(`users/owner/travel_plans/${plan}`),false);
  assert.equal(data.has(`users/owner/travel_plans/${plan}/members/friend`),false);
  assert.equal(data.has(`users/friend/shared_plans/owner_${plan}`),false);
  assert.equal(data.has(planGrantPath('owner',plan,'friend')),false);
});
test('deleting a plan preserves its automatic packing list and revokes its plan grants',async()=>{
  const {data,call}=harness();
  const path=`users/owner/packing_lists/${plan}`;
  data.set(path,{title:'Plan',participants:1,planId:plan,deleting:false});
  data.set(path+'/items/tent',{name:'Tent'});
  assert.equal((await call('packing','share',{listId:plan,email:'friend@example.com'})).status,200);
  assert.equal((await call('packing','begin-delete',{listId:plan})).status,409);
  assert.equal((await call('packing','update',{listId:plan,title:'Independent',planId:''})).status,409);
  assert.equal((await call('plan-sharing','delete',{planId:plan})).status,200);
  assert.equal(data.get(path).planId,'');
  assert.deepEqual(data.get(path).memberUids,['friend']);
  assert.equal(data.get(path+'/items/tent').name,'Tent');
  assert.equal(data.has(planGrantPath('owner',plan,'friend')),false);
  assert.equal(data.has(`users/friend/shared_packing_lists/owner_${plan}`),true);
});
test('unregistered accounts, forged roles, lookup limits and deleting accounts cannot be added',async()=>{
  const {data,call}=harness();
  assert.equal((await call('plan-sharing','share',{planId:plan,email:'missing@example.com'})).status,404);
  assert.equal((await call('plan-sharing','share',{planId:plan,email:'friend@example.com',friendUids:['stranger']})).status,400);
  data.set('sharing_limits/owner',{day:new Date().toISOString().slice(0,10),count:100});
  assert.equal((await call('plan-sharing','share',{planId:plan,email:'friend@example.com'})).status,429);
  data.delete('sharing_limits/owner');data.set('account_deletions/friend',{started:true});
  assert.equal((await call('plan-sharing','share',{planId:plan,email:'friend@example.com'})).status,403);
  assert.equal(data.get(`users/owner/travel_plans/${plan}`).friendUids,undefined);
});

test('phone sharing requires a verified sender and recipient opt-in without copying numbers',async()=>{
  const {data,call}=harness();
  const phoneNumber='+447700900123';
  const input={planId:plan,phoneNumber};
  data.set('app_config/public',{phoneSharingEnabled:true});
  assert.equal((await call('plan-sharing','share',input)).status,403);
  assert.equal(data.has('sharing_limits/owner'),false);
  assert.equal((await call('packing','share',{listId:list,phoneNumber})).status,403);
  assert.equal((await call('plan-sharing','share',input,'verified-owner')).status,404);
  data.set('users/friend/sharing_settings/phone',{phoneNumber});
  assert.equal((await call('plan-sharing','share',input,'verified-owner')).status,200);
  assert.equal((await call('packing','share',{listId:list,phoneNumber},'verified-owner')).status,200);
  for(const [path,value] of data) {
    if(path.includes('/members/')||path.includes('/shared_plans/')||path.includes('/shared_packing_lists/')) {
      assert.equal(JSON.stringify(value).includes(phoneNumber),false);
    }
  }
  data.delete('users/friend/sharing_settings/phone');
  assert.equal((await call('plan-sharing','share',input,'verified-owner')).status,404);
  // Privacy changes do not silently revoke existing membership.
  assert.equal(data.has(`users/friend/shared_plans/owner_${plan}`),true);
});
