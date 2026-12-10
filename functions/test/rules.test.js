const {test, before, after, beforeEach} = require('node:test');
const {readFileSync} = require('node:fs');
const {resolve} = require('node:path');
const {initializeTestEnvironment, assertFails, assertSucceeds} = require('@firebase/rules-unit-testing');
const {doc, setDoc, getDoc, getDocs, collection, query, where, limit, serverTimestamp, deleteDoc} = require('firebase/firestore');
const {ref, uploadBytes, getBytes, getMetadata} = require('firebase/storage');
const enabled = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_STORAGE_EMULATOR_HOST;
let env;
const profile = (email) => ({displayName:'Traveler', email, googlePhotoUrl:'', mobileNumber:'', photoPath:'', createdAt:serverTimestamp(), updatedAt:serverTimestamp()});

before(async () => {
  if (!enabled) return;
  env = await initializeTestEnvironment({projectId:'demo-travelmate',
    firestore:{rules:readFileSync(resolve(__dirname,'../../firestore.rules'),'utf8')},
    storage:{rules:readFileSync(resolve(__dirname,'../../storage.rules'),'utf8')},
  });
});
after(async () => { if (env) await env.cleanup(); });
beforeEach(async () => { if (env) await env.clearFirestore(); });

test('profiles, contact details, saves, and visits are owner-only', {skip:!enabled}, async () => {
  const alice = env.authenticatedContext('alice',{email:'alice@example.com'}).firestore();
  const bob = env.authenticatedContext('bob',{email:'bob@example.com'}).firestore();
  await assertSucceeds(setDoc(doc(alice,'users/alice'),profile('alice@example.com')));
  await assertFails(getDoc(doc(bob,'users/alice')));
  await assertFails(setDoc(doc(bob,'users/alice'),profile('bob@example.com')));
  await assertFails(setDoc(doc(alice,'users/alice'),{...profile('alice@example.com'),admin:true}));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),'users/alice')));
  await env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(),'places/place1'),{name:'Ella',status:'active'});
  });
  await assertSucceeds(setDoc(doc(alice,'users/alice/saved_places/place1'),{savedAt:serverTimestamp()}));
  await assertSucceeds(setDoc(doc(alice,'users/alice/visited_places/place1'),{visitedAt:serverTimestamp()}));
  await assertFails(getDocs(collection(bob,'users/alice/saved_places')));
  await assertFails(getDocs(collection(bob,'users/alice/visited_places')));
  await assertFails(setDoc(doc(alice,'users/alice/saved_places/missing'),{savedAt:serverTimestamp()}));
  await assertFails(deleteDoc(doc(alice,'users/alice')));
});

test('public places are read-only and contributor ownership and drafts stay private', {skip:!enabled}, async () => {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db,'places/place1'),{name:'Ella',status:'active'});
    await setDoc(doc(db,'places/pending'),{name:'Pending',status:'pending'});
    await setDoc(doc(db,'place_owners/place1'),{ownerUid:'alice'});
    await setDoc(doc(db,'place_drafts/private'),{ownerUid:'alice'});
  });
  const publicDb = env.unauthenticatedContext().firestore();
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  await assertSucceeds(getDoc(doc(publicDb,'places/place1')));
  await assertSucceeds(getDocs(query(collection(publicDb,'places'),where('status','==','active'),limit(100))));
  await assertFails(getDocs(collection(publicDb,'places')));
  await assertFails(getDoc(doc(publicDb,'places/pending')));
  await assertFails(setDoc(doc(alice,'places/new'),{name:'Bad',status:'active',ownerUid:'alice'}));
  await assertSucceeds(getDoc(doc(alice,'place_owners/place1')));
  await assertFails(getDoc(doc(bob,'place_owners/place1')));
  await assertFails(setDoc(doc(bob,'place_owners/place1'),{ownerUid:'bob'}));
  await assertFails(getDoc(doc(alice,'place_drafts/private')));
  await assertFails(setDoc(doc(alice,'app_config/public'),{serverFeaturesEnabled:true}));
});

test('feedback is private and deletion tombstones block late writes', {skip:!enabled}, async () => {
  const db = env.authenticatedContext('alice',{email:'alice@example.com'}).firestore();
  await setDoc(doc(db,'users/alice'),profile('alice@example.com'));
  await assertSucceeds(setDoc(doc(db,'feedback/one'),{userId:'alice',message:'Helpful app',createdAt:serverTimestamp()}));
  await assertFails(getDoc(doc(db,'feedback/one')));
  await assertFails(setDoc(doc(db,'feedback/spoof'),{userId:'bob',message:'Spoofed',createdAt:serverTimestamp()}));
  await env.withSecurityRulesDisabled((context) => setDoc(doc(context.firestore(),'account_deletions/alice'),{startedAt:serverTimestamp()}));
  await assertFails(setDoc(doc(db,'users/alice'),profile('alice@example.com')));
});

test('uploads require private ownership; public objects cannot be overwritten or contain custom identity metadata', {skip:!enabled}, async () => {
  const placeId = 'x'.repeat(20);
  await env.withSecurityRulesDisabled(async (context) => {
    const {Timestamp} = require('firebase/firestore');
    const db = context.firestore();
    await setDoc(doc(db,'users/alice'),profile('alice@example.com'));
    await setDoc(doc(db,`place_drafts/${placeId}`),{ownerUid:'alice',status:'uploading',imageCount:1,expiresAt:Timestamp.fromMillis(Date.now()+60000)});
  });
  const alice = env.authenticatedContext('alice').storage();
  const bob = env.authenticatedContext('bob').storage();
  const bytes = new Uint8Array([255,216,255,1]);
  await assertSucceeds(uploadBytes(ref(alice,`uploads/${placeId}/0`),bytes,{contentType:'image/jpeg'}));
  await assertFails(uploadBytes(ref(bob,`uploads/${placeId}/0`),bytes,{contentType:'image/jpeg'}));
  await assertFails(uploadBytes(ref(alice,`uploads/${placeId}/1`),bytes,{contentType:'image/jpeg'}));
  await assertFails(uploadBytes(ref(alice,`uploads/${placeId}/0`),bytes,{contentType:'image/jpeg',customMetadata:{ownerUid:'alice'}}));
  await assertFails(uploadBytes(ref(alice,`places/${placeId}/images/0.jpg`),bytes,{contentType:'image/jpeg'}));
  await assertFails(getBytes(ref(alice,`uploads/${placeId}/0`)));
  await assertFails(getMetadata(ref(bob,'users/alice/avatars/avatar')));
});
