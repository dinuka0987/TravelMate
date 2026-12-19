# Add destinations and photos

TravelMate has two ways to provide destination photos:

- **Built-in Sri Lanka guide:** The photos ship with the Flutter app and load
  without Cloudinary or a live image request. The curated entries live in
  [sri_lanka_places.dart](../lib/features/places/data/sri_lanka_places.dart).
  Ella, Mirissa Beach and Sigiriya use their original Firestore document IDs;
  their app content is now maintained in [sample_places.dart](../lib/features/places/data/sample_places.dart).
  The app shows one guide per ID and does not modify the original cloud records.
  The guides appear with published Firestore places in Home and catalogue search,
  and work with the existing Map and trip-stop picker. Photo authors, original
  images, licences and resize notices are under **Settings → Photo credits**.
- **Cloudinary + Firestore:** Hosted photos are for additions you want to
  publish without rebuilding the app. The existing Cloudflare Worker handles
  signed uploads for approved app flows; the current app doesn't expose the
  Add Place screen. The steps below are for the project owner, not app users.

## Publish a new place with Cloudinary (project owner)

1. In [Cloudinary's Media Library](https://cloudinary.com/documentation/media_library_for_developers)
   for the app's configured environment, upload 2–5 JPEG or WebP photos that
   show the actual place. Use public delivery for these public destination
   photos only. Remove location/EXIF metadata from personal originals before
   uploading. Use photos you own or have permission to publish. If a licence
   requires attribution, include the authors, source links and licences in the
   place's text, or add the photos to the built-in credits before release.
2. Copy each public HTTPS delivery URL, in the desired display order. Use
   `https://res.cloudinary.com/<cloud-name>/image/upload/…` from your app's
   environment, not a Cloudinary dashboard link, a signed upload URL or a
   Firebase Storage URL. Open the URLs signed out to confirm they work.
3. In a test Firebase project first, open **Firestore Database → places →
   Add document**. Use an auto-generated ID (don't reuse the built-in
   `guide-…` or `sample-…` IDs). Add the fields below. Don't add ownership,
   private profile information or upload credentials to these public documents.

   | Field | Type | Example |
   | --- | --- | --- |
   | `name` | string | Exact place name |
   | `description` | string | A short visitor description |
   | `category` | string | `Beach`, `Historic`, `Park`, etc. |
   | `city` | string | Nearest town or district |
   | `country` | string | `Sri Lanka` |
   | `location` | geopoint | Verified latitude and longitude |
   | `imageUrls` | array of strings | Public Cloudinary URLs, cover photo first |
   | `status` | string | `active` when ready to make the entry public |

4. Verify the name and map pin in the test app, and open every gallery photo.
   Then create the equivalent document in production using URLs from the
   production Cloudinary environment. Uploading only to Cloudinary won't
   create a place. Do not relax Firestore rules to let app clients write
   directly to `places`.

See [Cloudinary setup](CLOUDINARY_SETUP.md) for the Worker configuration. Do
not share API secrets or add them to Dart, Firestore, or GitHub.

## Built-in guide maintenance

For built-in entries, add optimised JPEGs and matching `.credit.json` files
under `assets/images/`, then register the cover, gallery and descriptive
photo names in [bundled_photos.dart](../lib/core/constants/bundled_photos.dart).
Match landmarks to photo source pages before adding them. Preserve the source
licence and document any cropping/resizing. Do not rename IDs that travelers
might already have in plans or Saved Places.

On release, deploy the updated **Firestore rules** before distributing the
app so signed-in users can Save or Mark Visited on the new built-in IDs.
The bundled entries don't need Firestore documents or Cloudinary uploads.
No media credentials or billing changes are needed for this catalogue.

Reference locations: [Galle Fort (UNESCO)](https://whc.unesco.org/en/list/451/maps/),
[Nine Arch Bridge (Uva Provincial Council)](https://up.gov.lk/new/activity?id=64&section=excursion),
[Dambulla Cave Temple (CCF)](https://ccf.gov.lk/heritage-sites/dambulla-cave-temple/),
[Horton Plains visitor centre (OpenStreetMap)](https://www.openstreetmap.org/node/8666424739),
[Jaffna Fort (Wikimedia Commons)](https://commons.wikimedia.org/wiki/File:Jaffna_fort1.jpg),
and [Diyaluma Falls (Uva Provincial Council)](https://up.gov.lk/new/activity?id=72&section=excursion).

Original guide references: [Little Adam’s Peak (Uva Provincial Council)](https://up.gov.lk/new/activity?id=65&section=excursion),
[Mirissa (Sri Lanka Tourism)](https://www.srilanka.travel/attractions/mirissa),
and [Sigiriya Rock Fortress (Central Cultural Fund)](https://ccf.gov.lk/heritage-sites/sigiriya-rock-fortress/).
