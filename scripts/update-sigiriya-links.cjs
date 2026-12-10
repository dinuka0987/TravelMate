// Update only the two verified official links on the existing bundled sample.
// Source: https://ccf.gov.lk/ticket-issuance/
const auth = require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
(async () => {
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Sign in with Firebase CLI first.');
  const token = await auth.getAccessToken(account.tokens.refresh_token,['https://www.googleapis.com/auth/cloud-platform']);
  const headers = {Authorization:`Bearer ${token.access_token}`,'Content-Type':'application/json'};
  const uri = 'https://firestore.googleapis.com/v1/projects/travelmate-7be25/databases/(default)/documents/places/sample-sigiriya';
  const existing = await fetch(uri,{headers});
  if (!existing.ok) throw new Error(`Could not read sample place (${existing.status}).`);
  const document = await existing.json();
  if (document.fields.source?.stringValue !== 'bundled-sample' || document.fields.name?.stringValue !== 'Sigiriya') {
    throw new Error('Sample no longer matches the expected destination. No change was made.');
  }
  const fields = {
    websiteUrl:{stringValue:'https://ccf.gov.lk/ticket-issuance/'},
    bookingUrl:{stringValue:'https://www.eservices.ccf.gov.lk/eticketing/landing'},
  };
  const query = new URLSearchParams([
    ['updateMask.fieldPaths','websiteUrl'],['updateMask.fieldPaths','bookingUrl'],
    ['currentDocument.updateTime',document.updateTime],
  ]);
  const response = await fetch(`${uri}?${query}`,{method:'PATCH',headers,body:JSON.stringify({fields})});
  if (!response.ok) throw new Error(`Could not update links (${response.status}).`);
  console.log('Sigiriya official website and booking links updated. Other destination fields were preserved.');
})().catch((error) => {console.error(error.message);process.exitCode=1;});
