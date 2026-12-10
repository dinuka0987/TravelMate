# Travel planning

## Friends

Open a plan and select Add Friends to add a registered, verified TravelMate email.
One submission can contain multiple emails separated by commas or new lines.
The screen lists this plan's current friends by name and email, with a count.
Partial failures keep successful additions and retain only failed emails for retry.
The trusted backend resolves the real Firebase account and grants view-only
access to that plan. The friend sees it under Plans → Shared with you, including
stops, notes and the route map. Owners manage direct shares; friends can leave.
Up to 20 friends can be added directly. Email lookup uses the existing combined
sharing quota of 100 attempts per owner per day; no invitation emails are sent.

Direct plan grants and grants from shared packing lists are independent. Removing
one source does not revoke another active source. Members cannot edit plans,
change membership or access unrelated plans/account profiles. Member names and
emails are readable only by the owner. Shared snapshots require server
confirmation before display to protect account changes on a shared device.

The server manages `friendUids` and private `members/{uid}` records under the
plan, a `shared_plans` index under each recipient, and the existing server-only
`shared_plan_access` grants. Firestore rules prevent client-forged memberships.
Shared plan deletion goes through the backend to remove member records/indexes.
The account-deletion hook in `functions/packing-cleanup.js` handles both kinds
of sharing and must accompany the existing callable deployment before enabling
account deletion for release. Plan sharing itself runs on the live Cloudflare
backend and requires no additional paid service.

Backend: `cloudflare/src/plan_sharing.mjs`. UI reuses the verified-email Friends
screen and view-only route screen. Tests include `cloudflare/test/plan-sharing.test.mjs`,
Auth/Firestore emulator integration, sharing rules and `test/plans_ui_test.dart`.

## Planning

The **Plans** tab replaces Search. Legacy `/search` links redirect to `/plans`.
Plans and plan details have no shared top bar, TravelMate title, Settings button,
or Guide icon. Content respects the device's top safe area.
Map attribution and the map-issue reporting link are available under
Settings → Map credits rather than at the bottom of each travel plan.
The Plans search bar filters the listed plans by plan name, trip notes, stop name,
stop address, or stop notes. Matching ignores case and supports multiple words;
Clear restores the full list without changing saved plans.
The feature uses the existing Firebase session, private Firestore data, and
Cloudflare Worker; no new packages, API credentials, or billing upgrade are needed.

## Using a plan

1. Open **Plans → New travel plan**. Enter a name, departure date/time, and optional
   trip notes. Save the plan. Multiple plans are stored separately.
2. Select **Add stop** to open Map, then search for a destination or tap a location.
   Choose **Add to plan**; the originating travel plan is preselected. Add the
   starting point first, followed by destinations.
   The starting point defaults to zero visit minutes; later stops default to 60.
3. Set visit lengths and optional stop notes. Move stops up/down to change their
   order; edit or delete a stop through its card. Changing a typed address clears
   the old coordinates so estimates cannot silently route to the previous address.
4. Select **View route map** to see the route and driving duration/distance.
   All stops need coordinates. The plan details page shows the stops directly,
   without the driving calculation panel or planned-finish card.
5. Use a stop's navigation icon to open TravelMate Map with that stop selected.
   The edit icon opens Map in edit mode: choose a replacement location and select
   **Save location**. This updates the same stop while preserving its order, notes,
   visited state and visit length. Navigation can be started from the Map screen.
   Mark each stop visited when you arrive. You can undo a marker or add more stops
   during the journey. Progress updates across signed-in devices.
6. Edit a plan's title, date/time, and notes, or confirm deletion of the whole plan.

Visited markers are manual trip progress, with no background GPS tracking. They
are separate from the profile's general visited-place list. Driving estimates
exclude live traffic and closures; use Maps for current navigation. Date/time
display follows the device's local timezone. Trip plans allow 20 stops, including
the starting point. The list shows the latest 100 plans; it does not delete older
documents. Estimates are calculated on demand and cached in memory for that session.

## Data and privacy

`users/{uid}/travel_plans/{planId}` stores `title`, `notes`, `departure` (timestamp),
ordered `stops`, `createdAt`, and `updatedAt`. Each stop contains a neutral `id`,
`name`, `address`, optional coordinate pair, `stayMinutes`, `visited`, `notes`, and
optional catalogue `placeId`. Plans contain no publicly readable documents.

