// Enable uploads only after the local credential checks completed and the
// deployed backend reports the expected project and Cloudinary environment.
const auth=require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
const {readFileSync}=require('node:fs');
const endpoint='https://travelmate-media.travelmate-media-worker.workers.dev';
(async()=>{
  const state=JSON.parse(readFileSync('build/media-setup-status.json','utf8'));
  if(!state.success)throw new Error('Finish scripts/setup-cloudinary.cjs successfully first.');
  const health=await fetch(endpoint+'/health');
  const data=await health.json();
  if(!health.ok || data.ready!==true || data.cloudName!=='euivpndz' || data.projectId!=='travelmate-7be25') {
    throw new Error('The deployed media backend is not ready.');
  }
  const account=auth.getGlobalDefaultAccount();
  if(!account)throw new Error('Sign in to Firebase CLI first.');
  const token=await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform']);
  const fields={mediaProvider:{stringValue:'cloudinary'},cloudinaryCloudName:{stringValue:'euivpndz'},
    cloudinaryUploadsEnabled:{booleanValue:true},mediaBackendUrl:{stringValue:endpoint}};
  const query=new URLSearchParams(Object.keys(fields).map((key)=>['updateMask.fieldPaths',key]));
  const response=await fetch(`https://firestore.googleapis.com/v1/projects/travelmate-7be25/databases/(default)/documents/app_config/public?${query}`,{
    method:'PATCH',headers:{Authorization:`Bearer ${token.access_token}`,'Content-Type':'application/json'},body:JSON.stringify({fields})});
  if(!response.ok)throw new Error(`Could not enable the app upload configuration (${response.status}).`);
  console.log('Cloudinary place uploads enabled. Firebase billing and other server feature flags were not changed.');
})().catch((error)=>{console.error(error.message);process.exitCode=1;});
