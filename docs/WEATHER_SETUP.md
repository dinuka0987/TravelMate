# Weather

Current weather appears in place details and in the selected destination card on
Map. Locations without valid coordinates do not request weather.

The app uses [Open-Meteo](https://open-meteo.com/en/docs). No API key, Firebase
change, Google API activation, or new Flutter dependency is needed for this
non-commercial prototype. Run the app normally.

## How it works

- `lib/features/weather/data/weather_repository.dart` calls
  `https://api.open-meteo.com/v1/forecast` using the selected latitude/longitude.
- `lib/features/weather/domain/current_weather.dart` models the response and WMO
  condition descriptions.
- `lib/features/weather/presentation/weather_card.dart` displays temperature,
  conditions, feels like temperature, humidity and wind speed on both screens.
  A small Open-Meteo attribution link is retained as required by its licence.
- Changing the selected location requests its weather immediately. Concurrent
  requests for the same location share one call; results are cached in memory
  for 15 minutes, separately from account data.
- While the app is foregrounded and the card's route is current, a timer requests
  fresh data every 15 minutes. Returning to the foreground checks cached data.
  Scheduled refreshes bypass the cache. Failed requests show Weather unavailable
  and retry at the next scheduled refresh or when the app resumes. They do not
  block navigation or saving plans. No manual refresh button is displayed.
- Coordinates key each provider, so a late response from a previous location
  cannot replace the currently selected location's weather.

Temperature is Celsius; wind is km/h. No heading or timestamp is displayed.
This is current model-based weather, not a
forecast for a future travel-plan date. Open-Meteo current conditions use
15-minute model data; this is not a second-by-second sensor feed.

## Free use, attribution and privacy

The [free API terms](https://open-meteo.com/en/terms) permit non-commercial use
with fewer than 10,000 calls/day, 5,000/hour and 600/minute. Caching reduces calls
but does not guarantee a large app will remain within those limits. Commercial
use needs the appropriate [paid service](https://open-meteo.com/en/pricing).
If upgrading to a secret-bearing API, keep that key on a backend and add backend
usage controls rather than embedding it in Flutter.

Weather data is attributed beside each card as a link to Open-Meteo under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Displayed values are
rounded and weather codes are converted to readable descriptions.

Requests go directly to Open-Meteo with selected coordinates; the provider also
receives the device's network IP address. No Firebase token, user ID, profile,
plan name or notes are sent. Weather is not written to Firestore. Account
changes discard the in-memory repository cache. Settings includes this disclosure.

## Checks

Run `flutter test test/weather_test.dart` for request validation, caching,
location-change races, automatic retry and periodic refresh checks. Run
`node scripts/check-weather.cjs` to check the real endpoint with public Ella
coordinates without using account credentials.
