import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createWorker} from '../src/index.mjs';
import {planGrantPath} from '../src/packing_sharing.mjs';

const list='PackingList123456789',second='PackingList123456788',plan='TravelPlan1234567890',next='TravelPlan1234567891';
function harness() {
  const data=new Map([
    ['users/owner',{displayName:'Owner'}],['users/friend',{displayName:'Friend'}],['users/stranger',{displayName:'Stranger'}],['users/buddy',{displayName:'Buddy'}],
    [`users/owner/packing_lists/${list}`,{title:'Weekend',participants:1,planId:plan,deleting:false}],
    [`users/owner/packing_lists/${second}`,{title:'Food',participants:3,planId:plan,deleting:false}],
    [`users/owner/travel_plans/${plan}`,{title:'Original trip'}],[`users/owner/travel_plans/${next}`,{title:'Next trip'}],
  ]);
  const db={async transaction(callback){const writes=[];const result=await callback({
    get:async path=>structuredClone(data.get(path)||null),set:(path,value)=>writes.push(()=>data.set(path,structuredClone(value))),
    delete:path=>writes.push(()=>data.delete(path)),
  });for(const write of writes)write();return result;}};
  let lookups=0;
  const worker=createWorker({db,verify:async token=>token,lookupFriend:async email=>{
    lookups++;return email==='friend@example.com'?{uid:'friend',email}:email==='buddy@example.com'?{uid:'buddy',email}:null;
  }});
  const call=(operation,body,uid='owner')=>worker.fetch(new Request(`https://worker.test/v1/packing/${operation}`,{
    method:'POST',headers:{Authorization:`Bearer ${uid}`,'Content-Type':'application/json'},body:JSON.stringify(body)}),
    {FIREBASE_PROJECT_ID:'demo-travelmate',FIREBASE_SERVICE_ACCOUNT:'configured',CLOUDINARY_API_KEY:'configured',CLOUDINARY_API_SECRET:'configured'});
  return {data,call,lookups:()=>lookups};
}
test('sharing resolves an actual account and grants packing edit and linked plan view',async()=>{
  const {data,call}=harness();
  assert.equal((await call('share',{listId:list,email:' FRIEND@EXAMPLE.COM '})).status,200);
  const value=data.get(`users/owner/packing_lists/${list}`);
  assert.deepEqual(value.memberUids,['friend']);assert.equal(value.participants,2);
  assert.equal(data.get(`users/friend/shared_packing_lists/owner_${list}`).listId,list);
  assert.equal(data.get(`users/owner/packing_lists/${list}/members/friend`).email,'friend@example.com');
  assert.deepEqual(data.get(planGrantPath('owner',plan,'friend')).listIds,[list]);
  assert.equal((await call('share',{listId:list,email:'friend@example.com'})).status,200);
  assert.deepEqual(data.get(`users/owner/packing_lists/${list}`).memberUids,['friend']);
});
test('participant counts follow actual members, ignoring legacy counts and client overrides',async()=>{
  const {data,call}=harness();
  data.get(`users/owner/packing_lists/${list}`).participants=99;
  await call('share',{listId:list,email:'friend@example.com'});
  assert.equal(data.get(`users/owner/packing_lists/${list}`).participants,2);
  await call('share',{listId:list,email:'buddy@example.com'});
  await call('share',{listId:list,email:'friend@example.com'});
  assert.equal(data.get(`users/owner/packing_lists/${list}`).participants,3);
  assert.equal((await call('update',{listId:list,title:'Same members',planId:plan,participants:999})).status,200);
  assert.equal(data.get(`users/owner/packing_lists/${list}`).participants,3);
  await call('remove',{ownerUid:'owner',listId:list,friendUid:'buddy'});
  assert.equal(data.get(`users/owner/packing_lists/${list}`).participants,2);
  await call('remove',{ownerUid:'owner',listId:list,friendUid:'friend'},'friend');
  assert.equal(data.get(`users/owner/packing_lists/${list}`).participants,1);
});
test('unregistered or unverified emails do not create placeholder members',async()=>{
  const {data,call}=harness();
  assert.equal((await call('share',{listId:list,email:'missing@example.com'})).status,404);
  assert.equal(data.get(`users/owner/packing_lists/${list}`).memberUids,undefined);
  assert.equal([...data.keys()].some(k=>k.includes('shared_packing_lists')),false);
});
test('a member cannot invite others, change linked plans or remove another member',async()=>{
  const {data,call}=harness();
  await call('share',{listId:list,email:'friend@example.com'});
  assert.equal((await call('share',{listId:list,email:'friend@example.com'},'stranger')).status,404);
  assert.equal((await call('update',{listId:list,title:'Changed',participants:2,planId:next},'friend')).status,404);
  assert.equal((await call('remove',{ownerUid:'owner',listId:list,friendUid:'friend'},'stranger')).status,403);
  assert.equal(data.get(`users/owner/packing_lists/${list}`).title,'Weekend');
});
test('removing one of two shared lists retains the other plan grant; leaving removes final access',async()=>{
  const {data,call}=harness();
  for(const id of [list,second])await call('share',{listId:id,email:'friend@example.com'});
  await call('remove',{ownerUid:'owner',listId:list,friendUid:'friend'});
  assert.deepEqual(data.get(planGrantPath('owner',plan,'friend')).listIds,[second]);
  assert.equal((await call('remove',{ownerUid:'owner',listId:second,friendUid:'friend'},'friend')).status,200);
  assert.equal(data.has(planGrantPath('owner',plan,'friend')),false);
  assert.equal(data.has(`users/friend/shared_packing_lists/owner_${second}`),false);
});
test('changing a linked plan updates every grant atomically and deletion revokes access',async()=>{
  const {data,call}=harness();
  await call('share',{listId:list,email:'friend@example.com'});
  assert.equal((await call('update',{listId:list,title:'New trip',participants:5,planId:next})).status,200);
  assert.equal(data.has(planGrantPath('owner',plan,'friend')),false);
  assert.deepEqual(data.get(planGrantPath('owner',next,'friend')).listIds,[list]);
  assert.equal((await call('begin-delete',{listId:list})).status,200);
  assert.equal(data.get(`users/owner/packing_lists/${list}`).deleting,true);
  assert.equal(data.has(planGrantPath('owner',next,'friend')),false);
  assert.equal(data.has(`users/owner/packing_lists/${list}/members/friend`),false);
});
test('account deletion, invalid inputs and lookup quotas fail closed',async()=>{
  const {data,call,lookups}=harness();
  assert.equal((await call('share',{listId:list,email:'bad'})).status,400);
  assert.equal((await call('share',{listId:list,email:'friend@example.com',memberUids:['stranger']})).status,400);
  data.set('sharing_limits/owner',{day:new Date().toISOString().slice(0,10),count:100});
  assert.equal((await call('share',{listId:list,email:'friend@example.com'})).status,429);
  assert.equal(lookups(),0);
  data.delete('sharing_limits/owner');data.set('account_deletions/friend',{started:true});
  assert.equal((await call('share',{listId:list,email:'friend@example.com'})).status,403);
  assert.equal(data.get(`users/owner/packing_lists/${list}`).memberUids,undefined);
});
