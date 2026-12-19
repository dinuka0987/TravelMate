# Map tab

**Get directions** in a destination's details closes the sheet and opens that
destination inside TravelMate's Map tab. Its saved coordinates select the pin;
choose My location or a manual starting point and Show route. If coordinates are
missing, the Map search is prefilled with its name/area for location selection.
Map links can restore the public catalogue destination by `?place=<placeId>`.
The separate **Navigate** action continues to open external Google Maps.

**Recent searches** remembers the last 10 selected map locations on this device,
separately for each signed-in account. Tap the Map search bar to see them, or type
to filter their names/addresses immediately. Choosing one restores its pin and
Add to plan without another geocoding request. Selecting a location again moves
it to the top. Clear history removes the entire account's device history; clearing
the search text only resets the current selection. History survives app restarts
on the same device, is not synced to Firestore, and stores only the selected
location's name/address/coordinates and optional public catalogue place ID.
An empty search field shows only genuine recent searches; the catalogue places
are not listed by default. With no history, the map stays unobstructed until typing.
Invalid local entries are ignored. The confirmed account-deletion flow also clears
this history. History recording failures do not prevent map selection.

Saved plans now open their complete ordered route through **Map → Choose travel
plan** or **Plans → a plan → View route map**. Optional Google Maps SDK rendering
is prepared; follow [Google Maps setup](GOOGLE_MAPS_SETUP.md) to add a restricted
key locally. OpenStreetMap remains the default while Google billing is disabled.

Navigation is Home, Plans, Map, Packing, Profile. Saved places are in Profile. The former Add tab is now Map;
place contribution remains available from Profile → Add a place.

## Using the map

- The initial map has no destination pins. Search for a destination or tap
  the map to select a location. Pins appear only for the selected destination,
  chosen starting point, or the stops of an opened travel plan. Search finds all
  active TravelMate places with valid coordinates immediately. Other addresses
  and landmarks are suggested automatically after at least three characters and
  a 650 ms typing pause, through the existing authenticated backend. Search can
  also be submitted manually.
  Destination search is an editable bar directly on the Map page. Matching places
  and submitted address results appear in a scrollable panel over the map;
  selecting one closes the panel and focuses its pin. Clear resets the selection,
  and tapping the map selects that point and dismisses the results. No destination-search popup opens.
  Only one lookup runs at a time. Newer text replaces any pending lookup; old
  responses never overwrite it. A 1.2-second gap after a completed request respects
  the backend's provider cooldown. Repeated queries are cached without regard to
  capitalization. Automatic lookups use the same daily quota as manual search and
  routing. Suggestions depend on the free provider's availability and response
  speed; no additional Google Places API or paid service is enabled.
- Tap or long-press anywhere on the map to select a dropped pin. Nearby catalogue places show their saved details; other points show coordinates and current weather. On Android, Google named POI taps show the native place name and exact marker coordinates, including in Add to plan. This uses the local Android plugin patch documented in third_party/google_maps_flutter_android/TRAVELMATE_PATCH.md and needs no Places API request. Other platforms retain the coordinate fallback. Business reviews and opening hours would require a separate Places integration. Empty map points still show Dropped pin because no named feature was selected. Add to plan passes the selected coordinates to an existing or new private travel plan.
- Select a search result or map marker, open **Destination actions** using
  the destination name below the map, then tap **Add to plan**. Choose an existing
  private plan or create a new one, set visit minutes and optional stop notes,
  and save. The first location in an empty plan becomes its starting point;
  subsequent locations append in order. Continue searching to add more locations,
  or use the confirmation's **View plan** action. Plans with 20 stops are disabled.
  The saved stop retains its map coordinates and optional TravelMate place ID;
  no public destination is created. Save retries retain the same stop ID.
- Tap My location to use the device's current position as the starting point,
  or open **Destination actions → Choose starting point** and search manually. Location is requested
  only when tapped; denial does not prevent manual route selection.
- **Destination actions → Show route** draws the driving route and displays its distance and estimated
  duration. Changing the start/destination clears the old route. Estimates
  exclude live traffic; there is no background tracking.
- **Destination actions → Navigate** opens Google Maps (or its website) with origin/destination coordinates.
  TravelMate destinations have Place details with their existing photos,
  description, save/visited actions and official website/booking where provided.
  Other search results have View in Google Maps.

## Keeping the map visible

