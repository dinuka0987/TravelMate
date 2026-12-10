const auth = require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
const project = 'travelmate-7be25';
const samples = [
  {id:'sample-ella', name:'Ella', city:'Badulla', category:'Mountain', latitude:6.8667, longitude:81.0466,
    description:'Explore Ella’s hill country and railway scenery. Photo: Ella railway station.',
    imageAsset:'assets/images/ella.jpg', photoCredit:'Dan arndt • CC BY-SA 4.0',
    photoSource:'https://commons.wikimedia.org/wiki/File:Ella_railway_station.jpg', photoLicense:'https://creativecommons.org/licenses/by-sa/4.0'},
  {id:'sample-mirissa', name:'Mirissa Beach', city:'Southern Province', category:'Beach', latitude:5.9458, longitude:80.4597,
    description:'Discover the sandy shoreline and coastal scenery of Mirissa.',
    imageAsset:'assets/images/mirissa.jpg', photoCredit:'Ji-Elle • CC BY-SA 3.0',
    photoSource:'https://commons.wikimedia.org/wiki/File:Mirissa-Plage_(3).jpg', photoLicense:'https://creativecommons.org/licenses/by-sa/3.0'},
  {id:'sample-sigiriya', name:'Sigiriya', city:'Central Province', category:'Historic', latitude:7.957, longitude:80.7603,
    websiteUrl:'https://ccf.gov.lk/ticket-issuance/', bookingUrl:'https://www.eservices.ccf.gov.lk/eticketing/landing',
    description:'Discover Sigiriya’s striking rock and the surrounding green landscape.',
    imageAsset:'assets/images/sigiriya.jpg', photoCredit:'Wrobell • CC BY-SA 3.0',
    photoSource:'https://commons.wikimedia.org/wiki/File:Sigiriya_(141688197).jpeg', photoLicense:'https://creativecommons.org/licenses/by-sa/3.0'},
];

(async () => {
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Sign in to Firebase CLI first.');
  const token = await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform']);
  const headers = {Authorization:`Bearer ${token.access_token}`,'Content-Type':'application/json'};
  const base = `https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents/`;
  async function createOnly(path, fields) {
    const response = await fetch(`${base}${path}?currentDocument.exists=false`,{method:'PATCH',headers,body:JSON.stringify({fields})});
    if (response.status === 409 || response.status === 412) return;
    if (!response.ok) throw new Error(`Could not create ${path} (${response.status}).`);
  }
  for (const sample of samples) {
    const {id,latitude,longitude,...values} = sample;
    const fields = Object.fromEntries(Object.entries({...values,country:'Sri Lanka',address:sample.name,status:'active',source:'bundled-sample'})
      .map(([key,value]) => [key,{stringValue:value}]));
    Object.assign(fields,{imagePaths:{arrayValue:{values:[]}},location:{geoPointValue:{latitude,longitude}},
      createdAt:{timestampValue:new Date().toISOString()},updatedAt:{timestampValue:new Date().toISOString()}});
    await createOnly(`places/${id}`,fields);
  }
  await createOnly('app_config/public',{serverFeaturesEnabled:{booleanValue:false},schemaVersion:{integerValue:'1'}});
  console.log('Existing sample destinations are available in Firestore. Existing documents were preserved.');
})().catch((error) => { console.error(error.message); process.exitCode=1; });
