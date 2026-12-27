# travelmate

A Flutter travel destination discovery app.

The Sri Lanka guide includes built-in destination galleries alongside hosted
places. See [Add destinations and photos](docs/DESTINATION_PHOTOS.md).

**Packing** replaces the Saved bottom tab. Create private journey checklists with
automatic participant counts from added friends, optional travel-plan links, custom items, group/per-person/
capacity quantities and packed checkboxes. Saved places remain in Profile.
See [Packing lists](docs/PACKING.md).

Packing lists can be shared with friends who verify their mobile number and
enable discovery. Friends edit the checklist and view the linked travel plan.

Plans have an **Add Friends** button for direct view-only sharing by mobile
number. Recipients find these under **Plans → Shared with you**.

Selected destinations show current weather in place details and Map, with
automatic 15-minute refresh. The non-commercial
prototype uses Open-Meteo without an API key; see [Weather setup](docs/WEATHER_SETUP.md).

Complete saved-plan routes are available through **Map → Choose travel plan**
or **Plans → a plan → View route map**. Optional Google Maps SDK rendering and
local API key configuration are prepared; see [Google Maps setup](docs/GOOGLE_MAPS_SETUP.md).

Map search results and selected pins have **Add to plan**. Save the location,
visit time and notes to an existing plan or create a new plan directly from the
map. Saved locations retain their coordinates and appear in the plan's full route.
The map suggests locations automatically after three characters and a short
typing pause. Lookups are serialized, cached and rate-limited; outdated results
are discarded when the query changes.
Recent searches suggest the last 10 selected locations immediately, per account
on the same device. Tap a recent location to reopen it, or use Clear history.

**Map** replaces the Add tab, with interactive destination markers, address
search, current/manual starting points, driving route lines, time/distance and
Google Maps navigation. **Profile → Add a place** retains photo contributions.
No Google API key or billing activation is needed for the current implementation;
see [Map setup and limits](docs/MAP_SETUP.md).

The interface uses locally bundled **Altered Icons — Chubby line**, with matching
travel-specific additions, automatic light/dark coloring, and accessible button
labels. See [icon design and licensing](docs/ICONS.md) for sources and verification.

Place details display photos one at a time with horizontal swiping and no
visible photo counter or arrow controls. Uploaded Cloudinary or Storage image sets
take priority; Ella, Mirissa, and Sigiriya include two bundled destination photos
each. Detailed photo attribution is in **Settings → Photo credits** rather than
the place card. Source/license metadata is retained with every bundled image.
The photo fills the bottom sheet's top, left and right edges, following the
popup's rounded top corners. Text and action buttons retain their inner padding.

## Road trip plans

Home includes a search bar directly below the account email. It searches names,
areas, and categories across every active place, loading the full catalogue in
100-document cursor pages when a search begins. Matching photo cards open place
details. Clear search restores Recommended and Favorite Places. Each search
session loads the catalogue once; this approach is intended for the current
small catalogue and incurs reads for its active documents. A dedicated search
index is appropriate when the catalogue becomes large.

**Plans** replaces the Search tab. Create multiple private trips with a departure
date/time, ordered stops, notes and visit lengths; edit, reorder or remove stops,
mark them visited, and delete whole plans. Add TravelMate places or look up other
locations. Driving estimates show leg duration/distance and planned arrivals;
Navigate opens Google Maps. These estimates exclude live traffic.

Firestore rules and the existing Cloudflare backend are connected and deployed.
Location lookup and a real road route passed the live connection check. Billing
remains disabled. See [travel planning](docs/TRAVEL_PLANS.md) for usage, privacy,
free-service limits, and verification.

## First launch and accounts

