const {test}=require('node:test');
const assert=require('node:assert/strict');
const {credentialError,validateCredentials}=require('../cloudinary-credentials.cjs');

test('credential failures give actionable HTTP status without echoing secrets or raw bodies',()=>{
  const secret='do-not-print-this-secret';
  const result=credentialError(401,{error:{message:`Unknown API key ${secret}`}},'euivpndz');
  assert.match(result,/HTTP 401/);assert.match(result,/not recognized/);
  assert.ok(!result.includes(secret));
  assert.match(credentialError(401,{error:{message:`Invalid secret ${secret}`}},'euivpndz'),/same enabled key row/);
  assert.match(credentialError(403,null,'euivpndz'),/Admin API access/);
  assert.match(credentialError(429,null,'euivpndz'),/rate-limiting/);
  assert.match(credentialError(503,null,'euivpndz'),/temporarily unavailable/);
});

test('local prompt rejects masked secrets and credential labels without exposing input',()=>{
  assert.throws(()=>validateCredentials('Root','actual-secret'),/numeric API Key/);
  assert.throws(()=>validateCredentials('123456789','••••••••'),/still masked/);
  assert.throws(()=>validateCredentials('123456789','cloudinary://not-a-secret'),/only the API Secret/);
  assert.doesNotThrow(()=>validateCredentials('123456789','actual-secret'));
});
