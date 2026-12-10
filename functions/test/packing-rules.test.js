const {test,before,after,beforeEach}=require('node:test');
const {readFileSync}=require('node:fs');
const {resolve}=require('node:path');
const {initializeTestEnvironment,assertFails,assertSucceeds}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc,getDocs,collection,updateDoc,deleteDoc,serverTimestamp,Timestamp}=require('firebase/firestore');
const enabled=!!process.env.FIRESTORE_EMULATOR_HOST;
let env;
const list=()=>({title:'Camping trip',participants:1,planId:'',deleting:false,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
const item=()=>({name:'Tent',category:'Camping',quantity:4,mode:'capacity',unit:'tents',notes:'',packedFor:0,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
const path='users/alice/packing_lists/trip';
before(async()=>{if(enabled)env=await initializeTestEnvironment({projectId:'demo-travelmate',
  firestore:{rules:readFileSync(resolve(__dirname,'../../firestore.rules'),'utf8')}});});
beforeEach(async()=>{if(env){await env.clearFirestore();await env.withSecurityRulesDisabled(async c=>{
  await setDoc(doc(c.firestore(),'users/alice'),{displayName:'Private traveler'});
});}});
after(async()=>{if(env)await env.cleanup();});
const db=uid=>uid?env.authenticatedContext(uid,{email:uid+'@example.com'}).firestore():env.unauthenticatedContext().firestore();

test('packing lists and items persist with owner-only reads and writes',{skip:!enabled},async()=>{
  const alice=db('alice');
  await assertSucceeds(setDoc(doc(alice,path),list()));
  await assertSucceeds(setDoc(doc(alice,path+'/items/tent'),item()));
  await assertSucceeds(updateDoc(doc(alice,path+'/items/tent'),{packedFor:1,updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(alice,path),{participants:8,updatedAt:serverTimestamp()}));
  await assertSucceeds(getDocs(collection(alice,path+'/items')));
  for(const other of [db('bob'),db()]) {
    await assertFails(getDoc(doc(other,path)));
    await assertFails(getDocs(collection(other,'users/alice/packing_lists')));
    await assertFails(getDocs(collection(other,path+'/items')));
    await assertFails(setDoc(doc(other,path+'/items/injected'),item()));
    await assertFails(updateDoc(doc(other,path),{participants:2,updatedAt:serverTimestamp()}));
    await assertFails(deleteDoc(doc(other,path+'/items/tent')));
    await assertFails(deleteDoc(doc(other,path)));
  }
});
test('legacy manual counts do not block packing checks or metadata normalization',{skip:!enabled},async()=>{
  const alice=db('alice');
  await env.withSecurityRulesDisabled(async c=>setDoc(doc(c.firestore(),path),{...list(),participants:9}));
  await assertSucceeds(setDoc(doc(alice,path+'/items/tent'),{...item(),packedFor:1}));
  await assertFails(updateDoc(doc(alice,path+'/items/tent'),{packedFor:9,updatedAt:serverTimestamp()}));
  await assertSucceeds(updateDoc(doc(alice,path),{title:'Normalized list',participants:1,updatedAt:serverTimestamp()}));
  await assertSucceeds(updateDoc(doc(alice,path),{deleting:true,updatedAt:serverTimestamp()}));
});
test('packing rejects invalid quantities, participants, fields and stale packed counts',{skip:!enabled},async()=>{
  const alice=db('alice');
  for(const patch of [{participants:0},{participants:1001},{participants:2.5},{title:''},{ownerUid:'alice'},{deleting:true}]) {
    await assertFails(setDoc(doc(alice,path),{...list(),...patch}));
  }
  await assertSucceeds(setDoc(doc(alice,path),list()));
  for(const patch of [{name:''},{quantity:0},{quantity:-1},{quantity:10001},{quantity:2.5},
    {category:'invalid'},{mode:'invalid'},{packedFor:4},{packedFor:-1},{notes:'x'.repeat(1001)},{ownerUid:'bob'}]) {
    await assertFails(setDoc(doc(alice,path+'/items/tent'),{...item(),...patch}));
  }
  await assertSucceeds(setDoc(doc(alice,path+'/items/food'),{...item(),mode:'perPerson',quantity:.5,unit:'kg',category:'Food'}));
  await assertFails(updateDoc(doc(alice,path),{createdAt:Timestamp.fromMillis(0),updatedAt:serverTimestamp()}));
});
test('deletion freezes item edits, permits cleanup and cannot be reversed',{skip:!enabled},async()=>{
  const alice=db('alice');
  await assertFails(setDoc(doc(alice,path+'/items/orphan'),item()));
  await assertSucceeds(setDoc(doc(alice,path),list()));
  await assertSucceeds(setDoc(doc(alice,path+'/items/tent'),item()));
  await assertFails(deleteDoc(doc(alice,path)));
  await assertSucceeds(updateDoc(doc(alice,path),{deleting:true,updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(alice,path),{deleting:false,updatedAt:serverTimestamp()}));
  await assertFails(setDoc(doc(alice,path+'/items/new'),item()));
  await assertFails(updateDoc(doc(alice,path+'/items/tent'),{packedFor:5,updatedAt:serverTimestamp()}));
  await assertSucceeds(deleteDoc(doc(alice,path+'/items/tent')));
  await assertSucceeds(deleteDoc(doc(alice,path)));
});
test('packing mutations are blocked during account deletion',{skip:!enabled},async()=>{
  const alice=db('alice');
  await assertSucceeds(setDoc(doc(alice,path),list()));
  await env.withSecurityRulesDisabled(async c=>setDoc(doc(c.firestore(),'account_deletions/alice'),{started:true}));
  await assertFails(updateDoc(doc(alice,path),{title:'Late write',participants:1,updatedAt:serverTimestamp()}));
  await assertFails(setDoc(doc(alice,path+'/items/tent'),item()));
});
