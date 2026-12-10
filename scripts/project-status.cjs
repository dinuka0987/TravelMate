// Read account authorization from Firebase CLI's protected local credential store.
// Tokens and OAuth provider secrets are never printed or copied into the project.
const auth = require('../.tools/firebase/node_modules/firebase-tools/lib/auth');
const project = 'travelmate-7be25';
(async () => {
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run Firebase CLI login first.');
  const token = await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform']);
  async function read(url) {
    const response = await fetch(url, {headers:{Authorization:`Bearer ${token.access_token}`}});
    const data = await response.json();
    return {ok:response.ok,status:response.status,data};
  }
  const [billing, firebase, google] = await Promise.all([
    read(`https://cloudbilling.googleapis.com/v1/projects/${project}/billingInfo`),
    read(`https://firebase.googleapis.com/v1beta1/projects/${project}`),
    read(`https://identitytoolkit.googleapis.com/admin/v2/projects/${project}/defaultSupportedIdpConfigs/google.com`),
  ]);
  const storageBucket = firebase.data.resources?.storageBucket;
  let bucketExists = false;
  if (storageBucket) {
    const result = await read(`https://storage.googleapis.com/storage/v1/b/${storageBucket}`);
    bucketExists = result.ok;
  }
  console.log(JSON.stringify({project,
    billingEnabled:billing.ok ? billing.data.billingEnabled : null, billingStatus:billing.status,
    googleSignInEnabled:google.ok ? !!google.data.enabled : false, googleProviderStatus:google.status,
    googleClientConfigured:google.ok ? !!google.data.clientId : false,
    storageBucket:storageBucket || null,bucketExists,
  },null,2));
})().catch(() => { console.error('Could not inspect Firebase project configuration. Check your login and project access.'); process.exitCode=1; });
