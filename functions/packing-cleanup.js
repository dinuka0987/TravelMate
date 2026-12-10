"use strict";

// Called after the account-deletion tombstone is written. Both directions are
// removed, including private email/member records stored under another owner.
async function cleanupPackingSharing(db,uid) {
  async function remove(owner,listId,friend) {
    const list=db.doc(`users/${owner}/packing_lists/${listId}`);
    await db.runTransaction(async tx=>{
      const snapshot=await tx.get(list),data=snapshot.data();
      const grant=data?.planId?db.doc(`shared_plan_access/${owner}_${data.planId}_${friend}`):null;
      const before=grant?await tx.get(grant):null;
      if(snapshot.exists) {
        const remaining=(data.memberUids||[]).filter(id=>id!==friend);
        tx.update(list,{memberUids:remaining,participants:remaining.length+1});
      }
      tx.delete(db.doc(`users/${owner}/packing_lists/${listId}/members/${friend}`));
      tx.delete(db.doc(`users/${friend}/shared_packing_lists/${owner}_${listId}`));
      if(grant&&before.exists) {
        const ids=(before.data().listIds||[]).filter(id=>id!==listId);
        if(ids.length||before.data().direct===true)tx.update(grant,{listIds:ids});else tx.delete(grant);
      }
    });
  }
  const owned=await db.collection(`users/${uid}/packing_lists`).get();
  for(const list of owned.docs)for(const friend of list.data().memberUids||[])await remove(uid,list.id,friend);
  const joined=await db.collection(`users/${uid}/shared_packing_lists`).get();
  for(const index of joined.docs) {
    const {ownerUid,listId}=index.data();
    await remove(ownerUid,listId,uid);
  }
  async function removePlan(owner,planId,friend) {
    const plan=db.doc(`users/${owner}/travel_plans/${planId}`),grant=db.doc(`shared_plan_access/${owner}_${planId}_${friend}`);
    await db.runTransaction(async tx=>{
      const [snapshot,access]=await Promise.all([tx.get(plan),tx.get(grant)]);
      if(snapshot.exists)tx.update(plan,{friendUids:(snapshot.data().friendUids||[]).filter(id=>id!==friend)});
      tx.delete(db.doc(`users/${owner}/travel_plans/${planId}/members/${friend}`));
      tx.delete(db.doc(`users/${friend}/shared_plans/${owner}_${planId}`));
      if(access.exists&&access.data().listIds?.length)tx.update(grant,{direct:false});else tx.delete(grant);
    });
  }
  const ownedPlans=await db.collection(`users/${uid}/travel_plans`).get();
  for(const plan of ownedPlans.docs)for(const friend of plan.data().friendUids||[])await removePlan(uid,plan.id,friend);
  const joinedPlans=await db.collection(`users/${uid}/shared_plans`).get();
  for(const index of joinedPlans.docs)await removePlan(index.data().ownerUid,index.data().planId,uid);
  await db.doc(`sharing_limits/${uid}`).delete();
}
module.exports={cleanupPackingSharing};
