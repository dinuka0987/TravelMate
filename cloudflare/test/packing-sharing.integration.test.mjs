import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {generateKeyPair,exportPKCS8} from 'jose';
import {Firestore,timestamp} from '../src/firestore.mjs';
import {createWorker} from '../src/index.mjs';
import {planGrantPath} from '../src/packing_sharing.mjs';
const require=createRequire(new URL('../../functions/package.json',import.meta.url));
const {initializeTestEnvironment,assertSucceeds,assertFails}=require('@firebase/rules-unit-testing');
const {doc,deleteDoc,getDoc,setDoc,updateDoc,serverTimestamp}=require('firebase/firestore');
const {initializeApp,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const {cleanupPackingSharing}=require('./packing-cleanup.js');

test('registered Firebase accounts share, edit in real Firestore, view linked plans and lose revoked access',{
  skip:!process.env.FIREBASE_AUTH_EMULATOR_HOST||!process.env.FIRESTORE_EMULATOR_HOST,timeout:90000,
},async()=>{
  const project='demo-packing-sharing';
  const rules=await initializeTestEnvironment({projectId:project,firestore:{rules:readFileSync(new URL('../../firestore.rules',import.meta.url),'utf8')}});
  const adminApp=initializeApp({projectId:project},'packing-sharing-integration');
  try {
    const adminAuth=getAuth(adminApp);
    const ownerAccount=await adminAuth.createUser({email:'owner@sharing.test',password:'EmulatorOnly123!',emailVerified:true});
    const friendAccount=await adminAuth.createUser({email:'friend@sharing.test',password:'EmulatorOnly123!',emailVerified:false});
    const ownerUid=ownerAccount.uid,friendUid=friendAccount.uid;
    const {privateKey}=await generateKeyPair('RS256',{extractable:true});
    const env={FIREBASE_PROJECT_ID:project,CLOUDINARY_API_KEY:'configured',CLOUDINARY_API_SECRET:'configured',
      FIREBASE_SERVICE_ACCOUNT:JSON.stringify({project_id:project,client_email:'sharing@emulator.test',private_key:await exportPKCS8(privateKey)})};
    const transport=async(url,options)=>{
      if(url==='https://oauth2.googleapis.com/token')return Response.json({access_token:'owner',expires_in:3600});
      const rewritten=url.startsWith('https://identitytoolkit.googleapis.com')
        ?url.replace('https://identitytoolkit.googleapis.com',`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com`)
        :url.replace('https://firestore.googleapis.com',`http://${process.env.FIRESTORE_EMULATOR_HOST}`);
      return fetch(rewritten,options);
    };
    const db=new Firestore(env,transport),list='A'.repeat(20),second='B'.repeat(20),plan='P'.repeat(20),next='Q'.repeat(20);
    await db.transaction(async tx=>{
      tx.set(`users/${ownerUid}`,{displayName:'Registered Owner'});
      tx.set(`users/${friendUid}`,{displayName:'Registered Friend'});
      for(const id of [list,second])tx.set(`users/${ownerUid}/packing_lists/${id}`,{
        title:'Real shared packing',participants:3,planId:plan,deleting:false,createdAt:timestamp(),updatedAt:timestamp()});
      for(const id of [plan,next])tx.set(`users/${ownerUid}/travel_plans/${id}`,{
        title:id,notes:'Private linked notes',stops:[],departure:timestamp(),createdAt:timestamp(),updatedAt:timestamp()});
    });
    const worker=createWorker({db,transport,verify:async token=>({uid:token,phoneNumber:token===ownerUid?'+16505550199':null})});
    const call=(operation,data,uid=ownerUid)=>worker.fetch(new Request(`https://worker.test/v1/packing/${operation}`,{
      method:'POST',headers:{Authorization:`Bearer ${uid}`,'Content-Type':'application/json'},body:JSON.stringify(data)}),env);
    assert.equal((await call('share',{listId:list,email:'friend@sharing.test'})).status,404);
    await adminAuth.updateUser(friendUid,{emailVerified:true});
    const result=await call('share',{listId:list,email:'FRIEND@SHARING.TEST'});
    assert.equal(result.status,200,JSON.stringify(await result.json()));
    const client=rules.authenticatedContext(friendUid,{email:'friend@sharing.test',email_verified:true}).firestore();
    const path=`users/${ownerUid}/packing_lists/${list}`;
    await assertSucceeds(getDoc(doc(client,path)));
    await assertFails(updateDoc(doc(client,path),{participants:5,updatedAt:serverTimestamp()}));
    await assertSucceeds(updateDoc(doc(client,path),{title:'Updated by friend',participants:2,updatedAt:serverTimestamp()}));
    assert.equal((await db.get(path)).participants,2);
    await assertSucceeds(setDoc(doc(client,path+'/items/water'),{name:'Water',category:'Food',quantity:2,
      mode:'perPerson',unit:'bottles',notes:'',packedFor:0,createdAt:serverTimestamp(),updatedAt:serverTimestamp()}));
    assert.equal((await db.get(path+'/items/water')).name,'Water');
    await assertSucceeds(getDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`)));
    await assertFails(updateDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`),{title:'Forbidden edit',updatedAt:serverTimestamp()}));
    assert.equal((await call('share',{listId:second,email:'friend@sharing.test'})).status,200);
    assert.equal((await call('remove',{ownerUid,listId:second,friendUid})).status,200);
    await assertSucceeds(getDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`)));
    assert.equal((await call('update',{listId:list,title:'Updated',participants:5,planId:next})).status,200);
    await assertFails(getDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`)));
    await assertSucceeds(getDoc(doc(client,`users/${ownerUid}/travel_plans/${next}`)));
    assert.equal((await call('remove',{ownerUid,listId:list,friendUid},friendUid)).status,200);
    await assertFails(getDoc(doc(client,path)));
    await assertFails(getDoc(doc(client,`users/${ownerUid}/travel_plans/${next}`)));
    assert.equal(await db.get(`users/${friendUid}/shared_packing_lists/${ownerUid}_${list}`),null);
    assert.equal((await db.get(path)).participants,1);
    const planCall=(operation,data,uid=ownerUid)=>worker.fetch(new Request(`https://worker.test/v1/plan-sharing/${operation}`,{
      method:'POST',headers:{Authorization:`Bearer ${uid}`,'Content-Type':'application/json'},body:JSON.stringify(data)}),env);
    assert.equal((await planCall('share',{planId:plan,email:'friend@sharing.test'})).status,200);
    await assertSucceeds(getDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`)));
    await assertFails(updateDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`),{title:'Forbidden',updatedAt:serverTimestamp()}));
    assert.equal((await call('update',{listId:list,title:'Packing with direct access',participants:5,planId:plan})).status,200);
    assert.equal((await call('share',{listId:list,email:'friend@sharing.test'})).status,200);
    assert.equal((await call('remove',{ownerUid,listId:list,friendUid})).status,200);
    // Packing revocation must preserve a direct plan share.
    await assertSucceeds(getDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`)));
    assert.equal((await call('share',{listId:list,email:'friend@sharing.test'})).status,200);
    assert.equal((await planCall('remove',{ownerUid,planId:plan,friendUid})).status,200);
    // Direct revocation must preserve a packing-based share.
    await assertSucceeds(getDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`)));
    assert.equal((await call('remove',{ownerUid,listId:list,friendUid})).status,200);
    await assertFails(getDoc(doc(client,`users/${ownerUid}/travel_plans/${plan}`)));
    assert.equal((await planCall('share',{planId:next,email:'friend@sharing.test'})).status,200);
    assert.equal((await planCall('delete',{planId:next})).status,200);
    assert.equal(await db.get(`users/${ownerUid}/travel_plans/${next}`),null);
    assert.equal(await db.get(`users/${friendUid}/shared_plans/${ownerUid}_${next}`),null);

    const phoneNumber='+16505550123';
    const numberInput={listId:list,phoneNumber};
    const discoveryPath=`users/${friendUid}/sharing_settings/phone`;
    assert.equal((await call('share',numberInput)).status,503);
    await db.transaction(async tx=>tx.set('app_config/public',{phoneSharingEnabled:true}));
    assert.equal((await call('share',{listId:list,email:'friend@sharing.test'})).status,400);
    assert.equal((await call('share',{...numberInput,email:'friend@sharing.test'})).status,400);
    assert.equal((await call('share',numberInput)).status,404);
    await assertFails(setDoc(doc(client,discoveryPath),{phoneNumber}));

    // Link a number through Auth emulator SMS verification to the existing UID.
    const authHost=`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`;
    const authRequest=async(method,body)=>{
      const response=await fetch(`${authHost}/identitytoolkit.googleapis.com/v1/accounts:${method}?key=fake-key`,{
        method:'POST',headers:{'Content-Type':'application/json','X-Firebase-Project-Id':project},
        body:JSON.stringify(body),
      });
      const result=await response.json();
      assert.equal(response.status,200,result.error?.message);
      return result;
    };
    const login=await authRequest('signInWithPassword',{
      email:'friend@sharing.test',password:'EmulatorOnly123!',returnSecureToken:true,
    });
    const {sessionInfo}=await authRequest('sendVerificationCode',{phoneNumber});
    const codes=await fetch(`${authHost}/emulator/v1/projects/${project}/verificationCodes`).then(r=>r.json());
    const code=codes.verificationCodes.find(entry=>entry.sessionInfo===sessionInfo).code;
    const linked=await authRequest('signInWithPhoneNumber',{sessionInfo,code,idToken:login.idToken});
    const identity=await adminAuth.verifyIdToken(linked.idToken);
    assert.equal(identity.uid,friendUid);
    assert.equal(identity.phone_number,phoneNumber);
    assert.equal((await call('share',numberInput)).status,404);
    const verified=rules.authenticatedContext(friendUid,{phone_number:identity.phone_number}).firestore();
    await assertFails(setDoc(doc(verified,discoveryPath),{phoneNumber:'+16505550124'}));
    await assertSucceeds(setDoc(doc(verified,discoveryPath),{phoneNumber}));
    const owner=rules.authenticatedContext(ownerUid).firestore();
    await assertFails(getDoc(doc(owner,discoveryPath)));
    assert.equal((await call('share',numberInput,friendUid)).status,404);

    assert.equal((await call('share',numberInput)).status,200);
    assert.equal((await call('share',numberInput)).status,200);
    assert.equal((await db.get(path)).participants,2);
    assert.equal((await db.get(path+'/members/'+friendUid)).email,'');
    assert.equal((await db.get(path+'/members/'+friendUid)).displayName,'Registered Friend');
    assert.equal((await db.get(path+'/members/'+friendUid)).phoneNumber,undefined);
    await assertSucceeds(getDoc(doc(verified,path)));
    assert.equal((await planCall('share',{planId:plan,phoneNumber})).status,200);
    assert.equal((await db.get(planGrantPath(ownerUid,plan,friendUid))).direct,true);
    await assertSucceeds(deleteDoc(doc(verified,discoveryPath)));
    assert.equal((await planCall('share',{planId:plan,phoneNumber})).status,404);
    await assertSucceeds(getDoc(doc(verified,`users/${ownerUid}/travel_plans/${plan}`)));
  } finally { await rules.cleanup(); await deleteApp(adminApp); }
});

