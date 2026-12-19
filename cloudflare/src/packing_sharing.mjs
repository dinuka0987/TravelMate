import {timestamp} from './firestore.mjs';
import {countFriendLookup,friendContact,friendMember,friendNotFound,lookupFriend} from './friend_lookup.mjs';

export const sharedListId=(owner,list)=>`${owner}_${list}`;
export const planGrantPath=(owner,plan,friend)=>`shared_plan_access/${owner}_${plan}_${friend}`;
const listPath=(owner,list)=>`users/${owner}/packing_lists/${list}`;
const indexPath=(owner,list,friend)=>`users/${friend}/shared_packing_lists/${sharedListId(owner,list)}`;
const validUid=value=>typeof value==='string'&&/^[A-Za-z0-9:_-]{1,128}$/.test(value);
const validId=value=>typeof value==='string'&&/^[A-Za-z0-9]{20}$/.test(value);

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
export async function packingShareRequest(path,input,{db,uid,actorPhone,env,fail,lookup=lookupFriend,transport}) {
  if(!input||typeof input!=='object'||Array.isArray(input)||!validId(input.listId))fail(400,'invalid-argument','Choose a valid packing list.');
  const allowed=path.endsWith('/share')?['listId','email','phoneNumber']:path.endsWith('/remove')?['ownerUid','listId','friendUid']:
    path.endsWith('/update')?['listId','title','participants','planId']:['listId'];
  if(Object.keys(input).some(key=>!allowed.includes(key)))fail(400,'invalid-argument','Invalid sharing request.');
  let friend,contact;
  if(path.endsWith('/share')) {
    contact=friendContact(input,fail);
    await db.transaction(async tx=>{
      await active(tx,uid,fail);
      const source=await tx.get(listPath(uid,input.listId));
      if(!source||source.deleting)fail(404,'not-found','This packing list is no longer available.');
      await countFriendLookup(tx,uid,contact,fail,actorPhone);
    });
    friend=await lookup(contact.value,env,transport,contact.field);
    if(!friend)friendNotFound(contact,fail);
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
      const member=await friendMember(tx,friend,contact,fail);
      if(members.includes(friend.uid)) {
        if(list.participants!==members.length+1)tx.set(location,{...list,participants:members.length+1,updatedAt:timestamp()});
        return {shared:true};
      }
      if(members.length>=20)fail(409,'resource-exhausted','A list can be shared with up to 20 friends.');
      if(list.planId&&!await tx.get(`users/${owner}/travel_plans/${list.planId}`))fail(409,'failed-precondition','Remove or replace the deleted linked plan before sharing.');
      const cache=await grants(tx,owner,'',list.planId,[friend.uid]);
      tx.set(location,{...list,memberUids:[...members,friend.uid],participants:members.length+2,updatedAt:timestamp()});
      tx.set(`${location}/members/${friend.uid}`,member);
      tx.set(indexPath(owner,input.listId,friend.uid),{ownerUid:owner,listId:input.listId,
        ownerName:typeof actor.displayName==='string'?actor.displayName:'',createdAt:timestamp()});
      changeGrant(tx,cache,owner,list.planId,friend.uid,input.listId,true);
      return {shared:true};
    }
    if(path.endsWith('/update')) {
      if(list.planId===input.listId)fail(409,'failed-precondition','Edit the travel plan to update this packing list.');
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
      if(list.planId===input.listId)fail(409,'failed-precondition','This packing list belongs to an active travel plan.');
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
