const {test}=require('node:test');
const assert=require('node:assert/strict');
const {mkdtempSync,writeFileSync,existsSync,unlinkSync,rmdirSync}=require('node:fs');
const {tmpdir}=require('node:os');
const {join}=require('node:path');
const {readCredentials,runSetup}=require('../setup-cloudinary-file.cjs');

function fixture(t) {
  const folder=mkdtempSync(join(tmpdir(),'travelmate-credential-test-'));
  const file=join(folder,'credentials.json');
  // Only this newly-created empty test directory is removed, non-recursively.
  t.after(()=>{if(existsSync(file))unlinkSync(file);rmdirSync(folder);});
  return file;
}
test('invalid JSON never echoes credential content in its error',t=>{
  const file=fixture(t);
  const secret='sensitive-test-value';
  writeFileSync(file,`{"apiKey":"12345","apiSecret":"${secret}" BROKEN}`);
  assert.throws(()=>readCredentials(file),error=>!error.message.includes(secret)&&/valid JSON/.test(error.message));
});
test('successful setup uses environment values and deletes the local credential file',t=>{
  const file=fixture(t);
  writeFileSync(file,JSON.stringify({apiKey:'12345',apiSecret:'test-secret'}));
  const code=runSetup(file,(exe,args,options)=>{
    assert.ok(!args.join(' ').includes('test-secret'));
    assert.equal(options.env.TRAVELMATE_CLOUDINARY_API_SECRET,'test-secret');
    return {status:0};
  });
  assert.equal(code,0);assert.equal(existsSync(file),false);
});
test('failed setup retains the local file for correction',t=>{
  const file=fixture(t);
  writeFileSync(file,JSON.stringify({apiKey:'12345',apiSecret:'test-secret'}));
  assert.equal(runSetup(file,()=>({status:1})),1);
  assert.equal(existsSync(file),true);
});
