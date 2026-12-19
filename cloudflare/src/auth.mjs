import {createRemoteJWKSet, importPKCS8, jwtVerify, SignJWT} from 'jose';

const keys = createRemoteJWKSet(new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'));
let oauth;
let signingKey;

export async function verifyFirebaseToken(token, project, resolver = keys) {
  return (await verifyFirebaseIdentity(token, project, resolver)).uid;
}

export async function verifyFirebaseIdentity(token, project, resolver = keys) {
  const {payload} = await jwtVerify(token, resolver, {
    algorithms:['RS256'], issuer:`https://securetoken.google.com/${project}`, audience:project,
    requiredClaims:['exp','iat','auth_time','sub'], clockTolerance:5,
  });
  const now = Date.now()/1000;
  if (typeof payload.sub !== 'string' || !/^[A-Za-z0-9:_-]{1,128}$/.test(payload.sub) || payload.iat > now + 5 ||
      typeof payload.auth_time !== 'number' || payload.auth_time > now + 5) throw new Error('Invalid Firebase claims.');
  return {uid:payload.sub,phoneNumber:typeof payload.phone_number==='string'?payload.phone_number:null};
}

export async function googleAccessToken(env, transport = (...args) => fetch(...args)) {
  if (oauth?.source === env.FIREBASE_SERVICE_ACCOUNT && oauth.expires > Date.now()+60000) return oauth.token;
  const account = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);
  if (account.project_id !== env.FIREBASE_PROJECT_ID || !account.client_email || !account.private_key) throw new Error('Invalid service account.');
  if (signingKey?.source !== env.FIREBASE_SERVICE_ACCOUNT) {
    signingKey = {source:env.FIREBASE_SERVICE_ACCOUNT, key:await importPKCS8(account.private_key,'RS256')};
  }
  const assertion = await new SignJWT({scope:'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/identitytoolkit'})
    .setProtectedHeader({alg:'RS256',typ:'JWT',...(account.private_key_id?{kid:account.private_key_id}:{})}).setIssuer(account.client_email)
    .setAudience('https://oauth2.googleapis.com/token').setIssuedAt().setExpirationTime('1h').sign(signingKey.key);
  const response = await transport('https://oauth2.googleapis.com/token',{
    method:'POST', headers:{'Content-Type':'application/x-www-form-urlencoded'},
    body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion}),
    signal:AbortSignal.timeout(15000),
  });
  if (!response.ok) {
    const detail=await response.json().catch(()=>({}));
    const error=new Error('Service authorization unavailable.');
    error.status=response.status;
    error.code=typeof detail.error==='string'&&/^[a-z_]+$/.test(detail.error)?detail.error:'oauth_error';
    if(typeof detail.error_description==='string') {
      if(/signature/i.test(detail.error_description))error.code='invalid_jwt_signature';
      else if(/timeframe|iat|exp |expired|clock/i.test(detail.error_description))error.code='jwt_timeframe';
      else if(/account.*disabled|disabled.*account/i.test(detail.error_description))error.code='account_disabled';
    }
    throw error;
  }
  const data = await response.json();
  if (typeof data.access_token !== 'string') throw new Error('Service authorization unavailable.');
  oauth = {source:env.FIREBASE_SERVICE_ACCOUNT,token:data.access_token,expires:Date.now()+Number(data.expires_in)*1000};
  return oauth.token;
}
