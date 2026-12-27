# Google Maps and complete travel-plan routes

Saved-plan routing works now with the existing OpenStreetMap/OSRM services.
Open Map → Choose travel plan, or Plans → a plan → View route map. The map
calculates a driving route through every stop in saved order, fits the full
route, and displays total driving time/distance and a numbered stop list.
There is no route optimization that silently changes the stop order. Editing
coordinates/order invalidates the old line; missing coordinates must be fixed
in Edit travel plan. Routes support the existing maximum of 20 stops.

## Enable the Google map on Android

Google Maps display is prepared using `google_maps_flutter` 2.19.0. It is disabled
by default because no Google Maps API key or billing activation was authorized.
The free renderer remains the default; this does not block viewing complete plans.

1. In Google Cloud Console, create/select a Maps project. A separate project is
   recommended if you want to retain Firebase project `travelmate-7be25` on Spark;
   linking billing to a Firebase project changes its billing plan. Enable billing
   only in the project you choose for Google Maps. Billing can incur charges.
2. Enable **Maps SDK for Android**. Create a dedicated API key from APIs &
   Services → Credentials (or Google Maps Platform → Keys & Credentials).
3. Under API restrictions, allow **Maps SDK for Android** only. Under Application
   restrictions, choose **Android apps** and add:

   - Package: `com.example.travelmate`
   - Current local debug SHA-1:
     `AC:D8:68:AE:40:E4:B4:DA:71:3F:5C:9F:84:E7:E7:80:23:72:C7:53`

   Before production use the real release/Play App Signing SHA-1, and update the
   package restriction if the application ID changes. Configure quotas and budget
   alerts in the Maps project; alerts do not impose a hard spending cap.
4. Copy `android/maps-secrets.properties.example` to
   `android/maps-secrets.properties`, then replace the placeholder locally:

   ```properties
   MAPS_API_KEY=your_actual_restricted_android_maps_key
   ```

   This file is ignored. Gradle reads it into the manifest placeholder
   `com.google.android.geo.API_KEY`. Never paste the key into chat or commit it.
   Mobile SDK keys are distributed inside the app and can be extracted; app/API
   restrictions are essential even with an ignored file.
5. From the project directory, run:

   ```powershell
   & C:\flutter\bin\flutter.bat run --dart-define=GOOGLE_MAPS_ENABLED=true
   ```

   Or build a verified universal APK for a phone or tablet:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\build-android-apk.ps1 -GoogleMaps
   ```

   Transfer `build/phone-apks/TravelMate-google-maps-universal-debug.apk`, not
   the emulator's `app-debug.apk`. The default build without `-GoogleMaps` uses
   OpenStreetMap, even if a local Maps key is present.

   A full rebuild is required for native key changes. Gradle rejects Google mode
   if the local key is missing. Without this flag the app uses OpenStreetMap.

## What the key enables

The key switches both destination discovery and saved-plan maps to Google's map
renderer, markers and polylines. It does not automatically enable Google Places,
Google Routes, traffic-aware estimates or in-app turn-by-turn navigation.

Complete driving lines/time/distance still come from the existing authenticated
Cloudflare → OSRM service, including all intermediate stops. No Google Routes key
is needed for that pipeline. Its existing provider throttling and shared 100
lookup/route requests per account per UTC day remain. Route overlays are credited
to OSRM/OpenStreetMap; Google's own basemap attribution remains visible.

If Google-computed routes/traffic are later required, enable **Routes API** and
use a separate server credential on Cloudflare, not the Android-restricted SDK
key in Dart. Implement origin, destination, ordered intermediate waypoints,
response field masks, quotas, and provider-specific billing before enabling it.
That paid backend migration has not been made here. Search remains Photon and
the TravelMate catalogue. The Firebase API key is not a Maps SDK credential.

## iOS

The iOS key hook is prepared but has not been built on this Windows machine.
Enable Maps SDK for iOS and create a separate iOS-restricted key for the actual
bundle identifier. Put `GOOGLE_MAPS_API_KEY = your_ios_key` into ignored
`ios/Flutter/Maps.xcconfig`; Debug/Release configurations include it and
AppDelegate passes it to Google Maps. Build with the same Dart flag on macOS.
The project already targets iOS 15. Google mode is restricted to Android/iOS;
web and desktop retain the OpenStreetMap renderer.

## Verification and privacy

Plan documents are still loaded only under the signed-in user's private account.
Routing sends coordinates, never plan titles, notes, visited markers or account
tokens to OSRM. Enabling Google Maps also sends the viewed map area and normal
SDK/network/device data to Google under Google's terms/privacy policy. No
background GPS tracking is added.

Tests cover ordered routes through intermediate stops, plan changes, missing
coordinates and deletion. A real Google basemap cannot be verified until a valid
restricted key, enabled SDK and billing account are supplied locally.

Official references:
- https://developers.google.com/maps/flutter-package/overview
- https://developers.google.com/maps/documentation/android-sdk/get-api-key
- https://developers.google.com/maps/documentation/routes/overview
