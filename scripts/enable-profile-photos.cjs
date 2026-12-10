const auth=require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
const endpoint='https://travelmate-media.travelmate-media-worker.workers.dev';
(async()=>{
  const health=await fetch(endpoint+'/health').then(r=>r.json());
  if(!health.ready||!health.profilePhotos||health.projectId!=='travelmate-7be25'||health.cloudName!=='euivpndz')throw Error('Deploy the profile photo backend first.');
  const account=auth.getGlobalDefaultAccount();
  if(!account)throw Error('Sign in to the Firebase CLI first.');
  const token=await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform']);
  const url='https://firestore.googleapis.com/v1/projects/travelmate-7be25/databases/(default)/documents/app_config/public';
  const headers={Authorization:`Bearer ${token.access_token}`,'Content-Type':'application/json'};
  const config=await fetch(url,{headers}).then(r=>r.json());
  if(config.fields?.cloudinaryUploadsEnabled?.booleanValue!==true||config.fields?.mediaBackendUrl?.stringValue!==endpoint)throw Error('The existing Cloudinary configuration is not enabled.');
  const response=await fetch(url+'?updateMask.fieldPaths=profilePhotosEnabled',{
    method:'PATCH',headers,body:JSON.stringify({fields:{profilePhotosEnabled:{booleanValue:true}}})});
  if(!response.ok)throw Error(`Could not enable profile photos (HTTP ${response.status}).`);
  console.log('Private Cloudinary profile photos enabled. Billing settings were not changed.');
})().catch(error=>{console.error(error.message);process.exitCode=1;});
