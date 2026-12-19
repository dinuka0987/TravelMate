import {planGrantPath} from './packing_sharing.mjs';
import {timestamp} from './firestore.mjs';
import {countFriendLookup,friendContact,friendMember,friendNotFound,lookupFriend} from './friend_lookup.mjs';
const validUid=value=>typeof value==='string'&&/^[A-Za-z0-9:_-]{1,128}$/.test(value);
const validId=value=>typeof value==='string'&&/^[A-Za-z0-9]{20}$/.test(value);
const indexPath=(owner,plan,friend)=>`users/${friend}/shared_plans/${owner}_${plan}`;
async function active(tx,uid,fail) {
  const [profile,deleting]=await Promise.all([tx.get(`users/${uid}`),tx.get(`account_deletions/${uid}`)]);
  if(!profile||deleting)fail(403,'failed-precondition','An active TravelMate account is required.');
  return profile;
}
export async function planShareRequest(path,input,{db,uid,actorPhone,env,fail,lookup=lookupFriend,transport}) {
  const sharing=path.endsWith('/share'),removing=path.endsWith('/remove'),deleting=path.endsWith('/delete');
  if(!input||typeof input!=='object'||Array.isArray(input)||!validId(input.planId))fail(400,'invalid-argument','Choose a valid travel plan.');
  const allowed=sharing?['planId','email','phoneNumber']:removing?['ownerUid','planId','friendUid']:['planId'];
  if(Object.keys(input).some(key=>!allowed.includes(key)))fail(400,'invalid-argument','Invalid sharing request.');
  let friend,contact;
  if(sharing) {
    contact=friendContact(input,fail);
    await db.transaction(async tx=>{
      await active(tx,uid,fail);
      const plan=await tx.get(`users/${uid}/travel_plans/${input.planId}`);
      if(!plan)fail(404,'not-found','This travel plan is no longer available.');
      await countFriendLookup(tx,uid,contact,fail,actorPhone);
    });
    friend=await lookup(contact.value,env,transport,contact.field);
    if(!friend)friendNotFound(contact,fail);
    if(friend.uid===uid)fail(400,'invalid-argument','You already own this plan.');
  }
  const owner=removing?input.ownerUid:uid;
  if(!validUid(owner))fail(400,'invalid-argument','Invalid plan owner.');
  return db.transaction(async tx=>{
    const actor=await active(tx,uid,fail);
    const location=`users/${owner}/travel_plans/${input.planId}`,plan=await tx.get(location);
    if(!plan) {
      if(removing&&uid===input.friendUid)return {removed:true};
      fail(404,'not-found','This travel plan is no longer available.');
    }
    const friends=plan.friendUids||[];
    if(sharing) {
      const member=await friendMember(tx,friend,contact,fail);
      if(friends.includes(friend.uid))return {shared:true};
      if(friends.length>=20)fail(409,'resource-exhausted','A plan can be shared directly with up to 20 friends.');
      const grantPath=planGrantPath(owner,input.planId,friend.uid),grant=await tx.get(grantPath);
      tx.set(location,{...plan,friendUids:[...friends,friend.uid],updatedAt:timestamp()});
      tx.set(`${location}/members/${friend.uid}`,member);
      tx.set(indexPath(owner,input.planId,friend.uid),{ownerUid:owner,planId:input.planId,
        ownerName:typeof actor.displayName==='string'?actor.displayName:'',createdAt:timestamp()});
      tx.set(grantPath,{ownerUid:owner,friendUid:friend.uid,planId:input.planId,listIds:grant?.listIds||[],direct:true});
      return {shared:true};
    }
    if(removing) {
      const target=input.friendUid;
      if(!validUid(target)||(uid!==owner&&uid!==target))fail(403,'permission-denied','Only the owner can remove another friend.');
      if(uid!==owner&&!friends.includes(uid))return {removed:true};
      const grantPath=planGrantPath(owner,input.planId,target),grant=await tx.get(grantPath);
      tx.set(location,{...plan,friendUids:friends.filter(id=>id!==target),updatedAt:timestamp()});
      tx.delete(`${location}/members/${target}`);
      tx.delete(indexPath(owner,input.planId,target));
      if(grant?.listIds?.length)tx.set(grantPath,{...grant,direct:false});else tx.delete(grantPath);
      return {removed:true};
    }
    if(deleting) {
      const listPath=`users/${owner}/packing_lists/${input.planId}`;
      const list=await tx.get(listPath),linked=list?.planId===input.planId;
      const listMembers=linked?list.memberUids||[]:[];
      const affected=[...new Set([...friends,...listMembers])];
      const grants=await Promise.all(affected.map(async target=>[target,await tx.get(planGrantPath(owner,input.planId,target))]));
      for(const [target,grant] of grants) {
        if(friends.includes(target)) {
          tx.delete(`${location}/members/${target}`);
          tx.delete(indexPath(owner,input.planId,target));
        }
        const listIds=(grant?.listIds||[]).filter(id=>!linked||id!==input.planId);
        if(listIds.length)tx.set(planGrantPath(owner,input.planId,target),{...grant,listIds,direct:false});
        else tx.delete(planGrantPath(owner,input.planId,target));
      }
      if(linked)tx.set(listPath,{...list,planId:'',updatedAt:timestamp()});
      tx.delete(location);
      return {deleted:true};
    }
    fail(404,'not-found','Sharing operation unavailable.');
  });
}
