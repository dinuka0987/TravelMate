# Cloudinary place photos

## Current status

Cloud name: `euivpndz` (public sample-image delivery verified).

The Android application supports Cloudinary image galleries and signed uploads.
The Cloudflare Worker has been deployed at:

`https://travelmate-media.travelmate-media-worker.workers.dev`

Live place-photo uploads are enabled as of November 21, 2026. Credential checks,
backend Firestore access, a real signed test upload, image delivery, and EXIF
removal passed. The test image was removed afterward. Credentials are stored as
Cloudflare Worker secrets, and the local credential JSON was deleted after setup.
No Cloudinary API secret or Google service-account private key is included in
the mobile app or checked into source control. Firebase billing remains disabled.

This integration also supports private custom profile photos through the Worker,
without enabling Firebase Storage. See [profile photos](PROFILE_PHOTOS.md).
Automatic account deletion still awaits the deferred Firebase server deployment. Google profile photos, existing bundled images, Firebase
login, profiles, saves, visits, and feedback continue to work.

## Credential setup or rotation locally

Initial setup is complete. Run these commands again only when credentials need
to be replaced; ordinary app use does not require repeating setup.

An alternative to hidden terminal input is the ignored local file
`config/cloudinary.local.json`. Enter the matching API key and API secret as JSON
text values, save, then run the helper below (or tell the assistant the file is
saved so it can run the helper without displaying its contents):

```powershell
& .\.tools\node-v22.23.5-win-x64\node.exe .\scripts\setup-cloudinary-file.cjs
```

This file is plaintext on this machine and excluded from source control. The
helper never prints its contents or passes secrets as command-line arguments. It
deletes the unchanged file after successful setup; on failure it keeps the file
so the values can be corrected. Do not share or upload this file. The same key,
secret, and cloud-name checks apply to both entry methods.

Open a VS Code PowerShell terminal at `D:\PROJECTS\travelmate` and run:

```powershell
& .\.tools\node-v22.23.5-win-x64\node.exe .\scripts\setup-cloudinary.cjs
```

Find the API key and API secret at **Cloudinary Console → Settings → API Keys**.
Type them only in this local prompt. Secret input is hidden and is not stored in
terminal history. Do not paste the API secret or a service-account key in chat.
This Node command does not change PowerShell execution policy.

The helper:

1. Checks that the credentials work with `euivpndz`.
2. Creates/updates the dedicated **signed** `travelmate_places_signed` upload
   preset: JPEG/PNG/WebP only, maximum 5 MB, no filename-based IDs or overwrites.
3. Creates the dedicated `travelmate-media` Google service account if necessary,
   grants it `roles/datastore.user` on `travelmate-7be25`, and creates a key for
   the Worker. Existing IAM bindings are preserved.
4. Verifies that this service account can access Firestore. IAM permissions may
   take a short time to propagate.
5. Uploads a generated test image with EXIF data, checks delivered image metadata
   is stripped, and deletes that test asset. Existing place images are untouched.
6. Passes the credentials to Wrangler through stdin and stores them as encrypted
   Cloudflare Worker secrets. No private-key file is created in the workspace.

The IAM API was enabled for this free backend setup. No Firebase billing account
was linked. If project policy prohibits service-account keys, stop and ask the
project administrator to approve a supported backend identity; do not put a user
refresh token or a private key in the app as a workaround.

Only non-secret success/failure status is recorded in
`build/media-setup-status.json`. On failure, the helper attempts to revoke any
new key it created. After a successful key rotation, revoke the old unused key in
Google Cloud IAM and disable any unused Cloudinary API key. Do not repeatedly run
credential setup when no rotation is needed.

After successful setup, enable the place-upload feature:

```powershell
& .\.tools\node-v22.23.5-win-x64\node.exe .\scripts\enable-cloudinary.cjs
```

This checks the local setup status and deployed health endpoint before setting
`app_config/public.cloudinaryUploadsEnabled` to true. It does **not** enable the
old `serverFeaturesEnabled` flag, Firebase billing, avatar uploads, or account
deletion. Existing apps receive the flag through their Firestore subscription.
The latest Android build must be installed to use the new upload path.

The helper PowerShell window could not be opened automatically because execution
review blocked that launch action. Use the Node command above in your terminal.

## How uploads work

1. The app sends its Firebase ID token and validated place details to the Worker.
2. The Worker verifies the RS256 signature, Firebase project, issuer/audience,
   token times, active private profile, and deletion status.
3. A Firestore transaction creates a private draft, private ownership, and a
   daily quota record. Public places remain client read-only.
