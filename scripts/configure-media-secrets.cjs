// Run through setup-cloudinary.cjs. No secret is printed or saved
// to a workspace file. Wrangler receives its secret values through stdin.
const {spawnSync} = require('node:child_process');
const {resolve} = require('node:path');
const {writeFileSync} = require('node:fs');
const auth = require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
const {credentialError,validateCredentials}=require('./cloudinary-credentials.cjs');
const project='travelmate-7be25', cloud='euivpndz';
const key=process.env.TRAVELMATE_CLOUDINARY_API_KEY;
const secret=process.env.TRAVELMATE_CLOUDINARY_API_SECRET;
let createdKey;
let access;
const status=(success,message)=>writeFileSync(resolve('build/media-setup-status.json'),JSON.stringify({success,message}));

async function google(url,body,method='POST') {
  const response=await fetch(url,{method,headers:{Authorization:`Bearer ${access}`,'Content-Type':'application/json'},
    ...(body===undefined?{}:{body:JSON.stringify(body)}),signal:AbortSignal.timeout(30000)});
  if (!response.ok) throw new Error(`Google project setup failed (${response.status}). Check IAM permissions for ${project}.`);
  return response.status===204?{}:response.json();
}

(async()=>{
  validateCredentials(key,secret);
  const basic='Basic '+Buffer.from(`${key}:${secret}`).toString('base64');
  const ping=await fetch(`https://api.cloudinary.com/v1_1/${cloud}/ping`,{headers:{Authorization:basic},signal:AbortSignal.timeout(20000)});
  if (!ping.ok) {
    const details=await ping.json().catch(()=>null);
    throw new Error(credentialError(ping.status,details,cloud));
  }
  console.log('Cloudinary account verified.');
  const settings={unsigned:'false',allowed_formats:'jpg,jpeg,png,webp',max_file_size:String(5*1024*1024),overwrite:'false',use_filename:'false'};
  const preset='travelmate_places_signed';
  const presetUrl=`https://api.cloudinary.com/v1_1/${cloud}/upload_presets`;
  const existing=await fetch(`${presetUrl}/${preset}`,{headers:{Authorization:basic},signal:AbortSignal.timeout(20000)});
  if (!existing.ok && existing.status!==404) throw new Error('Cloudinary upload preset could not be inspected.');
  const presetResponse=await fetch(existing.ok?`${presetUrl}/${preset}`:presetUrl,{
    method:existing.ok?'PUT':'POST',headers:{Authorization:basic,'Content-Type':'application/x-www-form-urlencoded'},
    body:new URLSearchParams({...settings,...(existing.ok?{}:{name:preset})}),signal:AbortSignal.timeout(20000)});
  if (!presetResponse.ok) throw new Error(`Cloudinary signed upload preset could not be configured (${presetResponse.status}).`);
  console.log('Signed image preset configured: JPEG/PNG/WebP, up to 5 MB.');
  const account=auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Sign in with Firebase CLI before configuring the backend.');
  access=(await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  const email=`travelmate-media@${project}.iam.gserviceaccount.com`;
  const accountUrl=`https://iam.googleapis.com/v1/projects/${project}/serviceAccounts/${email}`;
  const check=await fetch(accountUrl,{headers:{Authorization:`Bearer ${access}`}});
  if (check.status===404) await google(`https://iam.googleapis.com/v1/projects/${project}/serviceAccounts`,{
    accountId:'travelmate-media',serviceAccount:{displayName:'TravelMate media backend'}});
  else if (!check.ok) throw new Error(`Could not inspect the media service account (${check.status}).`);
  const policy=await google(`https://cloudresourcemanager.googleapis.com/v1/projects/${project}:getIamPolicy`,{options:{requestedPolicyVersion:3}});
  const member=`serviceAccount:${email}`;
  policy.bindings??=[];
  let binding=policy.bindings.find((entry)=>entry.role==='roles/datastore.user' && !entry.condition);
  if (!binding) {binding={role:'roles/datastore.user',members:[]};policy.bindings.push(binding);}
  if (!binding.members.includes(member)) {
    binding.members.push(member);
    await google(`https://cloudresourcemanager.googleapis.com/v1/projects/${project}:setIamPolicy`,{policy});
  }
  createdKey=await google(`${accountUrl}/keys`,{privateKeyType:'TYPE_GOOGLE_CREDENTIALS_FILE',keyAlgorithm:'KEY_ALG_RSA_2048'});
  const serviceAccount=Buffer.from(createdKey.privateKeyData,'base64').toString('utf8');
  const {Firestore}=await import('../cloudflare/src/firestore.mjs');
  const {Cloudinary,photoId}=await import('../cloudflare/src/cloudinary.mjs');
  const environment={FIREBASE_PROJECT_ID:project,CLOUDINARY_CLOUD_NAME:cloud,
    CLOUDINARY_API_KEY:key,CLOUDINARY_API_SECRET:secret,FIREBASE_SERVICE_ACCOUNT:serviceAccount};
  const database=new Firestore(environment);
  let databaseReady=false;
  let databaseFailure;
  for(let attempt=0;attempt<24;attempt++) {
    try {await database.transaction((tx)=>tx.get('app_config/public'));databaseReady=true;break;}
    catch(error) {
      databaseFailure={status:error.status||'network',code:/^[A-Za-z_]+$/.test(error.code||'')?error.code:'unavailable'};
      if(attempt===0)console.log(`Waiting for backend identity readiness (HTTP ${databaseFailure.status}, ${databaseFailure.code})…`);
      if(attempt<23)await new Promise((resolve)=>setTimeout(resolve,5000));
    }
  }
  if(!databaseReady) throw new Error(`The media service account cannot read Firestore (HTTP ${databaseFailure.status}, ${databaseFailure.code}). Credentials were not printed. Check the project API/permission setup.`);
  console.log('Backend Firestore permissions verified.');
  const images=new Cloudinary(environment);
  const testId=require('node:crypto').randomBytes(10).toString('hex');
  const publicId=photoId(testId,0);
  try {
    const sharp=require('../functions/node_modules/sharp');
    const image=await sharp({create:{width:32,height:32,channels:3,background:'#00aa88'}})
      .jpeg().withMetadata({exif:{IFD0:{Artist:'private-setup-check'}}}).toBuffer();
    const authorization=await images.authorize(testId,0);
    const form=new FormData();
    for(const [name,value] of Object.entries(authorization.fields))form.set(name,String(value));
    form.set('file',new Blob([image],{type:'image/jpeg'}),'photo.jpg');
    const uploaded=await fetch(`https://api.cloudinary.com/v1_1/${cloud}/image/upload`,{method:'POST',body:form,signal:AbortSignal.timeout(30000)});
    if(!uploaded.ok)throw new Error(`Signed Cloudinary test upload failed (${uploaded.status}). Check the signed preset and credentials.`);
    const resource=await images.resource(publicId);
    if(!images.valid(resource,publicId))throw new Error('Cloudinary test image did not satisfy image limits.');
    const delivered=await fetch(`https://res.cloudinary.com/${cloud}/image/upload/v${resource.version}/${publicId}.jpg`,{signal:AbortSignal.timeout(20000)});
    if(!delivered.ok)throw new Error('Cloudinary image delivery check failed.');
    const metadata=await sharp(Buffer.from(await delivered.arrayBuffer())).metadata();
    if(metadata.exif)throw new Error('Cloudinary did not remove the test photo metadata.');
    console.log('Signed photo upload, image delivery, and EXIF removal verified.');
  } finally {await images.destroy(publicId).catch(()=>{});}
  const result=spawnSync(process.execPath,[resolve('cloudflare/node_modules/wrangler/bin/wrangler.js'),'secret','bulk'],{
    cwd:resolve('cloudflare'),encoding:'utf8',
    input:JSON.stringify({CLOUDINARY_API_KEY:key,CLOUDINARY_API_SECRET:secret,FIREBASE_SERVICE_ACCOUNT:serviceAccount}),
    env:{...process.env,WRANGLER_SEND_METRICS:'false'},
  });
  if (result.status!==0) throw new Error('Cloudflare secret upload failed. Check the Cloudflare account and deployed worker.');
  console.log('Credentials stored as Cloudflare Worker secrets. No secret files were created.');
  console.log('Local setup finished. The app feature flag will be enabled after the backend checks pass.');
  createdKey=null;
  status(true,'Cloudflare credentials configured.');
})().catch(async(error)=>{
  if (createdKey?.name && access) await google(`https://iam.googleapis.com/v1/${createdKey.name}`,undefined,'DELETE').catch(()=>{});
  status(false,error.message);console.error(error.message);process.exitCode=1;
});
