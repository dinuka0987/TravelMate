// Creates temporary real Firebase accounts, verifies the deployed avatar flow,
// then deletes those accounts/profiles. Credentials stay in memory only.
const {readFileSync}=require('node:fs');
const {randomBytes,createHash}=require('node:crypto');
const auth=require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
const project='travelmate-7be25';
const endpoint='https://travelmate-media.travelmate-media-worker.workers.dev';
const base=`https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`;
async function json(url,options,label) {
  const response=await fetch(url,{...options,signal:AbortSignal.timeout(90000)});
  if(!response.ok) {
    const detail=await response.json().catch(()=>({}));
    const reason=detail.error?.reason;
    throw Error(`${label} failed (HTTP ${response.status}${typeof reason==='string'&&/^[a-z0-9-]+$/.test(reason)?`, ${reason}`:''}).`);
  }
  return response.json();
}
(async()=>{
  const options=readFileSync('lib/firebase_options.dart','utf8');
  const block=options.match(/static const FirebaseOptions android = FirebaseOptions\(([\s\S]*?)\);/)?.[1];
  const key=block?.match(/apiKey: '([^']+)'/)?.[1];
  if(!key)throw Error('Android Firebase configuration is missing.');
  const account=auth.getGlobalDefaultAccount();
  if(!account)throw Error('Sign in to the Firebase CLI first.');
  const token=await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform']);
  const admin={Authorization:`Bearer ${token.access_token}`,'Content-Type':'application/json'};
  const health=await json(endpoint+'/health',{},'Backend health');
  if(!health.ready||!health.profilePhotos)throw Error('Profile backend is not ready.');
  const probe=await fetch(base+'/users/avatar-connection-probe-'+randomBytes(8).toString('hex'),{headers:admin});
  if(probe.status!==404)throw Error('Admin cleanup access is unavailable.');
  const users=[];
  try {
    for(let i=0;i<2;i++) {
      const email=`avatar-check-${randomBytes(10).toString('hex')}@example.invalid`;
      const user=await json(`https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${key}`,{
        method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password:randomBytes(24).toString('base64url'),returnSecureToken:true})},'Temporary test account');
      const record={uid:user.localId,idToken:user.idToken,uploaded:false};users.push(record);
      await json(base+':commit',{method:'POST',headers:{Authorization:`Bearer ${user.idToken}`,'Content-Type':'application/json'},body:JSON.stringify({writes:[{
        update:{name:`projects/${project}/databases/(default)/documents/users/${user.localId}`,fields:{
          displayName:{stringValue:'Avatar integration check'},email:{stringValue:email},googlePhotoUrl:{stringValue:''},mobileNumber:{stringValue:''},photoPath:{stringValue:''}}},
        updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'},{fieldPath:'updatedAt',setToServerValue:'REQUEST_TIME'}],
      }]})},'Temporary profile');
    }
    const [owner,other]=users;
    const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jhV8AAAAASUVORK5CYII=','base64');
    const saved=await json(endpoint+'/v1/profile/avatar',{method:'POST',headers:{Authorization:`Bearer ${owner.idToken}`,'Content-Type':'image/png'},body:png},'Live photo upload');
    owner.uploaded=true;
    if(!/^cloudinary:avatar:[a-f0-9]{32}:[1-9][0-9]*$/.test(saved.photoPath))throw Error('Unexpected private photo reference.');
    const read=(user)=>fetch(endpoint+'/v1/profile/avatar/read',{method:'POST',headers:{Authorization:`Bearer ${user.idToken}`,'Content-Type':'application/json'},body:JSON.stringify({photoPath:saved.photoPath})});
    const image=await read(owner);
    if(image.status!==200) {
      const reason=(await image.json().catch(()=>({}))).error?.reason;
      throw Error(`Live photo display failed (HTTP ${image.status}${typeof reason==='string'&&/^[a-z0-9-]+$/.test(reason)?`, ${reason}`:''}).`);
    }
    if(image.headers.get('content-type')!=='image/jpeg'||!(await image.arrayBuffer()).byteLength)throw Error('Live photo display failed.');
    if((await read(other)).status!==404)throw Error('Cross-account photo isolation failed.');
    const id=createHash('sha256').update(`${project}:${owner.uid}`).digest('hex');
    const version=saved.photoPath.split(':').pop();
    const unsigned=await fetch(`https://res.cloudinary.com/euivpndz/image/authenticated/v${version}/travelmate/avatars/${id}.jpg`);
    if(unsigned.ok)throw Error('Unsigned photo access must be blocked.');
    await json(base+':commit',{method:'POST',headers:{Authorization:`Bearer ${owner.idToken}`,'Content-Type':'application/json'},body:JSON.stringify({writes:[{
      update:{name:`projects/${project}/databases/(default)/documents/users/${owner.uid}`,fields:{displayName:{stringValue:'Updated avatar check'},mobileNumber:{stringValue:'+94771234567'}}},
      updateMask:{fieldPaths:['displayName','mobileNumber']},updateTransforms:[{fieldPath:'updatedAt',setToServerValue:'REQUEST_TIME'}],
    }]})},'Profile edit with private photo');
    console.log('Live avatar checks passed: upload, owner display, cross-account isolation, unsigned-access blocking and profile editing.');
  } finally {
    let cleanupFailed=false;
    for(const user of users) {
      const profile=await fetch(base+'/users/'+user.uid,{method:'DELETE',headers:admin});
      if(!profile.ok&&profile.status!==404)cleanupFailed=true;
      // The existing daily worker cleanup deletes this private test asset.
      await fetch(base+'/avatar_limits/'+user.uid+'?updateMask.fieldPaths=checkAfter',{
        method:'PATCH',headers:admin,body:JSON.stringify({fields:{checkAfter:{timestampValue:new Date(0).toISOString()}}})});
      const deleted=await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:delete?key=${key}`,{
        method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({idToken:user.idToken})});
      if(!deleted.ok)cleanupFailed=true;
    }
    if(cleanupFailed)throw Error('Temporary account cleanup needs attention.');
    console.log('Temporary test accounts and profiles deleted; private test images queued for scheduled cleanup.');
  }
})().catch(error=>{console.error(error.message);process.exitCode=1;});