4. The Worker returns signed upload parameters for exact neutral object IDs.
   Images upload directly from the device to Cloudinary; Firebase tokens are
   never sent to Cloudinary.
5. Cloudinary applies the signed incoming transformation
   `c_limit,w_1600,h_1600/f_jpg,fl_force_strip`, limiting dimensions, converting to
   JPEG, and stripping EXIF/IPTC/XMP metadata. Original filenames are not used.
6. Before publication the Worker independently fetches Cloudinary asset records
   and checks public IDs, type, format, size, dimensions, and version. Client
   upload-response URLs are never trusted as published data.
7. A Firestore transaction writes an allowlisted public destination containing
   `imageUrls` and `thumbnailUrl`, without contributor identity. App cards and
   galleries display URLs only from the configured Cloudinary environment.

The default limit is five photos per place, 5 MB each, and ten submissions per
account per UTC day. Retries use the same request ID and skip uploaded images.
Published retries do not duplicate destinations. Changing failed-submission
fields requires Start a new submission, as before.

Drafts expire after 24 hours. The daily Worker cron removes abandoned assets and
private drafts only after an additional two-hour grace period, allowing issued
one-hour upload signatures to expire before cleanup. It processes up to 50
expired drafts per run. Published photos and private ownership records remain.
Production volume may need higher cleanup capacity and further abuse controls.

Do not deploy the legacy Firebase expired-upload cleanup against Cloudinary
drafts; the Cloudflare Worker owns their cleanup. The legacy Firebase deployment
remains deferred while billing is disabled.

## Configuration and deployment

Worker source and tests are in `cloudflare/`. The only public bindings are:

```text
FIREBASE_PROJECT_ID=travelmate-7be25
CLOUDINARY_CLOUD_NAME=euivpndz
```

Private Worker secrets:

```text
CLOUDINARY_API_KEY
CLOUDINARY_API_SECRET
FIREBASE_SERVICE_ACCOUNT
```

The app reads `mediaBackendUrl`, `cloudinaryCloudName`, and
`cloudinaryUploadsEnabled` from the admin-controlled `app_config/public` document.
The cloud name defaults to `euivpndz`; no private credentials belong in Dart
defines. `MEDIA_BACKEND_URL` can override the endpoint at build time, but upload
enablement still requires the feature flag.

Cloudflare access was authenticated with Wrangler OAuth. To redeploy from a VS
Code terminal, put the local Node folder on PATH and use:

```powershell
$nodeDirectory = Get-ChildItem .tools -Directory -Filter 'node-v*-win-x64' | Select-Object -First 1
$env:PATH = "$($nodeDirectory.FullName);$env:PATH"
Push-Location cloudflare
& "$($nodeDirectory.FullName)/node.exe" node_modules/wrangler/bin/wrangler.js deploy
Pop-Location
```

For web support, configure the Worker's `ALLOWED_ORIGIN` for the actual frontend.
The default is `https://travelmate-7be25.web.app`. Native Android requests do not
need browser CORS configuration. No user identifiers, request bodies, or secret
values are written by Worker logging; observability is disabled in its config.

## Verification and limits

- `flutter analyze --no-pub`
- `flutter test --no-pub`: 19 tests, including signed multipart upload sequencing,
  failure handling, retries, token isolation, URL validation, and disabled setup.
- `flutter build apk --debug --no-pub`
- `node --test cloudflare/test/worker.test.mjs`: seven Worker tests.
- With the Firestore emulator running, set `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080`
  and run `node --test cloudflare/test/firestore.integration.test.mjs`: one test
  exercising real REST transactions and anonymous public publication.
- `node --test functions/test/validation.test.js`: three shared validation tests.

Emulator tests use `demo-travelmate`; never point them at the live project. They
mock Cloudinary assets and Firebase ID-token verification where appropriate.
The setup helper's live photo/EXIF check is separate and requires credentials.
An on-device Google sign-in and Add Place test remains necessary after setup.

Both services have free-plan quotas, not unlimited capacity. Watch Cloudinary's
combined credit usage and Cloudflare's request/CPU limits. This code does not
upgrade either account or enable paid add-ons.

References: [Cloudinary signed uploads](https://cloudinary.com/documentation/upload_images),
[metadata stripping](https://cloudinary.com/documentation/transformation_reference#fl_force_strip),
[Firebase token verification](https://firebase.google.com/docs/auth/admin/verify-id-tokens),
[Cloudflare secrets](https://developers.cloudflare.com/workers/configuration/secrets/),
[Workers limits](https://developers.cloudflare.com/workers/platform/limits/),
[Cloudinary pricing](https://cloudinary.com/pricing).
