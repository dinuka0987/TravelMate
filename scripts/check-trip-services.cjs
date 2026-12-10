// Creates only a temporary private test account and plans, then removes them.
// Credentials and ID/refresh tokens stay in memory and are never printed.
const {readFileSync}=require('node:fs');
const {randomUUID,randomBytes}=require('node:crypto');
const auth=require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
const project='travelmate-7be25';
const endpoint='https://travelmate-media.travelmate-media-worker.workers.dev';
const firestore=`https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`;
let user,apiKey,adminHeaders;
const planIds=['routing-check-one','routing-check-two'];
async function json(url,options,label) {
  const response=await fetch(url,{...options,signal:AbortSignal.timeout(25000)});
  if(!response.ok)throw Error(`${label} failed (HTTP ${response.status}).`);
  return response.status===204 ? {} : response.json();
}
(async()=>{
  const account=auth.getGlobalDefaultAccount();
  if(!account)throw Error('Sign in with Firebase CLI before running the check.');
  const token=await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform']);
  adminHeaders={Authorization:`Bearer ${token.access_token}`};
  const config=JSON.parse(readFileSync('android/app/google-services.json','utf8'));
  apiKey=config.client[0].api_key[0].current_key;
  const email=`travelmate-check-${randomUUID()}@example.com`;
  user=await json(`https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${encodeURIComponent(apiKey)}`,{
    method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({email,password:randomBytes(24).toString('base64url'),returnSecureToken:true}),
  },'Temporary test account creation');
  const headers={Authorization:`Bearer ${user.idToken}`,'Content-Type':'application/json'};
  const {fields,timestamp}=await import('../cloudflare/src/firestore.mjs');
  const base=`users/${user.localId}`;
  async function write(path,data,create=false) {
    const name=`projects/${project}/databases/(default)/documents/${path}`;
    await json(firestore+':commit',{method:'POST',headers,body:JSON.stringify({writes:[{
      update:{name,fields:fields(data)},
      ...(create?{currentDocument:{exists:false}}:{updateMask:{fieldPaths:Object.keys(data)}}),
      updateTransforms:[...(create?[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}]:[]),
        {fieldPath:'updatedAt',setToServerValue:'REQUEST_TIME'}],
    }]})},'Private profile/plan write');
  }
  await write(base,{displayName:'Temporary routing check',email,googlePhotoUrl:'',mobileNumber:'',photoPath:''},true);
  for(const id of planIds)await write(`${base}/travel_plans/${id}`,{
    title:'Temporary private road trip',notes:'Automated connection check',departure:timestamp(),stops:[],
  },true);
  const stops=[{id:'a'.repeat(20),name:'Colombo',address:'Sri Lanka',latitude:6.9271,longitude:79.8612,
    stayMinutes:0,visited:false,notes:'',placeId:''},
    {id:'b'.repeat(20),name:'Mirissa Beach',address:'Sri Lanka',latitude:5.9458,longitude:80.4597,
    stayMinutes:60,visited:false,notes:'',placeId:''}];
  // The mobile app appends one stop at a time; rules validate each new value.
  for(let count=1;count<=stops.length;count++)await write(`${base}/travel_plans/${planIds[0]}`,{stops:stops.slice(0,count)});
  stops[0].visited=true;
  await write(`${base}/travel_plans/${planIds[0]}`,{stops});
  const saved=await json(`${firestore}/${base}/travel_plans/${planIds[0]}`,{headers},'Private plan read');
  if(saved.fields.stops.arrayValue.values.length!==2)throw Error('The test plan did not retain its stops.');
  async function service(path,input) {
    for(let attempt=0;attempt<3;attempt++) {
      const response=await fetch(endpoint+path,{method:'POST',headers,body:JSON.stringify(input),signal:AbortSignal.timeout(25000)});
      if(response.status===429 && attempt<2){await new Promise(r=>setTimeout(r,1600));continue;}
      if(!response.ok) {
        const data=await response.json().catch(()=>({}));
        const code=typeof data.error?.code==='string' && /^[a-z0-9-]+$/.test(data.error.code)?data.error.code:'unknown';
        const reason=typeof data.error?.reason==='string' && /^[a-z0-9-]+$/.test(data.error.reason)?data.error.reason:'none';
        throw Error(`Live ${path.endsWith('route')?'route':'location'} check failed (HTTP ${response.status}, ${code}, ${reason}).`);
      }
      return response.json();
    }
  }
  const lookup=await service('/v1/plans/locations',{query:'Colombo Sri Lanka'});
  if(!lookup.locations?.length)throw Error('Location lookup returned no results.');
  const route=await service('/v1/plans/route',{coordinates:stops.map(s=>[s.longitude,s.latitude])});
  if(route.legs?.length!==1||!(route.legs[0].seconds>0))throw Error('The live driving estimate was incomplete.');
  if(!Array.isArray(route.geometry)||route.geometry.length<2||route.geometry.some(p=>p.length!==2||!p.every(Number.isFinite)))throw Error('The live route geometry was incomplete.');
  for(const id of planIds)await json(`${firestore}/${base}/travel_plans/${id}`,{method:'DELETE',headers},'Owner plan deletion');
  console.log('Live checks passed: email sign-up, private profile, multiple plans, stop edits/visited state, location lookup, driving estimate, and owner deletion.');
  console.log(`Sample Colombo–Mirissa driving estimate: ${Math.ceil(route.legs[0].seconds/60)} minutes, ${(route.legs[0].meters/1000).toFixed(1)} km (no live traffic).`);
})().catch(error=>{console.error(error.message);process.exitCode=1;}).finally(async()=>{
  if(!user)return;
  const paths=[...planIds.map(id=>`users/${user.localId}/travel_plans/${id}`),`users/${user.localId}`,`trip_service_users/${user.localId}`];
  let clean=true;
  for(const path of paths) {
    try {const response=await fetch(`${firestore}/${path}`,{method:'DELETE',headers:adminHeaders,signal:AbortSignal.timeout(15000)});if(!response.ok&&response.status!==404)clean=false;}
    catch {clean=false;}
  }
  try {await json(`https://identitytoolkit.googleapis.com/v1/accounts:delete?key=${encodeURIComponent(apiKey)}`,{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({idToken:user.idToken}),
  },'Temporary account cleanup');}catch{clean=false;}
  console.log(clean?'Temporary test account and private data removed.':'Temporary test cleanup was incomplete. Check the project before repeating.');
  if(!clean)process.exitCode=1;
});
