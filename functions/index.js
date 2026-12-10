"use strict";
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldValue, Timestamp, GeoPoint} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {getAuth} = require('firebase-admin/auth');
const {onCall, HttpsError} = require('firebase-functions/v2/https');
const {onSchedule} = require('firebase-functions/v2/scheduler');
const {setGlobalOptions} = require('firebase-functions/v2');
const sharp = require('sharp');
const {placeInput, publicPlace} = require('./validation');
const {cleanupPackingSharing} = require('./packing-cleanup');

initializeApp();
// The existing Firestore database is in nam5 (United States).
setGlobalOptions({region: 'us-central1', maxInstances: 5});
const db = getFirestore();
const bucket = () => getStorage().bucket();
const callOptions = {timeoutSeconds: 120, memory: '512MiB'};

async function requireUser(request) {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  const uid = request.auth.uid;
  const [user, deletion] = await Promise.all([
    db.doc(`users/${uid}`).get(), db.doc(`account_deletions/${uid}`).get(),
  ]);
  if (!user.exists || deletion.exists) throw new HttpsError('failed-precondition', 'An active profile is required.');
  return uid;
}

exports.beginPlaceUpload = onCall(callOptions, async (request) => {
  const uid = await requireUser(request);
  let input;
  try { input = placeInput(request.data); }
  catch (error) { throw new HttpsError('invalid-argument', error.message); }
  const placeId = request.data.requestId;
  const draftRef = db.doc(`place_drafts/${placeId}`);
  const counterRef = db.doc(`upload_limits/${uid}`);
  const alreadyPublished = await db.runTransaction(async (transaction) => {
    const [draft, counter, published] = await Promise.all([
      transaction.get(draftRef), transaction.get(counterRef), transaction.get(db.doc(`places/${placeId}`)),
    ]);
    if (draft.exists) {
      if (draft.data().ownerUid !== uid) throw new HttpsError('permission-denied', 'This upload is unavailable.');
      if (Object.keys(input).some((key) => draft.data().input[key] !== input[key])) {
        throw new HttpsError('failed-precondition', 'Retry the original submission or start a new one.');
      }
      if (published.exists) return true;
      const lease = draft.data().leaseUntil;
      if (draft.data().status === 'processing') {
        if (lease && lease.toMillis() > Date.now()) throw new HttpsError('aborted', 'Still processing. Retry shortly.');
        transaction.update(draftRef, {status:'uploading', leaseUntil:FieldValue.delete()});
      }
      return false;
    }
    if (published.exists) throw new HttpsError('already-exists', 'This request has finished.');
    const day = new Date().toISOString().slice(0, 10);
    const count = counter.exists && counter.data().day === day ? counter.data().count : 0;
    if (count >= 10) throw new HttpsError('resource-exhausted', 'Daily place limit reached.');
    transaction.set(counterRef, {day, count: count + 1});
    transaction.create(draftRef, {...input, input, ownerUid: uid, status: 'uploading',
      createdAt: FieldValue.serverTimestamp(), expiresAt: Timestamp.fromMillis(Date.now() + 86400000)});
    transaction.create(db.doc(`place_owners/${placeId}`), {ownerUid: uid, createdAt: FieldValue.serverTimestamp()});
    return false;
  });
  return {placeId, published: alreadyPublished};
});

