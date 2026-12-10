const {test,before,after,beforeEach}=require('node:test');
const {readFileSync}=require('node:fs');
const {resolve}=require('node:path');
const {initializeTestEnvironment,assertFails,assertSucceeds}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc,getDocs,collection,updateDoc,deleteDoc,serverTimestamp,Timestamp}=require('firebase/firestore');
const enabled=!!process.env.FIRESTORE_EMULATOR_HOST;
let env;
const path='users/alice/packing_lists/shared';
const packing=()=>({title:'Shared trip',participants:2,planId:'linked',memberUids:['bob'],deleting:false,createdAt:Timestamp.now(),updatedAt:Timestamp.now()});
const item=()=>({name:'Water',category:'Food',quantity:2,mode:'perPerson',unit:'bottles',notes:'',packedFor:0,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
before(async()=>{if(enabled)env=await initializeTestEnvironment({projectId:'demo-travelmate',firestore:{rules:readFileSync(resolve(__dirname,'../../firestore.rules'),'utf8')}});});
beforeEach(async()=>{if(env){await env.clearFirestore();await env.withSecurityRulesDisabled(async c=>{
  const db=c.firestore();
  for(const uid of ['alice','bob','stranger'])await setDoc(doc(db,`users/${uid}`),{displayName:uid});
  await setDoc(doc(db,path),packing());
  await setDoc(doc(db,path+'/members/bob'),{uid:'bob',email:'bob@example.com'});
  for(const id of ['linked','private'])await setDoc(doc(db,`users/alice/travel_plans/${id}`),{title:id,notes:'Trip notes',stops:[],departure:Timestamp.now(),createdAt:Timestamp.now(),updatedAt:Timestamp.now()});
  await setDoc(doc(db,'shared_plan_access/alice_linked_bob'),{ownerUid:'alice',friendUid:'bob',planId:'linked',listIds:['shared']});
  await setDoc(doc(db,'users/bob/shared_packing_lists/alice_shared'),{ownerUid:'alice',listId:'shared',createdAt:Timestamp.now()});
});}});
after(async()=>{if(env)await env.cleanup();});
const db=uid=>uid?env.authenticatedContext(uid,{email:uid+'@example.com',email_verified:true}).firestore():env.unauthenticatedContext().firestore();

test('a real member edits packing data and reads only the linked shared plan',{skip:!enabled},async()=>{
  const bob=db('bob');
  await assertSucceeds(getDoc(doc(bob,path)));
  await assertSucceeds(getDocs(collection(bob,'users/bob/shared_packing_lists')));
  await assertSucceeds(updateDoc(doc(bob,path),{title:'Updated by friend',participants:2,updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(bob,path),{participants:4,updatedAt:serverTimestamp()}));
  await assertSucceeds(setDoc(doc(bob,path+'/items/water'),item()));
  await assertSucceeds(updateDoc(doc(bob,path+'/items/water'),{packedFor:2,updatedAt:serverTimestamp()}));
  await assertSucceeds(getDocs(collection(bob,path+'/items')));
  await assertSucceeds(deleteDoc(doc(bob,path+'/items/water')));
  await assertSucceeds(getDoc(doc(bob,'users/alice/travel_plans/linked')));
  await assertFails(updateDoc(doc(bob,'users/alice/travel_plans/linked'),{title:'Hijack',updatedAt:serverTimestamp()}));
  await assertFails(deleteDoc(doc(bob,'users/alice/travel_plans/linked')));
  await assertFails(getDoc(doc(bob,'users/alice/travel_plans/private')));
  await assertFails(getDoc(doc(bob,'users/alice')));
  await assertFails(getDocs(collection(bob,path+'/members')));
});
test('main packing-list order is private to its owner and remains frozen during deletion',{skip:!enabled},async()=>{
  await assertFails(updateDoc(doc(db('bob'),path),{listOrder:0,updatedAt:serverTimestamp()}));
  await assertSucceeds(updateDoc(doc(db('alice'),path),{listOrder:1,updatedAt:serverTimestamp()}));
  for (const user of [db('bob'),db('stranger'),db()]) {
    await assertFails(updateDoc(doc(user,path),{listOrder:2,updatedAt:serverTimestamp()}));
  }
  for (const listOrder of [-1,400,1.5,'1']) {
    await assertFails(updateDoc(doc(db('alice'),path),{listOrder,updatedAt:serverTimestamp()}));
  }
  await env.withSecurityRulesDisabled(async c=>{
    await updateDoc(doc(c.firestore(),path),{memberUids:[],participants:1,deleting:true});
  });
  await assertFails(updateDoc(doc(db('alice'),path),{listOrder:2,updatedAt:serverTimestamp()}));
});

test('packing order is editable only by active owners and members and remains frozen during deletion',{skip:!enabled},async()=>{
  for (const uid of ['alice','bob']) {
    await assertSucceeds(updateDoc(doc(db(uid),path),{itemOrder:['torch','water'],updatedAt:serverTimestamp()}));
    await assertFails(updateDoc(doc(db(uid),path),{itemOrder:['water','water'],updatedAt:serverTimestamp()}));
    await assertFails(updateDoc(doc(db(uid),path),{itemOrder:'water',updatedAt:serverTimestamp()}));
    await assertFails(updateDoc(doc(db(uid),path),{itemOrder:Array.from({length:1001},(_,i)=>String(i)),updatedAt:serverTimestamp()}));
  }
  for (const user of [db('stranger'),db()]) {
    await assertFails(updateDoc(doc(user,path),{itemOrder:[],updatedAt:serverTimestamp()}));
  }
  await env.withSecurityRulesDisabled(async c=>{
    await updateDoc(doc(c.firestore(),path),{memberUids:[],participants:1,deleting:true});
  });
  await assertFails(updateDoc(doc(db('alice'),path),{itemOrder:[],updatedAt:serverTimestamp()}));
});

test('members and owners cannot bypass trusted invitation and plan-grant operations',{skip:!enabled},async()=>{
  for(const uid of ['alice','bob']) {
    const user=db(uid);
    await assertFails(updateDoc(doc(user,path),{memberUids:['bob','stranger'],updatedAt:serverTimestamp()}));
    await assertFails(updateDoc(doc(user,path),{planId:'private',updatedAt:serverTimestamp()}));
    await assertFails(updateDoc(doc(user,path),{deleting:true,updatedAt:serverTimestamp()}));
    await assertFails(updateDoc(doc(user,path),{participants:1,updatedAt:serverTimestamp()}));
    await assertFails(setDoc(doc(user,path+'/members/stranger'),{uid:'stranger'}));
    await assertFails(setDoc(doc(user,'users/stranger/shared_packing_lists/alice_shared'),{ownerUid:'alice',listId:'shared'}));
    await assertFails(setDoc(doc(user,'shared_plan_access/alice_private_bob'),{listIds:['shared']}));
    await assertFails(deleteDoc(doc(user,path)));
  }
  await assertFails(setDoc(doc(db('alice'),'users/alice/packing_lists/injected'),{...packing(),createdAt:serverTimestamp(),updatedAt:serverTimestamp()}));
});
test('strangers and signed-out clients have no packing, member or plan access',{skip:!enabled},async()=>{
  for(const user of [db('stranger'),db()]) {
    await assertFails(getDoc(doc(user,path)));
    await assertFails(getDocs(collection(user,path+'/items')));
    await assertFails(getDoc(doc(user,'users/alice/travel_plans/linked')));
    await assertFails(setDoc(doc(user,path+'/items/injected'),item()));
  }
});
test('revocation and account deletion immediately close server reads and writes',{skip:!enabled},async()=>{
  const bob=db('bob');
  await assertSucceeds(getDoc(doc(bob,path)));
  await env.withSecurityRulesDisabled(async c=>{
    await updateDoc(doc(c.firestore(),path),{memberUids:[]});
    await deleteDoc(doc(c.firestore(),'shared_plan_access/alice_linked_bob'));
  });
  await assertFails(getDoc(doc(bob,path)));
  await assertFails(setDoc(doc(bob,path+'/items/new'),item()));
  await assertFails(getDoc(doc(bob,'users/alice/travel_plans/linked')));
  await env.withSecurityRulesDisabled(async c=>{
    await updateDoc(doc(c.firestore(),path),{memberUids:['bob']});
    await setDoc(doc(c.firestore(),'shared_plan_access/alice_linked_bob'),{listIds:['shared']});
    await setDoc(doc(c.firestore(),'account_deletions/bob'),{started:true});
  });
  await assertFails(getDoc(doc(bob,path)));
  await assertFails(getDoc(doc(bob,'users/alice/travel_plans/linked')));
});
test('directly shared plan members are private and only trusted backend operations manage grants',{skip:!enabled},async()=>{
  await env.withSecurityRulesDisabled(async c=>{
    await updateDoc(doc(c.firestore(),'users/alice/travel_plans/linked'),{friendUids:['bob']});
    await setDoc(doc(c.firestore(),'shared_plan_access/alice_linked_bob'),{direct:true,listIds:[]});
    await setDoc(doc(c.firestore(),'users/alice/travel_plans/linked/members/bob'),{uid:'bob',email:'bob@example.com'});
    await setDoc(doc(c.firestore(),'users/bob/shared_plans/alice_linked'),{ownerUid:'alice',planId:'linked'});
  });
  const alice=db('alice'),bob=db('bob');
  await assertSucceeds(getDocs(collection(bob,'users/bob/shared_plans')));
  await assertSucceeds(getDoc(doc(bob,'users/alice/travel_plans/linked')));
  await assertSucceeds(getDocs(collection(alice,'users/alice/travel_plans/linked/members')));
  await assertFails(getDocs(collection(bob,'users/alice/travel_plans/linked/members')));
  await assertFails(updateDoc(doc(alice,'users/alice/travel_plans/linked'),{friendUids:['bob','stranger'],updatedAt:serverTimestamp()}));
  await assertFails(deleteDoc(doc(alice,'users/alice/travel_plans/linked')));
  await assertFails(setDoc(doc(alice,'users/stranger/shared_plans/alice_linked'),{ownerUid:'alice',planId:'linked'}));
  await assertFails(setDoc(doc(bob,'users/alice/travel_plans/linked/members/stranger'),{uid:'stranger'}));
});