Firestore rules allow only the account owner to read/delete a plan, and require
an active private profile for creation/updates. New plans start empty. Updates
validate new/changed stops while allowing already validated stops to be retained
or reordered, keeping 20-stop edits inside Firestore's rules expression budget.
Timestamps, text limits, field allowlists, coordinate bounds, and visit lengths
are enforced. Stop edits use transactions to retain concurrent changes and
visited markers. The deferred account-deletion function recursively removes
plans with the user profile and also deletes the private lookup quota record.

The Worker exposes authenticated POST endpoints:

- `/v1/plans/locations`: explicit location lookup, with query text only sent to
  Photon; returns at most five labelled coordinates. No network autocomplete.
- `/v1/plans/route`: ordered longitude/latitude pairs sent to OSRM/FOSSGIS;
  returns sanitized driving duration and distance for each adjacent pair.

Firebase ID tokens are sent only to our Worker. Third-party services receive no
account identity, plan name, trip notes, or visited history. External providers
can log queries, coordinates, and the backend's IP under their own policies;
avoid putting confidential information in location search queries. Navigation
passes the chosen destination to Google Maps. The Settings privacy summary
describes these disclosures.

## Free service limits and deployment

Photon's public instance is for moderate usage, without availability guarantees.
The FOSSGIS routing service requires attribution, an identifying User-Agent, a
link to fix map data, and at most one request per second. The backend enforces
one in-flight request per provider across all users and a 1.1-second cooldown
after completion using private Firestore transaction leases. A failed release
expires after 90 seconds. A user may make 100 lookup/route requests per UTC day.
Queries and routes are cached on-device in memory, cleared on sign-out/account
change; upstream requests have timeouts and no automatic provider redirects.

Defaults are Photon `https://photon.komoot.io/api/` and OSRM
`https://routing.openstreetmap.de/routed-car/route/v1/driving/`. An operator can
replace them with compatible HTTPS services using Worker `GEOCODING_URL` and
`ROUTING_URL` variables without changing the mobile app. These donated public
services are suitable for the current small app; arrange dedicated capacity
before substantial usage. Firebase and Cloudflare free-plan quotas still apply.

Firestore rules and the Worker were deployed to the existing project. Firebase
billing remains disabled. Worker observability remains disabled; queries and
coordinates are not written to application logs.

## Verification

Current results: 52 Flutter tests, 11 backend emulator/validation tests, and 11
Worker/runtime tests passed. Analysis and the Android debug APK build passed.

- Flutter: plan navigation, multiple plans, adding/editing/reordering/deleting
  stops, visited markers, confirmation dialogs, lookup selection, route cache,
  arrival calculations across midnight, navigation links, and small screens.
- Firestore emulator: owner-only reads/writes, 20-stop append/reorder/update,
  invalid final-stop rejection, field limits, tombstones, immutable timestamps,
  and existing profile/place/storage security regressions.
- Worker: auth, active accounts, payload validation, privacy of upstream requests,
  daily quotas, global cooldown, and the existing photo workflow. A workerd
  runtime regression verifies native fetch binding and supported redirect options.
- Live check: `node scripts/check-trip-services.cjs` creates a temporary account,
  profile, two plans, stop edits and a visited marker; runs location lookup and
  road routing; verifies owner deletion; and removes the account and private test
  data in `finally`. No passwords or tokens are printed. Use only for intentional
  connection checks; the test uses real free-service quotas.

The live Colombo–Mirissa test returned 129 driving minutes over 147.4 km; this is
an example estimate, not a promised journey time. On-device Google account picker
and external Maps handoff still need a manual device check.

References: [Photon](https://github.com/komoot/photon#demo-server),
[FOSSGIS usage/privacy](https://routing.openstreetmap.de/about.html),
[OSRM API](https://project-osrm.org/docs/v5.24.0/api/),
[OpenStreetMap attribution](https://www.openstreetmap.org/copyright),
[Workers request options](https://developers.cloudflare.com/workers/runtime-apis/request/).
## Main plan cards

Tap an owned plan card to open its stops. There is no separate Explore button
or tap-to-select state on the main list. Cards support right-swipe editing,
left-swipe deletion with confirmation, and long-press drag reordering.
The rounded swipe surface is shared with packing items and stop cards.

The optional `listOrder` field persists order in private plan documents.
Existing plans use creation order (newest first) until reordered. Previously
saved `selected` values remain stored but are not used by the main list.
The current list loads up to 100 plans; drag order is saved atomically for those
plans, preserving other fields. Searching preserves the positions of hidden
plans when reordering matches. Shared plans retain view-only access for friends.

