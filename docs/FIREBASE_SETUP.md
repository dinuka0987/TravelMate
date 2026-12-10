# TravelMate Firebase setup

Place-photo uploads now have a billing-free Firebase alternative: Cloudinary
cloud `euivpndz` with a deployed Cloudflare Worker. Live place uploads are enabled
and the signed image upload and database access checks passed. See
[Cloudinary setup](CLOUDINARY_SETUP.md) for verification and credential rotation.
The Storage/Functions deployment instructions below describe the
legacy Firebase backend; Firebase billing remains disabled. Custom avatars now
use private Cloudinary storage through the Worker; see [profile photos](PROFILE_PHOTOS.md).
Automatic account deletion remains deferred.

## Current live setup — November 21, 2026

- Project: `travelmate-7be25`.
- Android application ID: `com.example.travelmate`.
- Android app registered; local debug SHA-1 and SHA-256 certificates registered.
- Google sign-in is enabled. The downloaded Android configuration contains the
  Google web OAuth client needed by `google_sign_in`.
- Email/password sign-in is also enabled (confirmed through the project Auth
  configuration). The first-launch guide leads to login/registration; successful
  email registration or Google sign-in prepares the private profile and opens Home.
  Returning sessions skip authentication. Password-reset links use Firebase Auth.
- The existing default Firestore database is in `nam5` (United States).
- Owner-only Firestore rules are deployed. Three existing sample destinations
  were added without replacing any existing documents.
- Billing remains disabled at the user's request. No billing account was linked,
  Storage bucket created, or Cloud Functions deployed.

Available now: Google sign-in, private profile name/email/Google photo/mobile
number, profile text edits, saved places, manually marked visited places,
private travel plans, feedback, persistent system/light/dark themes, and new place
publication with Cloudinary photos through the Cloudflare backend.

Custom avatar uploads use the Cloudflare/Cloudinary service without Firebase Storage.
Server-based account deletion still awaits Firebase billing and deployment.
Do not release publicly while account deletion and the formal privacy/support
documents are incomplete. For a current deletion request, the project owner must
remove the user's Auth account, private Firestore records/subcollections,
feedback, and any private ownership records in the console.

`app_config/public.serverFeaturesEnabled` is false. Clients may read this flag
but cannot change it. Set it true only after Storage and Functions are deployed
and verified. The app uses live Firestore when connected; if Firebase
initialization fails, login explains the issue and the main tabs remain closed.

## Run the connected Android app

```powershell
flutter run --no-pub -d emulator-5554
```

Use an emulator with Google Play services and a Google account. Complete or skip
the guide, then log in/register with email and password or Continue with Google.
Sign-in creates a private `users/{uid}` document. Existing
profile edits are preserved on subsequent sign-ins. Add the final release/Play
App Signing certificate fingerprints before distributing a signed release.

The Google consent flow on a real device must be checked manually. Automated
tests use the Firebase emulators and never create live test accounts.
The final launch check could not run because no Android emulator/device was
connected. Start the emulator in Android Studio before using the run command.

Current authentication/planning validation: all 52 Flutter tests passed, including nine
authentication-flow tests, seven auth repository tests, seven profile-name
regression tests, and email/Google identity display checks; `flutter analyze --no-pub`
reported no issues, and `flutter build apk --debug --no-pub` produced the updated
APK. The 11 backend emulator/validation tests and 11 Worker/runtime tests also
pass. Travel plans passed the temporary-account live check described in
[travel planning](TRAVEL_PLANS.md). UI tests simulate Firebase sessions and
repository operations; they do not exercise the Android Google account picker
or deliver real password-reset emails.

## Tools and configuration

Local Node 22 and Firebase CLI are under `.tools/` (ignored by source control).
FlutterFire CLI is installed in the Dart global package cache. To use the local
Firebase CLI despite Windows' script policy, run it in a single process:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\firebase.ps1 projects:list
powershell -ExecutionPolicy Bypass -File .\scripts\firebase.ps1 login --interactive
```

This does not change the system execution policy. Firebase account tokens remain
in Firebase CLI's local credential store; no service-account keys are required.

To refresh Android configuration after adding certificate fingerprints:

```powershell
$nodeDirectory = Get-ChildItem .tools -Directory -Filter 'node-v*-win-x64' | Select-Object -First 1
$env:PATH = "$($nodeDirectory.FullName);$((Resolve-Path '.tools/firebase/node_modules/.bin').Path);$env:PATH"
dart pub global run flutterfire_cli:flutterfire configure --project=travelmate-7be25 --platforms=android --android-package-name=com.example.travelmate --yes
```

The real `android/app/google-services.json`, generated
`lib/firebase_options.dart`, and `.firebaserc` are ignored. Android initializes
Firebase from its native configuration. Other platforms require their own
FlutterFire configuration and Google sign-in setup. Web can alternatively use
`--dart-define-from-file=config/firebase.local.json` with the `FIREBASE_*` names
in `firebase_bootstrap.dart`; do not put local configuration in source control.

If `.tools/` is unavailable, install Node 22 LTS and Firebase CLI using the
[official instructions](https://firebase.google.com/docs/cli), then activate
FlutterFire CLI with `dart pub global activate flutterfire_cli`.

## Enable photo/server features later

1. The project owner must explicitly enable Blaze in Firebase Console and set
   billing alerts. Storage and deployed Functions require billing. Budget alerts
   do not impose a spending cap.
2. Create the default Storage bucket. Prefer a US location near the existing
   `nam5` database; the server functions use `us-central1`.
3. Refresh FlutterFire configuration to download the bucket settings.
4. Install server dependencies (`npm ci` inside `functions/`, using Node 22).
5. Run all emulator tests below.
6. Deploy only these services:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\firebase.ps1 deploy --only firestore:rules,storage,functions --project travelmate-7be25
```

