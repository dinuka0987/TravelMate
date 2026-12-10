const {test,before,after,beforeEach}=require('node:test');
const {readFileSync}=require('node:fs');
const {resolve}=require('node:path');
const {initializeTestEnvironment,assertFails,assertSucceeds}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc,updateDoc,serverTimestamp,Timestamp}=require('firebase/firestore');
const enabled=!!process.env.FIRESTORE_EMULATOR_HOST;
let env;
const photoPath='cloudinary:avatar:'+'a'.repeat(32)+':12345';
const profile=()=>({displayName:'Alice',email:'alice@example.com',googlePhotoUrl:'',mobileNumber:'',photoPath:'',createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
before(async()=>{if(enabled)env=await initializeTestEnvironment({projectId:'demo-travelmate',firestore:{rules:readFileSync(resolve(__dirname,'../../firestore.rules'),'utf8')}});});
beforeEach(async()=>{if(env)await env.clearFirestore();});
after(async()=>{if(env)await env.cleanup();});
const db=uid=>env.authenticatedContext(uid,{email:uid+'@example.com'}).firestore();

test('only the backend may assign a Cloudinary photo; normal profile edits preserve it',{skip:!enabled},async()=>{
  const alice=db('alice'),path='users/alice';
  await assertFails(setDoc(doc(alice,path),{...profile(),photoPath}));
  await assertSucceeds(setDoc(doc(alice,path),profile()));
  await assertFails(updateDoc(doc(alice,path),{photoPath,updatedAt:serverTimestamp()}));
  await env.withSecurityRulesDisabled(async c=>{await updateDoc(doc(c.firestore(),path),{photoPath});});
  await assertSucceeds(updateDoc(doc(alice,path),{displayName:'Alice Updated',mobileNumber:'+94771234567',updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(alice,path),{photoPath:photoPath.replace('12345','12346'),updatedAt:serverTimestamp()}));
  await assertFails(getDoc(doc(db('bob'),path)));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),path)));
});

test('avatar upload limits stay server-only and account deletion blocks profile writes',{skip:!enabled},async()=>{
  const alice=db('alice');
  await assertFails(setDoc(doc(alice,'avatar_limits/alice'),{count:0}));
  await assertFails(getDoc(doc(alice,'avatar_limits/alice')));
  await env.withSecurityRulesDisabled(async c=>{
    await setDoc(doc(c.firestore(),'users/alice'),{...profile(),photoPath,createdAt:Timestamp.now(),updatedAt:Timestamp.now()});
    await setDoc(doc(c.firestore(),'account_deletions/alice'),{started:true});
  });
  await assertFails(updateDoc(doc(alice,'users/alice'),{displayName:'No late writes',updatedAt:serverTimestamp()}));
});
