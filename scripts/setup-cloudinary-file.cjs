// Local-file alternative to the hidden terminal prompt. Secrets are passed only
// in the child process environment, never as arguments or console output.
const {readFileSync,unlinkSync,existsSync}=require('node:fs');
const {resolve}=require('node:path');
const {spawnSync}=require('node:child_process');
const {validateCredentials}=require('./cloudinary-credentials.cjs');
const projectDirectory=resolve(__dirname,'..');
const defaultFile=resolve(projectDirectory,'config/cloudinary.local.json');

function readCredentials(file) {
  let original;
  try {original=readFileSync(file,'utf8');}
  catch {throw new Error('Open config/cloudinary.local.json and enter your credentials first.');}
  let data;
  try {data=JSON.parse(original.replace(/^\uFEFF/,''));}
  catch {throw new Error('The local credential file is not valid JSON. Keep quotes around each value and a comma between the two fields.');}
  if(!data || Array.isArray(data) || typeof data.apiKey!=='string' || typeof data.apiSecret!=='string') {
    throw new Error('The local credential file must contain apiKey and apiSecret as text values.');
  }
  const key=data.apiKey.trim(),secret=data.apiSecret.trim();
  if(!secret)throw new Error('Paste your actual API secret between the empty quotes in config/cloudinary.local.json, then save the file.');
  validateCredentials(key,secret);
  return {key,secret,original};
}

function runSetup(file=defaultFile,runner=spawnSync) {
  const {key,secret,original}=readCredentials(file);
  const result=runner(process.execPath,[resolve(__dirname,'configure-media-secrets.cjs')],{
    cwd:projectDirectory,stdio:'inherit',env:{...process.env,
      TRAVELMATE_CLOUDINARY_API_KEY:key,TRAVELMATE_CLOUDINARY_API_SECRET:secret},
  });
  if(result.error)throw new Error('Could not start credential setup. No credentials were printed.');
  const status=result.status??1;
  if(status===0) {
    // Preserve any new edits made while the setup process was running.
    if(existsSync(file) && readFileSync(file,'utf8')===original)unlinkSync(file);
  }
  return status;
}

if(require.main===module) {
  try {
    const code=runSetup();
    if(code===0)console.log('Setup succeeded. The unchanged local credential file was removed.');
    else console.error('Setup did not finish. The local file was kept so you can correct the credentials.');
    process.exitCode=code;
  } catch(error) {console.error(error.message);process.exitCode=1;}
}
module.exports={readCredentials,runSetup};
