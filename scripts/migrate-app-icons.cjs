// Targeted token changes preserve screen behavior and existing user edits.
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'..'),lib=path.join(root,'lib');
const names=new Set(Object.keys(require('../config/altered-icons.json').icons));
function files(directory){return fs.readdirSync(directory,{withFileTypes:true}).flatMap(entry=>entry.isDirectory()?files(path.join(directory,entry.name)):entry.name.endsWith('.dart')?[path.join(directory,entry.name)]:[]);}
const edits=[];
for(const file of files(lib)) {
  if(['app_icon.dart','app_icons.dart'].includes(path.basename(file)))continue;
  const original=fs.readFileSync(file,'utf8');
  if(!/\bIcons\./.test(original))continue;
  for(const match of original.matchAll(/\bIcons\.([A-Za-z0-9_]+)/g))if(!names.has(match[1]))throw Error('Unmapped icon: '+match[1]);
  let updated=original.replace(/\bIcon\(/g,'AppIcon(').replace(/\bIcons\./g,'AppIcons.').replace(/\bIconData\b/g,'AppIconData');
  const dependency=path.relative(path.dirname(file),path.join(lib,'core/widgets/app_icon.dart')).replaceAll('\\','/');
  updated=updated.replace("import 'package:flutter/material.dart';",`import 'package:flutter/material.dart';\nimport '${dependency}';`);
  edits.push([file,updated]);
}
for(const [file,content]of edits)fs.writeFileSync(file,content);
console.log(`Updated icon rendering in ${edits.length} existing Dart files.`);