exports.publishPlace = onCall(callOptions, async (request) => {
  const uid = await requireUser(request);
  const id = request.data?.placeId;
  if (typeof id !== 'string' || !/^[A-Za-z0-9]{20}$/.test(id)) throw new HttpsError('invalid-argument', 'Invalid place.');
  const ref = db.doc(`place_drafts/${id}`);
  const publicRef = db.doc(`places/${id}`);
  const draft = await db.runTransaction(async (transaction) => {
    const [snapshot, published] = await Promise.all([transaction.get(ref), transaction.get(publicRef)]);
    if (!snapshot.exists || snapshot.data().ownerUid !== uid) throw new HttpsError('permission-denied', 'Upload unavailable.');
    if (published.exists) return null;
    const data = snapshot.data();
    if (data.expiresAt.toMillis() < Date.now()) throw new HttpsError('failed-precondition', 'Upload expired.');
    if (data.leaseUntil && data.leaseUntil.toMillis() > Date.now()) throw new HttpsError('aborted', 'Already processing. Retry shortly.');
    transaction.update(ref, {status: 'processing', leaseUntil: Timestamp.fromMillis(Date.now() + 180000)});
    return data;
  });
  if (!draft) return {placeId: id};
  try {
    const imagePaths = [];
    for (let index = 0; index < draft.imageCount; index++) {
      const file = bucket().file(`uploads/${id}/${index}`);
      const [metadata] = await file.getMetadata();
      if (Number(metadata.size) > 5 * 1024 * 1024 || !/^image\/(jpeg|png|webp)$/.test(metadata.contentType)) {
        throw new HttpsError('invalid-argument', 'Invalid photo.');
      }
      const [bytes] = await file.download();
      // Re-encode without EXIF, GPS, original names, or uploader metadata.
      const output = await sharp(bytes, {limitInputPixels: 40000000})
        .rotate().resize({width: 1600, height: 1600, fit: 'inside', withoutEnlargement: true})
        .jpeg({quality: 82}).toBuffer();
      const path = `places/${id}/images/${index}.jpg`;
      await bucket().file(path).save(output, {metadata: {contentType: 'image/jpeg', cacheControl: 'private,max-age=3600'}});
      imagePaths.push(path);
    }
    await db.runTransaction(async (transaction) => {
      const deletion = await transaction.get(db.doc(`account_deletions/${uid}`));
      if (deletion.exists) throw new HttpsError('failed-precondition', 'Account is being deleted.');
      transaction.set(publicRef, publicPlace(draft, imagePaths, FieldValue.serverTimestamp(),
        new GeoPoint(draft.latitude, draft.longitude)));
      transaction.update(ref, {status: 'published', leaseUntil: FieldValue.delete()});
    });
    await bucket().deleteFiles({prefix: `uploads/${id}/`}).catch(() => {});
    return {placeId: id};
  } catch (error) {
    await ref.update({status: 'uploading', leaseUntil: FieldValue.delete()}).catch(() => {});
    // Do not return storage errors/paths that might carry private metadata.
    if (error instanceof HttpsError) throw error;
    throw new HttpsError('failed-precondition', 'Photos could not be processed. Check the files and retry.');
  }
});

exports.deleteMyAccount = onCall({...callOptions, timeoutSeconds: 540}, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  if (Date.now() / 1000 - Number(request.auth.token.auth_time || 0) > 300) {
    throw new HttpsError('unauthenticated', 'Sign in again before deleting your account.');
  }
  const uid = request.auth.uid;
  // Tombstone stops late client writes and in-flight publishing during deletion.
  await db.doc(`account_deletions/${uid}`).set({startedAt: FieldValue.serverTimestamp()});
  await cleanupPackingSharing(db,uid);
  const drafts = await db.collection('place_drafts').where('ownerUid', '==', uid).get();
  for (const draft of drafts.docs) {
    await bucket().deleteFiles({prefix: `uploads/${draft.id}/`});
    const published = await db.doc(`places/${draft.id}`).get();
    if (!published.exists) await bucket().deleteFiles({prefix: `places/${draft.id}/`});
    await draft.ref.delete();
  }
  const owners = await db.collection('place_owners').where('ownerUid', '==', uid).get();
  for (const owner of owners.docs) await owner.ref.delete();
  const feedback = await db.collection('feedback').where('userId', '==', uid).get();
  for (const item of feedback.docs) await item.ref.delete();
  await bucket().deleteFiles({prefix: `users/${uid}/`});
  await db.recursiveDelete(db.doc(`users/${uid}`));
  await db.doc(`upload_limits/${uid}`).delete();
    await db.doc(`trip_service_users/${uid}`).delete();
  try { await getAuth().deleteUser(uid); }
  catch (error) { if (error.code !== 'auth/user-not-found') throw new HttpsError('internal', 'Deletion interrupted. Sign in again and retry.'); }
  // Keep the tombstone to block still-valid ID tokens until they expire.
  return {deleted: true};
});

exports.cleanupExpiredUploads = onSchedule('every 24 hours', async () => {
  const expired = await db.collection('place_drafts').where('expiresAt', '<', Timestamp.now()).limit(100).get();
  for (const draft of expired.docs) {
    await bucket().deleteFiles({prefix: `uploads/${draft.id}/`});
    const published = await db.doc(`places/${draft.id}`).get();
    if (!published.exists) {
      await bucket().deleteFiles({prefix: `places/${draft.id}/`});
      await db.doc(`place_owners/${draft.id}`).delete();
    }
    await draft.ref.delete();
  }
});