The search field, **My location**, and **Choose travel plan** share a single
toolbar. Selecting a place or dropping a pin adds just a compact destination
strip below the map. Tap its name or chevron to open the scrollable
**Destination actions** sheet for route setup, navigation, saving a stop,
place details, and weather. Close the sheet to return to the same pin or
route; opening it doesn't resize or reset the map. The route estimate remains
visible on the destination strip after a route is calculated.

If the map has labels and tiles but becomes short only after picking a location,
that is a layout issue, not a Google Maps key issue. If tiles themselves are
blank, check the network and the chosen renderer separately. For a Google Maps
build, verify the local restricted key and SDK settings in
[Google Maps setup](GOOGLE_MAPS_SETUP.md). Search, routes, GPS and navigation
continue to use their existing providers.

## Current services and limits

This implementation needs no new API key or billing activation. It uses:

1. `flutter_map` 8.3.2 with OpenStreetMap Standard HTTPS tiles, identifying the app
   using `com.example.travelmate`, and the package's default HTTP-aware disk
   cache on native platforms. Required attribution stays visible and clickable
   on the map. Full credits/report link remain under Settings → Map credits.
   There is no bulk tile download or offline download feature.
2. The existing Cloudflare Worker for Photon search and OSRM/FOSSGIS driving
   routes. Firebase authentication, private-profile checks, global provider
   throttling, and the shared 100-request/user/day quota remain enforced.
3. `geolocator` 14.1.2 for a single foreground position on request. Android coarse
   and fine location permissions and iOS When In Use purpose text are configured.
   No background permission is requested.
4. Google Maps URLs for external navigation, which do not require a Google key.

Free public services offer best-effort availability and are suitable for current
light usage. Provider availability/rate limits can interrupt lookup or routing;
errors remain visible without inventing ETAs. This is a driving map, not a full
Google Maps replacement: no embedded live traffic, satellite imagery, Street View,
transit routing, Google reviews or in-app turn-by-turn guidance is implemented.

The map loads the active catalogue once while open, in Firestore pages of 100.
For a large catalogue, replace this with bounded geographic queries/clustering.
Markers exclude destinations lacking valid coordinates; Home still lists them.
OSM receives visible map tile requests (including network IP and viewed area).
Photon receives query text; OSRM receives coordinates, including a chosen device
position when calculating from My location. Account tokens/identity and private
plan names/notes are never forwarded to these providers. Position/route previews
are not saved to Firestore. External navigation shares the selected coordinates
with Google Maps. Existing private quota records contain only day/count.

## Backend route contract

`POST /v1/plans/route` still accepts only `coordinates: [[longitude, latitude], …]`.
It now requests a simplified GeoJSON overview and returns `legs` plus
`geometry: [[longitude, latitude], …]`. The backend rejects missing/malformed
geometry, invalid coordinates, and lines above 10,000 points. The mobile service
converts coordinates to latitude/longitude domain values and caches them with the
ordered route key. Existing Plans estimates use the same endpoint and cache.

## Optional Google Maps upgrade

Embedding Google's map requires enabling Maps SDK for Android/iOS, a billing
account and API keys restricted to the app's package/SHA or bundle identifier.
Google Places and Routes are separate services and need their own enabled APIs,
quotas and billing configuration. Do not put server routing/Places credentials
in the mobile client. Google-specific map data must be used according to its
display and attribution terms. Billing remains disabled in this project.

References:
- https://developers.google.com/maps/faq
- https://developers.google.com/maps/documentation/urls/get-started
- https://operations.osmfoundation.org/policies/tiles/
- https://docs.fleaflet.dev/
- https://pub.dev/packages/geolocator

## Verification

`test/map_screen_test.dart` exercises real map controls without external tile
downloads: route/estimate display, external navigation coordinates, permission
denial/manual search and stale route responses. `test/trip_services_test.dart`
checks coordinate ordering, privacy and route caching. Worker tests verify
geometry validation alongside authentication, quotas and privacy.

`scripts/check-trip-services.cjs` checks live location search and route geometry
using a temporary Firebase account and removes its private data afterward.
Android emulator checks passed for actual OSM tiles, destination selection,
manual origin selection, a live Ella–Mirissa route (176.1 km / 2 hr 53 min), and
Google Maps app handoff with matching coordinates. The live connection script
also passed geometry validation and removed its temporary account/private data.
iOS permissions are configured but require building/testing on macOS.
Physical-device GPS permission prompts and navigation should also be exercised
on the target phone.
