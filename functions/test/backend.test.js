const {test} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase/app');
const {getAuth, connectAuthEmulator, createUserWithEmailAndPassword} = require('firebase/auth');
const {getFirestore, connectFirestoreEmulator, doc, setDoc, getDoc, serverTimestamp} = require('firebase/firestore');
const {getStorage, connectStorageEmulator, ref, uploadBytes, getBytes} = require('firebase/storage');
const {getFunctions, connectFunctionsEmulator, httpsCallable} = require('firebase/functions');
const sharp = require('sharp');
const {initializeApp:initializeAdminApp,deleteApp:deleteAdminApp}=require('firebase-admin/app');
const {getFirestore:getAdminFirestore}=require('firebase-admin/firestore');
const enabled = !!process.env.FIREBASE_AUTH_EMULATOR_HOST && !!process.env.FIREBASE_STORAGE_EMULATOR_HOST;

test('real callable flow publishes anonymous destinations, strips photo metadata, and deletes private account data', {skip:!enabled, timeout:120000}, async () => {
  const app = initializeApp({projectId:'demo-travelmate',apiKey:'demo-emulator-key',appId:'demo-emulator-app',storageBucket:'demo-travelmate.appspot.com'}, 'backend-tests');
  const auth = getAuth(app); connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});
  const db = getFirestore(app); connectFirestoreEmulator(db,'127.0.0.1',8080);
  const storage = getStorage(app); connectStorageEmulator(storage,'127.0.0.1',9199);
  const functions = getFunctions(app,'us-central1'); connectFunctionsEmulator(functions,'127.0.0.1',5001);
  const adminApp=initializeAdminApp({projectId:'demo-travelmate'},'plan-deletion-check');
  const adminDb=getAdminFirestore(adminApp);
  try {
    await assert.rejects(httpsCallable(functions,'beginPlaceUpload')({}));
    const email = `traveler-${Date.now()}@example.com`;
    const result = await createUserWithEmailAndPassword(auth,email,'EmulatorTestOnly123!');
    const uid = result.user.uid;
    await setDoc(doc(db,`users/${uid}`),{displayName:'Private Traveler',email,googlePhotoUrl:'',mobileNumber:'',photoPath:'',createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    const id = `test${Date.now()}`.padEnd(20,'a');
    const input = {requestId:id,name:'Test Beach',description:'A quiet beach for emulator verification.',category:'Beach',
      address:'Test coast',city:'Matara',country:'Sri Lanka',latitude:5.95,longitude:80.45,imageCount:1};
    const begin = httpsCallable(functions,'beginPlaceUpload');
    assert.equal((await begin(input)).data.placeId,id);
    assert.equal((await begin(input)).data.placeId,id); // Retries must not create another place.
    await assert.rejects(begin({...input,ownerUid:'spoofed'}));
    const image = await sharp({create:{width:64,height:64,channels:3,background:'#00aa88'}})
      .jpeg().withMetadata({exif:{IFD0:{Artist:uid}}}).toBuffer();
    await uploadBytes(ref(storage,`uploads/${id}/0`),image,{contentType:'image/jpeg'});
    await uploadBytes(ref(storage,`uploads/${id}/0`),image,{contentType:'image/jpeg'}); // Retry an interrupted upload.
    const publish = httpsCallable(functions,'publishPlace');
    assert.equal((await publish({placeId:id})).data.placeId,id);
    assert.equal((await begin(input)).data.published,true); // A lost response must not require re-uploading public media.
    assert.equal((await publish({placeId:id})).data.placeId,id);
    const place = (await getDoc(doc(db,`places/${id}`))).data();
    assert.equal(place.status,'active');
    assert.ok(!JSON.stringify(place).includes(uid));
    assert.ok(!JSON.stringify(place).includes(email));
    assert.ok(!Object.keys(place).some((key) => /author|owner|contributor|user/i.test(key)));
    const metadata = await sharp(Buffer.from(await getBytes(ref(storage,place.imagePaths[0])))).metadata();
    assert.equal(metadata.exif,undefined);
    await setDoc(doc(db,`users/${uid}/saved_places/${id}`),{savedAt:serverTimestamp()});
    await setDoc(doc(db,`users/${uid}/visited_places/${id}`),{visitedAt:serverTimestamp()});
    await setDoc(doc(db,`feedback/${id}`),{userId:uid,message:'Emulator feedback',createdAt:serverTimestamp()});
    await setDoc(doc(db,`users/${uid}/travel_plans/private-trip`),{title:'Private itinerary',notes:'',departure:serverTimestamp(),stops:[],createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    await adminDb.doc(`trip_service_users/${uid}`).set({day:'2026-11-21',count:1});
    assert.equal((await httpsCallable(functions,'deleteMyAccount')({})).data.deleted,true);
    assert.equal((await adminDb.doc(`users/${uid}/travel_plans/private-trip`).get()).exists,false);
    assert.equal((await adminDb.doc(`trip_service_users/${uid}`).get()).exists,false);
    // Community content survives deletion, with no creator link.
    assert.equal((await getDoc(doc(db,`places/${id}`))).data().status,'active');
    await assert.rejects(setDoc(doc(db,`users/${uid}`),{displayName:'late write'}));
  } finally { await deleteApp(app); await deleteAdminApp(adminApp); }
});
