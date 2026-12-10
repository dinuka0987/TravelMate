import {lookupPackingFriend,planGrantPath} from './packing_sharing.mjs';
import {timestamp} from './firestore.mjs';
const validUid=value=>typeof value==='string'&&/^[A-Za-z0-9:_-]{1,128}$/.test(value);
const validId=value=>typeof value==='string'&&/^[A-Za-z0-9]{20}$/.test(value);
const indexPath=(owner,plan,friend)=>`users/${friend}/shared_plans/${owner}_${plan}`;
async function active(tx,uid,fail) {
  const [profile,deleting]=await Promise.all([tx.get(`users/${uid}`),tx.get(`account_deletions/${uid}`)]);
  if(!profile||deleting)fail(403,'failed-precondition','An active TravelMate account is required.');
  return profile;
}
export async function planShareRequest(path,input,{db,uid,env,fail,lookup=lookupPackingFriend,transport}) {
  const sharing=path.endsWith('/share'),removing=path.endsWith('/remove'),deleting=path.endsWith('/delete');
  if(!input||typeof input!=='object'||Array.isArray(input)||!validId(input.planId))fail(400,'invalid-argument','Choose a valid travel plan.');
  const allowed=sharing?['planId','email']:removing?['ownerUid','planId','friendUid']:['planId'];
  if(Object.keys(input).some(key=>!allowed.includes(key)))fail(400,'invalid-argument','Invalid sharing request.');
  let friend;
  if(sharing) {
    if(typeof input.email!=='string'||input.email.length>254||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(input.email.trim()))fail(400,'invalid-argument','Enter a valid email address.');
    await db.transaction(async tx=>{
      await active(tx,uid,fail);
      const plan=await tx.get(`users/${uid}/travel_plans/${input.planId}`);
      if(!plan)fail(404,'not-found','This travel plan is no longer available.');
      const counter=await tx.get(`sharing_limits/${uid}`),day=new Date().toISOString().slice(0,10);
      const count=counter?.day===day?counter.count:0;
      if(count>=100)fail(429,'resource-exhausted','Daily friend lookup limit reached.');
      tx.set(`sharing_limits/${uid}`,{day,count:count+1});
    });
    friend=await lookup(input.email.trim().toLowerCase(),env,transport);
    if(!friend)fail(404,'not-found','No registered, verified TravelMate account matches this email.');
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
      const profile=await active(tx,friend.uid,fail);
      if(friends.includes(friend.uid))return {shared:true};
      if(friends.length>=20)fail(409,'resource-exhausted','A plan can be shared directly with up to 20 friends.');
      const grantPath=planGrantPath(owner,input.planId,friend.uid),grant=await tx.get(grantPath);
      tx.set(location,{...plan,friendUids:[...friends,friend.uid],updatedAt:timestamp()});
      tx.set(`${location}/members/${friend.uid}`,{uid:friend.uid,email:friend.email,
        displayName:typeof profile.displayName==='string'?profile.displayName:friend.email,joinedAt:timestamp()});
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
      const grants=await Promise.all(friends.map(async target=>[target,await tx.get(planGrantPath(owner,input.planId,target))]));
      for(const [target,grant] of grants) {
        tx.delete(`${location}/members/${target}`);
        tx.delete(indexPath(owner,input.planId,target));
        if(grant?.listIds?.length)tx.set(planGrantPath(owner,input.planId,target),{...grant,direct:false});
        else tx.delete(planGrantPath(owner,input.planId,target));
      }
      tx.delete(location);
      return {deleted:true};
    }
    fail(404,'not-found','Sharing operation unavailable.');
  });
}
