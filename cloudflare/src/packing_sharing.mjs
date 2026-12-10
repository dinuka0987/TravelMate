import {googleAccessToken} from './auth.mjs';
import {timestamp} from './firestore.mjs';

export const sharedListId=(owner,list)=>`${owner}_${list}`;
export const planGrantPath=(owner,plan,friend)=>`shared_plan_access/${owner}_${plan}_${friend}`;
const listPath=(owner,list)=>`users/${owner}/packing_lists/${list}`;
const indexPath=(owner,list,friend)=>`users/${friend}/shared_packing_lists/${sharedListId(owner,list)}`;
const validUid=value=>typeof value==='string'&&/^[A-Za-z0-9:_-]{1,128}$/.test(value);
const validId=value=>typeof value==='string'&&/^[A-Za-z0-9]{20}$/.test(value);

export async function lookupPackingFriend(email,env,transport=fetch) {
  const token=await googleAccessToken(env,transport);
  const response=await transport(`https://identitytoolkit.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/accounts:lookup`,{
    method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},
    body:JSON.stringify({email:[email]}),signal:AbortSignal.timeout(15000),
  });
  if(!response.ok)throw new Error('Account lookup unavailable.');
  const account=(await response.json()).users?.[0];
  return account && !account.disabled && account.emailVerified===true && validUid(account.localId)
    && typeof account.email==='string' && account.email.toLowerCase()===email.toLowerCase()
    ? {uid:account.localId,email:account.email} : null;
}
async function active(tx,uid,fail) {
  const [user,deleting]=await Promise.all([tx.get(`users/${uid}`),tx.get(`account_deletions/${uid}`)]);
  if(!user||deleting)fail(403,'failed-precondition','An active TravelMate account is required.');
  return user;
}
// Read every grant before queuing writes. Transactions serialize membership and
// linked-plan changes, including grants supplied by several packing lists.
async function grants(tx,owner,oldPlan,newPlan,members) {
  const paths=[...new Set([oldPlan,newPlan].filter(Boolean).flatMap(plan=>members.map(friend=>planGrantPath(owner,plan,friend))))];
  return new Map(await Promise.all(paths.map(async path=>[path,await tx.get(path)])));
}
function changeGrant(tx,cache,owner,plan,friend,list,add) {
  if(!plan)return;
  const path=planGrantPath(owner,plan,friend);
  const ids=new Set(cache.get(path)?.listIds||[]);
  if(add)ids.add(list);else ids.delete(list);
  const direct=cache.get(path)?.direct===true;
  if(ids.size||direct)tx.set(path,{ownerUid:owner,friendUid:friend,planId:plan,listIds:[...ids],direct});
  else tx.delete(path);
}
export async function packingShareRequest(path,input,{db,uid,env,fail,lookup=lookupPackingFriend,transport}) {
  if(!input||typeof input!=='object'||Array.isArray(input)||!validId(input.listId))fail(400,'invalid-argument','Choose a valid packing list.');
  const allowed=path.endsWith('/share')?['listId','email']:path.endsWith('/remove')?['ownerUid','listId','friendUid']:
    path.endsWith('/update')?['listId','title','participants','planId']:['listId'];
  if(Object.keys(input).some(key=>!allowed.includes(key)))fail(400,'invalid-argument','Invalid sharing request.');
  let friend;
  if(path.endsWith('/share')) {
    if(typeof input.email!=='string'||input.email.length>254||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(input.email.trim()))fail(400,'invalid-argument','Enter a valid email address.');
    await db.transaction(async tx=>{
      await active(tx,uid,fail);
      const source=await tx.get(listPath(uid,input.listId));
      if(!source||source.deleting)fail(404,'not-found','This packing list is no longer available.');
      const counter=await tx.get(`sharing_limits/${uid}`),day=new Date().toISOString().slice(0,10);
      const count=counter?.day===day?counter.count:0;
      if(count>=100)fail(429,'resource-exhausted','Daily friend lookup limit reached.');
      tx.set(`sharing_limits/${uid}`,{day,count:count+1});
    });
    friend=await lookup(input.email.trim().toLowerCase(),env,transport);
    if(!friend)fail(404,'not-found','No registered, verified TravelMate account matches this email.');
    if(friend.uid===uid)fail(400,'invalid-argument','You already own this list.');
  }
  const owner=path.endsWith('/remove')?input.ownerUid:uid;
  if(!validUid(owner))fail(400,'invalid-argument','Invalid list owner.');
  return db.transaction(async tx=>{
    const actor=await active(tx,uid,fail);
    const location=listPath(owner,input.listId),list=await tx.get(location);
    if(!list)fail(404,'not-found','This packing list is no longer available.');
    const members=list.memberUids||[];
    if(path.endsWith('/remove')) {
      if(!validUid(input.friendUid)||(uid!==owner&&uid!==input.friendUid))fail(403,'permission-denied','Only the owner can remove another friend.');
      const target=input.friendUid;
      if(uid!==owner&&!members.includes(uid))fail(403,'permission-denied','This shared list is unavailable.');
      const cache=await grants(tx,owner,list.planId,'',[target]);
      const remaining=members.filter(id=>id!==target);
      tx.set(location,{...list,memberUids:remaining,participants:remaining.length+1,updatedAt:timestamp()});
      tx.delete(`${location}/members/${target}`);
      tx.delete(indexPath(owner,input.listId,target));
      changeGrant(tx,cache,owner,list.planId,target,input.listId,false);
      return {removed:true};
    }
    if(list.deleting)fail(409,'failed-precondition','This list is being deleted.');
    if(path.endsWith('/share')) {
      const profile=await active(tx,friend.uid,fail);
      if(members.includes(friend.uid)) {
        if(list.participants!==members.length+1)tx.set(location,{...list,participants:members.length+1,updatedAt:timestamp()});
        return {shared:true};
      }
      if(members.length>=20)fail(409,'resource-exhausted','A list can be shared with up to 20 friends.');
      if(list.planId&&!await tx.get(`users/${owner}/travel_plans/${list.planId}`))fail(409,'failed-precondition','Remove or replace the deleted linked plan before sharing.');
      const cache=await grants(tx,owner,'',list.planId,[friend.uid]);
      tx.set(location,{...list,memberUids:[...members,friend.uid],participants:members.length+2,updatedAt:timestamp()});
      tx.set(`${location}/members/${friend.uid}`,{uid:friend.uid,email:friend.email,
        displayName:typeof profile.displayName==='string'?profile.displayName:friend.email,joinedAt:timestamp()});
      tx.set(indexPath(owner,input.listId,friend.uid),{ownerUid:owner,listId:input.listId,
        ownerName:typeof actor.displayName==='string'?actor.displayName:'',createdAt:timestamp()});
      changeGrant(tx,cache,owner,list.planId,friend.uid,input.listId,true);
      return {shared:true};
    }
    if(path.endsWith('/update')) {
      if(typeof input.title!=='string'||!input.title.trim()||input.title.trim().length>80||
        !(input.planId===''||validId(input.planId)))fail(400,'invalid-argument','Check the name, participants and linked plan.');
      if(input.planId&&!await tx.get(`users/${owner}/travel_plans/${input.planId}`))fail(404,'not-found','Choose one of your existing travel plans.');
      const cache=await grants(tx,owner,list.planId,input.planId,members);
      if(input.planId!==list.planId)for(const target of members) {
        changeGrant(tx,cache,owner,list.planId,target,input.listId,false);
        changeGrant(tx,cache,owner,input.planId,target,input.listId,true);
      }
      tx.set(location,{...list,title:input.title.trim(),participants:members.length+1,planId:input.planId,updatedAt:timestamp()});
      return {updated:true};
    }
    if(path.endsWith('/begin-delete')) {
      const cache=await grants(tx,owner,list.planId,'',members);
      for(const target of members) {
        tx.delete(`${location}/members/${target}`);
        tx.delete(indexPath(owner,input.listId,target));
        changeGrant(tx,cache,owner,list.planId,target,input.listId,false);
      }
      tx.set(location,{...list,memberUids:[],participants:1,deleting:true,updatedAt:timestamp()});
      return {deleting:true};
    }
    fail(404,'not-found','Sharing operation unavailable.');
  });
}
