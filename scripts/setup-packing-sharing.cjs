// Grants the existing private backend identity read-only account lookup.
// Reuses local Firebase CLI sign-in; never prints or writes credentials.
const {resolve}=require('node:path');
const auth=require(resolve(__dirname,'../.tools/firebase/node_modules/firebase-tools/lib/auth.js'));
(async()=>{
  const account=auth.getGlobalDefaultAccount();
  if(!account)throw new Error('Sign in with Firebase CLI first.');
  const token=(await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  const project='travelmate-7be25',member=`serviceAccount:travelmate-media@${project}.iam.gserviceaccount.com`;
  const call=async(action,body)=>{
    const response=await fetch(`https://cloudresourcemanager.googleapis.com/v1/projects/${project}:${action}`,{
      method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(20000)});
    if(!response.ok)throw new Error(`Backend permission setup failed (HTTP ${response.status}).`);
    return response.json();
  };
  const policy=await call('getIamPolicy',{options:{requestedPolicyVersion:3}});
  policy.bindings??=[];
  let binding=policy.bindings.find(b=>b.role==='roles/firebaseauth.viewer'&&!b.condition);
  if(!binding){binding={role:'roles/firebaseauth.viewer',members:[]};policy.bindings.push(binding);}
  if(!binding.members.includes(member)){
    binding.members.push(member);
    await call('setIamPolicy',{policy});
  }
  console.log('Packing sharing: existing backend identity has read-only Firebase account lookup.');
})().catch(error=>{console.error(error.message);process.exitCode=1;});