test('account deletion removes email membership records, inbound shares and outgoing grants',{
  skip:!process.env.FIRESTORE_EMULATOR_HOST,timeout:60000,
},async()=>{
  const app=initializeApp({projectId:'demo-sharing-cleanup'},'packing-cleanup-integration');
  const db=getFirestore(app);
  try {
    await db.doc('users/deleting').set({displayName:'Deleting account'});
    await db.doc('account_deletions/deleting').set({started:true});
    await db.doc('users/deleting/packing_lists/owned').set({memberUids:['friend'],planId:'ownedPlan'});
    await db.doc('users/deleting/packing_lists/owned/members/friend').set({uid:'friend',email:'friend@example.com'});
    await db.doc('users/friend/shared_packing_lists/deleting_owned').set({ownerUid:'deleting',listId:'owned'});
    await db.doc('shared_plan_access/deleting_ownedPlan_friend').set({listIds:['owned'],direct:true});
    await db.doc('users/deleting/travel_plans/ownedPlan').set({friendUids:['friend']});
    await db.doc('users/deleting/travel_plans/ownedPlan/members/friend').set({uid:'friend',email:'friend@example.com'});
    await db.doc('users/friend/shared_plans/deleting_ownedPlan').set({ownerUid:'deleting',planId:'ownedPlan'});
    await db.doc('users/other/packing_lists/joined').set({memberUids:['deleting','friend'],planId:'otherPlan'});
    await db.doc('users/other/packing_lists/joined/members/deleting').set({uid:'deleting',email:'deleted@example.com'});
    await db.doc('users/deleting/shared_packing_lists/other_joined').set({ownerUid:'other',listId:'joined'});
    await db.doc('shared_plan_access/other_otherPlan_deleting').set({listIds:['joined'],direct:true});
    await db.doc('users/other/travel_plans/otherPlan').set({friendUids:['deleting']});
    await db.doc('users/other/travel_plans/otherPlan/members/deleting').set({uid:'deleting',email:'deleted@example.com'});
    await db.doc('users/deleting/shared_plans/other_otherPlan').set({ownerUid:'other',planId:'otherPlan'});
    await db.doc('shared_plan_access/other_otherPlan_friend').set({listIds:['joined']});
    await cleanupPackingSharing(db,'deleting');
    await db.recursiveDelete(db.doc('users/deleting'));
    for(const path of ['users/friend/shared_packing_lists/deleting_owned','shared_plan_access/deleting_ownedPlan_friend',
      'users/other/packing_lists/joined/members/deleting','shared_plan_access/other_otherPlan_deleting',
      'users/friend/shared_plans/deleting_ownedPlan','users/other/travel_plans/otherPlan/members/deleting']) {
      assert.equal((await db.doc(path).get()).exists,false);
    }
    assert.deepEqual((await db.doc('users/other/packing_lists/joined').get()).data().memberUids,['friend']);
    assert.equal((await db.doc('users/other/packing_lists/joined').get()).data().participants,2);
    assert.equal((await db.doc('shared_plan_access/other_otherPlan_friend').get()).exists,true);
  } finally { await deleteApp(app); }
});
