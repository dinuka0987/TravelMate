# Native POI labels

Vendored from google_maps_flutter_android 2.21.0 (Flutter packages repository).
The upstream BSD licence is preserved in LICENSE.

Only `GoogleMapController.java` is changed: `onPoiClick` additionally sends the
native PointOfInterest name and exact coordinates on the per-map method channel
`travelmate/map_poi/<mapId>`. The upstream place-ID callback is unchanged.

TravelMate subscribes for the lifetime of its map. No Places API, additional API
key, network call or contributor identity is involved. Other platforms retain
their upstream behaviour. Reapply or retire this small patch when upgrading the
Android plugin; keep the app-side receiver and platform regression tests aligned.
