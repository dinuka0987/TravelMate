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
