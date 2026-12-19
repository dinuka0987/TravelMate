const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const {readFileSync}=require('node:fs');
const {resolve}=require('node:path');
const {initializeTestEnvironment,assertSucceeds,assertFails}=require('@firebase/rules-unit-testing');
const {collection,doc,writeBatch,query,where,orderBy,documentId,limit,startAfter,getDocs}=require('firebase/firestore');
const enabled=!!process.env.FIRESTORE_EMULATOR_HOST;
let env;
before(async()=>{if(enabled)env=await initializeTestEnvironment({projectId:'demo-travelmate',
  firestore:{rules:readFileSync(resolve(__dirname,'../../firestore.rules'),'utf8')}});});
after(async()=>{if(env)await env.cleanup();});
test('search can page through every active place beyond 100, with no draft disclosure or duplicates',{skip:!enabled},async()=>{
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async context=>{
    const db=context.firestore(),batch=writeBatch(db);
    for(let index=0;index<205;index++)batch.set(doc(db,'places',String(index).padStart(4,'0')),
      {name:index===204?'Hidden waterfall':'Place '+index,status:'active'});
    batch.set(doc(db,'places/private-draft'),{name:'Not public',status:'pending'});
    await batch.commit();
  });
  const db=env.unauthenticatedContext().firestore();
  const base=query(collection(db,'places'),where('status','==','active'),orderBy(documentId()),limit(100));
  let cursor;const ids=[];
  for(;;){
    const page=await assertSucceeds(getDocs(cursor?query(base,startAfter(cursor)):base));
    ids.push(...page.docs.map(d=>d.id));
    if(page.size<100)break;
    cursor=page.docs.at(-1);
  }
  assert.equal(ids.length,205);assert.equal(new Set(ids).size,205);
  assert.ok(ids.includes('0204'));assert.ok(!ids.includes('private-draft'));
  await assertFails(getDocs(query(collection(db,'places'),where('status','==','active'),limit(101))));
});

test('curated guide saves and visits remain private without seeding public docs',
  {skip:!enabled}, async()=>{
    const {getDoc,setDoc,serverTimestamp}=require('firebase/firestore');
    await env.clearFirestore();
    const ids=['sri_lanka_places.dart','sample_places.dart'].flatMap(file=>
      [...readFileSync(resolve(__dirname,'../../lib/features/places/data',file),'utf8')
        .matchAll(/id: '((?:guide|sample)-[a-z-]+)'/g)].map(match=>match[1]));
    assert.equal(ids.length,9);
    assert.equal(new Set(ids).size,9);
    const alice=env.authenticatedContext('alice',{email:'alice@example.com'}).firestore();
    const bob=env.authenticatedContext('bob',{email:'bob@example.com'}).firestore();
    const guest=env.unauthenticatedContext().firestore();
    await env.withSecurityRulesDisabled(context =>
      setDoc(doc(context.firestore(),'users/alice'),{displayName:'Traveler'}));
    for(const id of ids){
      const saved='users/alice/saved_places/'+id;
      const visited='users/alice/visited_places/'+id;
      await assertSucceeds(setDoc(doc(alice,saved),{savedAt:serverTimestamp()}));
      await assertSucceeds(setDoc(doc(alice,visited),{visitedAt:serverTimestamp()}));
      await assertFails(getDoc(doc(bob,saved)));
      await assertFails(setDoc(doc(bob,visited),{visitedAt:serverTimestamp()}));
      await assertFails(setDoc(doc(guest,saved),{savedAt:serverTimestamp()}));
    }
    await assertFails(setDoc(doc(alice,'places/'+ids[0]),{name:'Fake',status:'active'}));
    await assertFails(setDoc(doc(alice,'users/alice/saved_places/guide-made-up'),
      {savedAt:serverTimestamp()}));
  });
