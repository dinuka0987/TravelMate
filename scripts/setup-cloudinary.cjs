// Interactive local credential input. Never use chat or command-line arguments
// for secrets. Input is hidden while the API secret is being entered.
const readline=require('node:readline');
const {Writable}=require('node:stream');
const {spawn}=require('node:child_process');
const {resolve}=require('node:path');
if (!process.stdin.isTTY) {console.error('Run this command in your own interactive terminal.');process.exit(1);}
process.chdir(resolve(__dirname,'..'));
let muted=false;
const output=new Writable({write(chunk,encoding,callback){if(!muted)process.stdout.write(chunk,encoding);callback();}});
output.isTTY=true;
const input=readline.createInterface({input:process.stdin,output,terminal:true});
const question=(text)=>new Promise((resolve)=>input.question(text,resolve));
(async()=>{
  console.log('TravelMate Cloudinary setup — cloud name: euivpndz');
  console.log('Find the credentials in Cloudinary Console Settings > API Keys.');
  const key=(await question('API key: ')).trim();
  process.stdout.write('API secret (hidden): ');muted=true;
  const secret=(await question('')).trim();
  muted=false;process.stdout.write('\n');input.close();
  if (!key || !secret) throw new Error('Both credentials are required.');
  const child=spawn(process.execPath,[resolve('scripts/configure-media-secrets.cjs')],{
    cwd:process.cwd(),stdio:'inherit',env:{...process.env,
      TRAVELMATE_CLOUDINARY_API_KEY:key,TRAVELMATE_CLOUDINARY_API_SECRET:secret},
  });
  child.on('error',()=>{console.error('Could not run the local setup helper.');process.exitCode=1;});
  child.on('exit',(code)=>{process.exitCode=code??1;});
})().catch((error)=>{muted=false;input.close();console.error(error.message);process.exitCode=1;});
