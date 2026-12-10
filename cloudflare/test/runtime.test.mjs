import {test} from 'node:test';
import assert from 'node:assert/strict';
import {fileURLToPath} from 'node:url';
import {build} from 'esbuild';
import {Miniflare,convertV4MiniflareOptions} from 'miniflare';

test('real Workers runtime supports database/media fetch receivers and location request options',async()=>{
  const built=await build({stdin:{resolveDir:fileURLToPath(new URL('.',import.meta.url)),contents:`
    import {Firestore} from '../src/firestore.mjs';
    import {Cloudinary} from '../src/cloudinary.mjs';
    import {tripRequest} from '../src/trip_services.mjs';
    export default {async fetch() {
      const database=new Firestore({FIREBASE_PROJECT_ID:'demo-travelmate'});
      database.access=Promise.resolve('test-token');
      const config=await database.get('app_config/public');
      const media=await new Cloudinary({CLOUDINARY_CLOUD_NAME:'test',CLOUDINARY_API_KEY:'key',CLOUDINARY_API_SECRET:'secret'}).resource('test-image');
      const docs=new Map([['users/alice',{}]]);
      const db={transaction:async callback=>callback({get:async path=>docs.get(path)||null,set:(path,value)=>docs.set(path,value)})};
      const locations=await tripRequest('/v1/plans/locations',{query:'Ella'},{db,uid:'alice',env:{},fail:(status,code)=>{throw Error(code);}});
      return Response.json({config,media,locations});
    }};`},bundle:true,write:false,format:'esm',platform:'browser'});
  const runtime=new Miniflare(convertV4MiniflareOptions({modules:true,script:built.outputFiles[0].text,
    compatibilityDate:'2026-11-21',outboundService:request=>{
      const url=new URL(request.url);
      if(url.hostname==='firestore.googleapis.com')return Response.json({fields:{ready:{booleanValue:true}}});
      if(url.hostname==='api.cloudinary.com')return Response.json({public_id:'test-image'});
      assert.equal(request.headers.get('Authorization'),null);
      assert.equal(url.hostname,'photon.komoot.io');
      return Response.json({features:[{properties:{name:'Ella'},geometry:{coordinates:[81.04,6.86]}}]});
    }}));
  try {
    const response=await runtime.dispatchFetch('https://worker.test/');
    assert.equal(response.status,200,await response.clone().text());
    const result=await response.json();
    assert.equal(result.config.ready,true);
    assert.equal(result.media.public_id,'test-image');
    assert.equal(result.locations.locations[0].name,'Ella');
  }finally{await runtime.dispose();}
});
