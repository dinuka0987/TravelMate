// Wikimedia photographs keep their source, author, license, and changes metadata.
const {writeFileSync,existsSync}=require('node:fs');
const photos=[
  {file:'ella-bridge',title:'File:The Nine Arches Bridge.jpg'},
  {file:'mirissa-coast',title:'File:Mirissa beach, Srilanka.jpg'},
  {file:'sigiriya-view',title:'File:Sigiriya - Sri Lanka.jpg'},
];
(async()=>{
  for(const photo of photos){
    if(existsSync(`assets/images/${photo.file}.jpg`) && existsSync(`assets/images/${photo.file}.credit.json`))continue;
    const api=new URL('https://commons.wikimedia.org/w/api.php');
    api.search=new URLSearchParams({action:'query',format:'json',titles:photo.title,prop:'imageinfo',iiprop:'url|extmetadata',iiurlwidth:'1280'});
    const headers={'User-Agent':'TravelMate/1.0 (destination photo credits; Wikimedia Commons)'};
    const response=await fetch(api,{headers,signal:AbortSignal.timeout(25000)});
    if(!response.ok)throw Error(`Photo metadata unavailable (${response.status}).`);
    const page=Object.values((await response.json()).query.pages)[0];
    const info=page.imageinfo?.[0], meta=info?.extmetadata;
    if(meta?.LicenseShortName?.value!=='CC BY-SA 4.0')throw Error('Review the photo license before downloading.');
    const image=await fetch(info.thumburl||info.url,{headers,signal:AbortSignal.timeout(45000)});
    if(!image.ok||!image.headers.get('content-type')?.startsWith('image/'))throw Error(`Photo download failed (${image.status}).`);
    const bytes=Buffer.from(await image.arrayBuffer());
    if(bytes.length>3*1024*1024)throw Error('Unexpectedly large photo.');
    writeFileSync(`assets/images/${photo.file}.jpg`,bytes);
    writeFileSync(`assets/images/${photo.file}.credit.json`,JSON.stringify({
      artist:meta.Artist.value.replace(/<[^>]*>/g,'').trim(),
      source:'https://commons.wikimedia.org/wiki/'+encodeURIComponent(photo.title.replaceAll(' ','_')),
      license:meta.LicenseShortName.value,licenseUrl:meta.LicenseUrl.value,
      changes:'Resized Wikimedia thumbnail; cropped to fit in the app.',
    },null,2)+'\n');
    console.log(`Saved ${photo.file}.jpg and attribution (${Math.round(bytes.length/1024)} KB).`);
  }
})().catch(e=>{console.error(e.message);process.exitCode=1;});