Grant Firebase Storage the Firestore rules lookup permission when prompted.
Confirm that `beginPlaceUpload`, `publishPlace`, `deleteMyAccount`, and
`cleanupExpiredUploads` are deployed in `us-central1`. Then set
`app_config/public.serverFeaturesEnabled` to true using Firebase Console. Rebuild
the Android app if its bucket configuration changed.

Before a public release, register App Check providers and enable enforcement,
test release Google sign-in, add support details and a formal privacy policy,
and establish moderation/report handling. App Check enforcement is not claimed
as complete by this setup.

## Data and privacy

```text
users/{uid}                            private profile
users/{uid}/saved_places/{placeId}       savedAt
users/{uid}/visited_places/{placeId}     visitedAt
places/{placeId}                        public active destination only
place_owners/{placeId}                  private contributor ownership
place_drafts/{placeId}                  server-only upload state
feedback/{feedbackId}                   private administrative feedback
upload_limits/{uid}                     server-only daily quota
account_deletions/{uid}                 server-only deletion tombstone
app_config/public                      public capability flags
```

The mobile number is optional, private, and self-entered; it is not OTP-verified.
Saved and visited records are separate documents, not arrays on the profile.
The Search tab has been replaced by private travel plans. The latest 100 plans
are listed, with up to 20 stops per plan. Location lookup and road estimates use
the deployed Worker. See [travel planning](TRAVEL_PLANS.md) for schema, permissions,
free-provider limits, and live verification.

Uploads use callable functions, not client writes to public places. The server
validates fields and restricts submissions to 10 per account per UTC day. Up to
five JPEG/PNG/WebP photos, each at most 5 MB, are uploaded to the private
`uploads/{placeId}/{index}` area. Sharp re-encodes them as JPEG, removes EXIF/GPS
and original file metadata, and writes public `places/{placeId}/images/` objects.
Neither public destination fields nor public media paths contain contributor
UIDs. Private ownership is assigned only by the server. Photos still need human
review for identifying content visible in the image itself.

Retries reuse the same request ID. Failed submissions can be retried with the
original fields/photos, or abandoned using Start a new submission. Expired drafts
and temporary uploads are cleaned daily (up to 100 per run); production scale may
require additional cleanup capacity. No video upload or destination editing/
moderation workflow is implemented yet.

Account deletion requires recent Google reauthentication, blocks late writes,
deletes private profile/avatar/history/feedback/drafts/ownership, and deletes the
Firebase Auth account. Published community destinations remain anonymous. A
server-only tombstone is retained to block outstanding ID tokens.

## Verification

```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
powershell -ExecutionPolicy Bypass -File .\scripts\firebase.ps1 emulators:exec --project demo-travelmate --only auth,firestore,storage,functions "node --test --test-concurrency=1 functions/test/validation.test.js functions/test/rules.test.js functions/test/backend.test.js"
```

Use `demo-travelmate` for emulator tests, never the production project. Tests cover
cross-account access, unauthorized ownership/public writes, photo upload rules,
server validation, idempotent publication, EXIF removal, private account cleanup,
and public content retention. Google OAuth consent itself is a manual check.
The Flutter suite has fourteen passing tests. The backend emulator suite has eight
passing tests, including interrupted-upload and lost-publication-response retries.
The analyzer reports no issues, and the debug Android APK builds successfully.
Live unauthenticated REST checks confirmed public sample-place reads and denied
profile/ownership access (HTTP 403).

## Home, categories, and external actions

The Home header uses the current private profile's name and photo. Favorites are
the existing per-user saved places, shown in a second horizontal row below
Recommended Places. Recommended Places currently displays active destinations;
there is no personalized ranking algorithm. Both rows support category filters.
Settings and Guide icons are hidden on Home and remain available elsewhere.

Public place documents may additionally contain `websiteUrl` and `bookingUrl`.
The form and server accept optional HTTPS addresses, disallow URL credentials,
and require the booking URL to use the official website's host or a subdomain.
Only places with a valid booking URL show Book. These are supplied destination
links, not a verification badge; operators should review links during moderation.
Existing places without these fields still work normally.

Canonical categories are `Hotel`, `Mountain`, `River`, `Beach`, `Waterfall`,
`Nature`, `Historic`, `Temple`, `Park`, `Adventure`, `City`, `Food`, and `Other`.
The app displays friendly plural labels and also recognizes these plural labels
when reading existing destination categories.

Coordinates from the existing public `location` GeoPoint select the destination
inside TravelMate's Map tab when Get directions is tapped. The Map's Navigate
action opens external [Google Maps URLs](https://developers.google.com/maps/documentation/urls/get-started),
which do not require a Maps API key. External website and booking actions use
`url_launcher`; the app does not collect payments or make reservations itself.

`scripts/update-sigiriya-links.cjs` updates only the existing bundled Sigiriya
sample's official website and booking URLs, with an update-time check. Sources:
[CCF ticket issuance](https://ccf.gov.lk/ticket-issuance/) and
[CCF eTicketing](https://www.eservices.ccf.gov.lk/eticketing/landing).
This data update has been applied to the live sample. Billing remains disabled;
the expanded server validation code is tested locally and awaits the previously
deferred Functions deployment.

`scripts/project-status.cjs` prints only non-secret project capability status.
`scripts/seed-sample-places.cjs` creates the original three samples and capability
document only when absent; it never overwrites existing data.

References: [Flutter setup](https://firebase.google.com/docs/flutter/setup),
[Google authentication](https://firebase.google.com/docs/auth/flutter/federated-auth),
[Storage requirements](https://firebase.google.com/docs/storage/flutter/start),
[private document access](https://firebase.google.com/docs/firestore/security/rules-fields).
