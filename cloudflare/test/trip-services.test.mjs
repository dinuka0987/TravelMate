import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createWorker} from '../src/index.mjs';

const env={FIREBASE_PROJECT_ID:'demo-travelmate',FIREBASE_SERVICE_ACCOUNT:'test',CLOUDINARY_API_KEY:'key',CLOUDINARY_API_SECRET:'secret'};
function harness(routeData) {
  const docs=new Map([['users/alice',{displayName:'Private name'}]]);
  const db={get:async p=>docs.get(p)||null,transaction:async fn=>{
    const writes=[];const result=await fn({get:p=>db.get(p),set:(p,d)=>writes.push([p,d])});
    for(const [p,d]of writes)docs.set(p,d);return result;
  }};
  let time=100000;const requests=[];
  const worker=createWorker({db,verify:async t=>{if(t!=='alice')throw Error('invalid');return t;},now:()=>time,
    transport:async(url,options)=>{
      requests.push({url:String(url),options});
      return Response.json(String(url).includes('photon')?{features:[{properties:{name:'Ella',city:'Badulla',country:'Sri Lanka'},geometry:{coordinates:[81.0466,6.8667]}}]}:
        routeData || {code:'Ok',routes:[{legs:[{duration:3600,distance:25000}],geometry:{type:'LineString',coordinates:[[79.8,6.9],[80,6.88],[81.04,6.86]]}}]});
    }});
  const call=async(path,input,token='alice')=>{
    const response=await worker.fetch(new Request('https://worker.test'+path,{method:'POST',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify(input)}),env);
    return {status:response.status,data:await response.json()};
  };
  return {docs,requests,call,tick:()=>{time+=1200;}};
}
test('location lookup and routing strip identity and use bounded provider-specific requests',async()=>{
  const h=harness();
  const places=await h.call('/v1/plans/locations',{query:'Ella'});
  assert.equal(places.status,200);assert.equal(places.data.locations[0].latitude,6.8667);
  const route=await h.call('/v1/plans/route',{coordinates:[[79.8,6.9],[81.04,6.86]]});
  assert.equal(route.status,200);assert.deepEqual(route.data.legs,[{seconds:3600,meters:25000}]);
  for(const r of h.requests) {
    assert.equal(r.options.headers.Authorization,undefined);
    assert.ok(r.options.headers['User-Agent'].includes('TravelMate'));
    assert.ok(!r.url.includes('alice')&&!r.url.includes('Private'));
  }
  assert.ok(h.requests[1].url.includes('79.8,6.9;81.04,6.86'));
  assert.equal(new URL(h.requests[1].url).searchParams.get('geometries'),'geojson');
  assert.deepEqual(route.data.geometry,[[79.8,6.9],[80,6.88],[81.04,6.86]]);
  assert.ok(!JSON.stringify(route.data).includes('Private name'));
});

test('invalid or missing upstream geometry never becomes a misleading route line',async()=>{
  for(const geometry of [undefined,{type:'Point',coordinates:[1,2]},{type:'LineString',coordinates:[[0,0],[181,1]]},{type:'LineString',coordinates:[[0,0]]}]) {
    const h=harness({code:'Ok',routes:[{legs:[{duration:1,distance:1}],geometry}]});
    const result=await h.call('/v1/plans/route',{coordinates:[[79.8,6.9],[81.04,6.86]]});
    assert.equal(result.status,503);
    assert.equal(result.data.geometry,undefined);
  }
});
test('routing endpoints require authentication, active profiles, valid inputs and global provider rate limits',async()=>{
  const h=harness(),path='/v1/plans/locations';
  assert.equal((await h.call(path,{query:'Ella'},null)).status,401);
  assert.equal((await h.call(path,{query:'Ella'},'forged')).status,401);
  assert.equal((await h.call(path,{query:'x'})).status,400);
  assert.equal((await h.call('/v1/plans/route',{coordinates:[[0,91],[1,1]]})).status,400);
  assert.equal((await h.call(path,{query:'Ella',uid:'spoof'})).status,400);
  assert.equal((await h.call(path,{query:'Ella'})).status,200);
  assert.equal((await h.call(path,{query:'Colombo'})).status,429);
  h.tick();h.docs.set('account_deletions/alice',{});
  assert.equal((await h.call(path,{query:'Colombo'})).status,403);
});
test('daily lookup quotas block abuse before sending upstream requests',async()=>{
  const h=harness();h.docs.set('trip_service_users/alice',{day:'1970-01-01',count:100});
  assert.equal((await h.call('/v1/plans/locations',{query:'Ella'})).status,429);
  assert.equal(h.requests.length,0);
});