First launch shows the five-page welcome guide, followed by Log in. Users can
register with a name, email, password, password confirmation, and a required
private mobile number, or continue with Google from either authentication screen.
Successful authentication creates or refreshes the private profile before opening
Home. Google and existing accounts without a mobile number get a short profile
completion screen. Password recovery sends a Firebase reset link. Passwords are handled by
Firebase Authentication and never stored in Firestore profiles. The registration
number is not used on the sign-in screen. Adding friends by number requires
SMS verification; receiving shares by number also requires opting in to mobile
discovery. See [Phone sharing setup](docs/PACKING.md#add-friends-by-mobile-number).

The registered name is shown on Home and Profile. Google accounts supply their
Google name, email, and profile photo to the private profile; both screens display
these details, with the email beneath the Home greeting. Later profile name edits
are preserved across sign-ins.
Registration saves the entered name directly to Firestore, even when Firebase's
original credential object still has no name after its account update. Older
placeholder profile names are repaired from the saved account name on sign-in.

The guide completion flag and Firebase session are independent. Returning signed-in
users open Home; signed-out users open Log in without repeating the guide. Signing
out closes access to the main tabs. Email/password and Google providers are enabled
in the existing Firebase project. Login and registration require a connection.

## Cloudinary place-photo connection

Place-photo delivery and signed uploads now support Cloudinary cloud `euivpndz`.
The Cloudflare upload/publishing backend is deployed and live place-photo uploads
are enabled. Credentials, backend database access, a signed test upload, image
delivery, and metadata removal were verified. Firebase billing remains disabled. Existing image assets and
Firebase Storage paths remain compatible.

See [Cloudinary setup](docs/CLOUDINARY_SETUP.md) for the local hidden-input command,
backend secrets, verification, and current limitations. The latest suite passes
52 Flutter tests, 11 Worker/runtime tests, and 11 backend emulator/validation
tests; analyzer and Android debug build also pass. Travel planning additionally
passed a live connection check with a temporary account that was removed afterward.

## Home discovery and place actions

- Home greets the signed-in user with their name and Google/custom profile photo.
  Guests see a welcome message and a profile shortcut.
- Recommended Places and Favorite Places use horizontal photo cards. Favorites
  come from the user's saved places. Category filters apply to both sections.
- Categories include hotels, mountains, rivers, beaches, waterfalls, nature,
  historic sites, temples, parks, adventure, cities, food, and other places.
- Every card opens place details. Get directions opens TravelMate's Map tab with
  that destination selected, or its name/area ready to search when coordinates
  are unavailable. Navigate on the map opens external Google Maps.
- Official website and Book actions use the place's HTTPS links. Book is shown
  only when an official booking link is present on the website's own domain or a
  subdomain. Reservations take place on that external website.
- Sigiriya includes the Central Cultural Fund's
  [official information](https://ccf.gov.lk/ticket-issuance/) and
  [reservation portal](https://www.eservices.ccf.gov.lk/eticketing/landing).
- Home has no Settings or Guide icons. They remain accessible from other tabs;
  the guide is also available in Settings.

The verification results above cover Home as well as the latest planning flow.
A rendered Home preview is available at `build/home-preview.png`.

## Firebase backend and account features (November 21, 2026)

The Android app is connected to Firebase project `travelmate-7be25`. Google
sign-in is configured and owner-only Firestore rules are deployed. Profile
name/email/Google photo/mobile number, profile text edits, saved/visited places,
travel plans, feedback, and persistent appearance settings are implemented.

Billing remains disabled at the user's request. Cloudinary place uploads are
enabled; custom avatar uploads and server-based account deletion still
await the deferred Firebase server setup. No Firebase Storage bucket or Cloud
Functions have been deployed. See
[Firebase setup and handoff](docs/FIREBASE_SETUP.md) for the exact live status,
data model, commands, tests, and remaining release requirements.

## Destination photos and welcome guide (November 21, 2026)

- Home has horizontally scrolling landscape photo cards for Ella, Mirissa Beach,
  and Sigiriya. Tapping a card opens a short place preview.
- Photos are bundled for offline display. Wikimedia photo credits, source URLs,
  and licenses are available in Settings → Photo credits and
  `assets/images/*.credit.json`.
- A five-page guide appears on first launch. Skip and Get Started remember
  completion on this device using `shared_preferences` (the Async API).
- The question-mark button outside Home, or App guide in Settings, reopens it.
- Clearing app data or reinstalling resets the first-launch preference. If local
  preferences fail, browsing still works; the guide may reappear next launch.
- The original sample destinations are now in Firestore and retain bundled
  photos. If Firebase initialization fails, the login screen explains that
  sign-in is unavailable and prevents entry to the main tabs.
  Embedded maps, video, moderation, and destination editing remain future work.

Feature code follows the existing folders: `features/onboarding` owns guide UI
and preferences; `features/places` contains the sample destination model/data;
`features/home` displays them. Contributor identity is not part of the place model.

Verification: `flutter analyze --no-pub` and `flutter test --no-pub` check the
guide, returning visits, storage failure, help, photo previews, horizontal
scrolling, small screens, planning, account setup messaging, and persistent themes.
`flutter build apk --debug --no-pub` also passes after the Kotlin cache workaround.
The raw debug APK is at `build/app/outputs/flutter-apk/app-debug.apk`. Do not distribute this file; use the physical-device build below.

On Windows, Flutter may report that plugin symlinks require Developer Mode when
running `flutter pub get`. Enable Developer Mode in Windows Settings if needed
for Windows desktop plugin setup. Android is the primary target.

## Run on an Android emulator

Start an Android emulator in Android Studio, then run from the project root:

```powershell
flutter pub get
flutter devices
flutter run -d emulator-5554
```

Use the Android device ID printed by `flutter devices` if it differs from
`emulator-5554`. In VS Code, select that Android emulator before pressing F5.

The Android build limits Gradle to a 2 GB heap, Kotlin to a 1 GB heap, and
Gradle to two workers to leave memory available for the emulator and IDE.
Kotlin incremental compilation is disabled in `android/gradle.properties` to
avoid cache errors caused by package sources on `C:` and this project on `D:`.
This uses full Kotlin compilation and can make native rebuilds slower; see
[Kotlin's compilation settings](https://kotlinlang.org/docs/gradle-compilation-and-caches.html).

To check the Dart source and widget tests:

```powershell
flutter analyze
flutter test
```

## Build an APK for a physical Android phone

Do not copy the APK left behind by `flutter run -d emulator-5554` to an ARM phone.
That command builds the Flutter engine for the emulator's architecture. With
native plugin libraries for other architectures in the same APK, Android may
install it on a phone but fail to load the Flutter engine on launch.

Build a universal development APK instead (keep your local Firebase
configuration from [Firebase setup](docs/FIREBASE_SETUP.md)):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build-android-apk.ps1
```

The script explicitly builds Android ARM32, ARM64, and x86-64, verifies the
Flutter engine for every architecture, and saves a separate distribution copy:
`build/phone-apks/TravelMate-universal-debug.apk`. Copy **that file** to your
phone or tablet (Android 7.0/API 24 or newer with a supported CPU). Do not copy
`app-debug.apk`: Android Studio or `flutter run` can overwrite it with an
emulator-only build. Install as an update if your existing app uses the same
signing key; do not clear data or uninstall merely to fix this issue.

For a device-specific development build, use `flutter run -d <device-id>` with
the actual connected device. The Android build now filters native libraries to
the selected Flutter target so an emulator-only APK no longer advertises ARM
support. A custom build made by the script includes its target ABI(s) in the
separate file's name. For the optional Google Maps renderer, configure your
local key as described in [Google Maps setup](docs/GOOGLE_MAPS_SETUP.md) and run
the same script with `-GoogleMaps`. Transfer the separately named
`build/phone-apks/TravelMate-google-maps-universal-debug.apk`. To check an existing ARM64-only APK without building or copying:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build-android-apk.ps1 -ApkPath .\app.apk -TargetPlatform android-arm64
```

If the correct-architecture APK still closes, capture the Android crash log
(`adb logcat -b crash -d`) for TravelMate before changing settings or deleting
app data. These development APKs are not production releases.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
