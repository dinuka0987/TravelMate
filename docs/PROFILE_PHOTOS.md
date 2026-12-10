# Private profile photos

The camera in Edit profile uses the existing Cloudflare/Cloudinary backend.
Firebase Storage billing is not required. Select an image, preview it, and tap
Save profile. Home, Profile and Edit profile display the saved photo. Existing
Firebase avatars and Google photos remain readable.

The app reads `app_config/public.profilePhotosEnabled` alongside the existing
Cloudinary configuration, independently of `serverFeaturesEnabled` (which remains
false while Firebase Storage/Functions are disabled).

## Backend and privacy

- `POST /v1/profile/avatar` accepts a signed-in user's JPEG, PNG or WebP up to
  5 MB. The server verifies the account's private profile and deletion state,
  validates content headers and signatures, and allows ten upload attempts a day.
- A per-user lease prevents simultaneous overwrites. Cloudinary processes the
  image to a maximum 512 × 512 JPEG and strips image metadata. A deterministic,
  hashed asset ID replaces the previous photo without accumulating old assets.
- Uploads use Cloudinary's `authenticated` delivery type, through its Upload API
  with a signed `type=authenticated` parameter. Secrets stay in Worker bindings.
- The trusted backend assigns an opaque `photoPath` reference to the private
  profile. Firestore rules permit normal profile edits to retain that reference,
  but clients cannot assign arbitrary Cloudinary photo references.
- `POST /v1/profile/avatar/read` checks that the requested reference belongs to
  the authenticated account's current profile, then proxies the protected image
  with `Cache-Control: no-store`. Signed delivery URLs never reach the app.
- Uploads and reads are blocked during account deletion. The daily worker cleanup
  checks up to 50 due `avatar_limits` records, deletes private image assets for
  deleted profiles/accounts, and removes the records. Active accounts are checked
  again later. Firebase's account-deletion callable remains a separate, deferred
  deployment; do not enable it or claim store-release readiness solely from this fix.

Cloudinary's [authenticated media documentation](https://cloudinary.com/documentation/control_access_to_media)
and [delivery signature reference](https://cloudinary.com/documentation/delivery_url_signatures)
describe the access mechanism. The [official upload implementation](https://github.com/cloudinary/cloudinary_npm/blob/master/lib/uploader.js)
uses the `upload` API action with the authenticated type as a signed parameter.

## Verification and enablement

Run `scripts/check-profile-photos.cjs` with the local Node runtime to check the
deployed service. It creates temporary Firebase accounts and profiles, uploads
a non-personal test image, verifies owner access, rejects another account and
unsigned delivery, and confirms normal profile edits work afterward. It deletes
the temporary accounts/profiles and queues private test assets for scheduled
cleanup. Tokens and passwords stay in memory and are never printed.

After the Worker and rules are deployed and live checks pass, run
`scripts/enable-profile-photos.cjs`. It verifies backend health and updates only
`profilePhotosEnabled`; it does not change billing or other feature flags.

Tests cover upload/read transport, picker preview/save with Firebase Storage
disabled, private ownership, upload validation, failed uploads, leases, limits,
deletion, and Firestore reference restrictions.
