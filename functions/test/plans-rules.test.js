const {test,before,after,beforeEach}=require('node:test');
const {readFileSync}=require('node:fs');
const {resolve}=require('node:path');
const {initializeTestEnvironment,assertFails,assertSucceeds}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc,getDocs,collection,updateDoc,deleteDoc,serverTimestamp,Timestamp,writeBatch}=require('firebase/firestore');
const enabled=!!process.env.FIRESTORE_EMULATOR_HOST;
let env;
const stop=(index=0)=>({id:String(index).padStart(20,'a'),name:'Ella',address:'Sri Lanka',
  latitude:6.8667,longitude:81.0466,stayMinutes:60,visited:false,notes:'',placeId:''});
const plan=(stops=[])=>({title:'Weekend trip',notes:'Bring water',departure:Timestamp.now(),stops,
  createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
before(async()=>{if(enabled)env=await initializeTestEnvironment({projectId:'demo-travelmate',
  firestore:{rules:readFileSync(resolve(__dirname,'../../firestore.rules'),'utf8')}});});
beforeEach(async()=>{if(env){await env.clearFirestore();await env.withSecurityRulesDisabled(async context=>{
  await setDoc(doc(context.firestore(),'users/alice'),{displayName:'Private traveler'});
});}});
after(async()=>{if(env)await env.cleanup();});
const db=(uid)=>uid?env.authenticatedContext(uid,{email:uid+'@example.com'}).firestore():env.unauthenticatedContext().firestore();

test('plans support 20 validated ordered stops and owner-only create/list/edit/delete',{skip:!enabled},async()=>{
  const alice=db('alice'),bob=db('bob'),publicDb=db();
  const path='users/alice/travel_plans/one';
  await assertSucceeds(setDoc(doc(alice,path),plan()));
  for(let count=1;count<=20;count++)await assertSucceeds(updateDoc(doc(alice,path),{
    stops:Array.from({length:count},(_,i)=>stop(i)),updatedAt:serverTimestamp()}));
  await assertSucceeds(updateDoc(doc(alice,path),{stops:Array.from({length:20},(_,i)=>stop(19-i)),updatedAt:serverTimestamp()}));
  await assertSucceeds(setDoc(doc(alice,'users/alice/travel_plans/two'),plan()));
  await assertSucceeds(getDocs(collection(alice,'users/alice/travel_plans')));
  await assertSucceeds(updateDoc(doc(alice,path),{title:'Changed trip',stops:[{...stop(),visited:true}],updatedAt:serverTimestamp()}));
  for(const other of [bob,publicDb]) {
    await assertFails(getDoc(doc(other,path)));
    await assertFails(getDocs(collection(other,'users/alice/travel_plans')));
    await assertFails(setDoc(doc(other,path),plan()));
    await assertFails(deleteDoc(doc(other,path)));
  }
  await assertSucceeds(deleteDoc(doc(alice,path)));
});
test('only owners can persist plan selection and bounded list order',{skip:!enabled},async()=>{
  const alice=db('alice'),path='users/alice/travel_plans/one';
  await assertSucceeds(setDoc(doc(alice,path),plan()));
  await assertSucceeds(updateDoc(doc(alice,path),{selected:true,listOrder:0,updatedAt:serverTimestamp()}));
  for(const patch of [{selected:'yes'},{listOrder:-1},{listOrder:100},{listOrder:1.5}]) {
    await assertFails(updateDoc(doc(alice,path),{...patch,updatedAt:serverTimestamp()}));
  }
  for(const other of [db('bob'),db()]) {
    await assertFails(updateDoc(doc(other,path),{selected:true,listOrder:1,updatedAt:serverTimestamp()}));
  }
});

test('trip and packing list are created and renamed together and packing survives trip deletion',{skip:!enabled},async()=>{
  const alice=db('alice');
  const trip=doc(alice,'users/alice/travel_plans/linked');
  const packing=doc(alice,'users/alice/packing_lists/linked');
  const created={title:'Weekend trip',planId:'linked',participants:1,deleting:false,
    createdAt:serverTimestamp(),updatedAt:serverTimestamp()};
  await assertFails(setDoc(packing,created));
  const invalid=writeBatch(alice);
  invalid.set(trip,plan());
  invalid.set(packing,{...created,title:'Wrong trip'});
  await assertFails(invalid.commit());
  if((await getDoc(trip)).exists())throw new Error('Failed batch created a plan.');
  const setup=writeBatch(alice);
  setup.set(trip,plan());
  setup.set(packing,created);
  await assertSucceeds(setup.commit());

  const renamed={title:'Coast weekend',updatedAt:serverTimestamp()};
  await assertFails(updateDoc(trip,renamed));
  await assertFails(updateDoc(packing,renamed));
  await assertFails(updateDoc(packing,{planId:'',updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(packing,{deleting:true,updatedAt:serverTimestamp()}));
  const rename=writeBatch(alice);
  rename.update(trip,renamed);
  rename.update(packing,renamed);
  await assertSucceeds(rename.commit());
  await assertFails(deleteDoc(trip));
  const remove=writeBatch(alice);
  remove.delete(trip);
  remove.update(packing,{planId:'',updatedAt:serverTimestamp()});
  await assertSucceeds(remove.commit());
  if((await getDoc(trip)).exists()||(await getDoc(packing)).data().title!=='Coast weekend')
    throw new Error('Packing list was not preserved after plan deletion.');
});

test('plans reject malformed stops, out-of-range coordinates, excess fields and immutable timestamps',{skip:!enabled},async()=>{
  const alice=db('alice'),path='users/alice/travel_plans/one';
  await assertSucceeds(setDoc(doc(alice,path),plan()));
  const change=stops=>updateDoc(doc(alice,path),{stops,updatedAt:serverTimestamp()});
  await assertFails(change(Array.from({length:21},(_,i)=>stop(i))));
  for(let count=1;count<=20;count++)await assertSucceeds(change(Array.from({length:count},(_,i)=>stop(i))));
  const twenty=Array.from({length:20},(_,i)=>stop(i));twenty[19].latitude=91;
  await assertFails(change(twenty));
  for(const patch of [{name:''},{longitude:181},{longitude:null},{stayMinutes:-1},{visited:'yes'},{notes:'x'.repeat(1001)},{ownerUid:'alice'}]) {
    await assertFails(change([{...stop(),...patch}]));
  }
  await assertSucceeds(change([{...stop(),latitude:null,longitude:null}]));
  await assertFails(updateDoc(doc(alice,path),{createdAt:Timestamp.fromMillis(0),updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(alice,path),{notes:'x'.repeat(2001),updatedAt:serverTimestamp()}));
  await assertFails(setDoc(doc(alice,path),{...plan(),ownerUid:'alice'}));
});
test('missing profiles and deletion tombstones block new plan writes; service quotas are private',{skip:!enabled},async()=>{
  const alice=db('alice'),bob=db('bob');
  await assertFails(setDoc(doc(bob,'users/bob/travel_plans/one'),plan()));
  await env.withSecurityRulesDisabled(context=>setDoc(doc(context.firestore(),'account_deletions/alice'),{startedAt:Timestamp.now()}));
  await assertFails(setDoc(doc(alice,'users/alice/travel_plans/one'),plan()));
  for(const path of ['trip_service_limits/driving','trip_service_users/alice']) {
    await assertFails(getDoc(doc(alice,path)));
    await assertFails(setDoc(doc(alice,path),{count:0}));
  }
});
