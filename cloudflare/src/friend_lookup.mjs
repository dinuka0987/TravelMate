import {googleAccessToken} from './auth.mjs';
import {timestamp} from './firestore.mjs';

export const phoneDiscoveryPath=uid=>`users/${uid}/sharing_settings/phone`;
const internationalPhone=/^\+[1-9][0-9]{6,14}$/;

export function friendContact(input,fail) {
  const hasEmail=Object.hasOwn(input,'email'),hasPhone=Object.hasOwn(input,'phoneNumber');
  if(hasEmail===hasPhone)fail(400,'invalid-argument','Enter one email address or mobile number.');
  if(hasPhone) {
    if(typeof input.phoneNumber!=='string'||!internationalPhone.test(input.phoneNumber))
      fail(400,'invalid-argument','Enter a mobile number with its country code.');
    return {value:input.phoneNumber,field:'phoneNumber'};
  }
  if(typeof input.email!=='string'||input.email.length>254||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(input.email.trim()))
    fail(400,'invalid-argument','Enter a valid email address.');
  return {value:input.email.trim().toLowerCase(),field:'email'};
}

export async function countFriendLookup(tx,uid,contact,fail,actorPhone) {
  const byPhone=contact.field==='phoneNumber';
  const phoneEnabled=(await tx.get('app_config/public'))?.phoneSharingEnabled===true;
  if(byPhone&&!phoneEnabled)
    fail(503,'unavailable','Adding friends by mobile number is unavailable.');
  if(byPhone&&(!actorPhone||!internationalPhone.test(actorPhone)))
    fail(403,'failed-precondition','Verify your mobile number before adding friends.');
  if(!byPhone&&phoneEnabled)
    fail(400,'invalid-argument','Add friends using their mobile number.');
  const path=`sharing_limits/${uid}`;
  const counter=await tx.get(path),day=new Date().toISOString().slice(0,10);
  const count=counter?.day===day?counter.count:0;
  const phoneCount=counter?.day===day?counter.phoneCount??0:0;
  if(count>=100||(byPhone&&phoneCount>=20))
    fail(429,'resource-exhausted','Daily friend lookup limit reached.');
  tx.set(path,{day,count:count+1,phoneCount:phoneCount+(byPhone?1:0)});
}

export async function lookupFriend(value,env,transport=fetch,field='email') {
  const token=await googleAccessToken(env,transport);
  const response=await transport(`https://identitytoolkit.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/accounts:lookup`,{
    method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},
    body:JSON.stringify({[field]:[value]}),signal:AbortSignal.timeout(15000),
  });
  if(!response.ok)throw new Error('Account lookup unavailable.');
  const account=(await response.json()).users?.[0];
  if(!account||account.disabled||typeof account.localId!=='string'||!/^[A-Za-z0-9:_-]{1,128}$/.test(account.localId))return null;
  if(field==='phoneNumber')return account.phoneNumber===value?{uid:account.localId,email:''}:null;
  return account.emailVerified===true&&typeof account.email==='string'&&account.email.toLowerCase()===value
    ? {uid:account.localId,email:account.email}:null;
}

export function friendNotFound(contact,fail) {
  fail(404,'not-found',contact.field==='phoneNumber'
    ? 'No discoverable account matches this number. Ask your friend to verify their number and turn on mobile discovery.'
    : 'No registered, verified TravelMate account matches this email.');
}

export async function friendMember(tx,friend,contact,fail) {
  const [profile,deleting,discovery]=await Promise.all([
    tx.get(`users/${friend.uid}`),tx.get(`account_deletions/${friend.uid}`),
    contact.field==='phoneNumber'?tx.get(phoneDiscoveryPath(friend.uid)):null,
  ]);
  if(contact.field==='phoneNumber'&&(!profile||deleting||discovery?.phoneNumber!==contact.value))
    friendNotFound(contact,fail);
  if(!profile||deleting)fail(403,'failed-precondition','An active TravelMate account is required.');
  return {uid:friend.uid,email:friend.email,
    displayName:profile.displayName?.trim()||friend.email||'Traveler',joinedAt:timestamp()};
}
