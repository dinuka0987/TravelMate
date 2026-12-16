# TravelMate: Lagoon visual system

The visual direction is a coastal field guide: deep lagoon and ink, off-white
surfaces, citron for selected navigation and high-priority actions, and warm
coral as a secondary accent. Bundled Trip photography provides context, while
Instrument Serif is reserved for editorial headlines and DM Sans for controls,
forms, metadata and text. The same locally bundled Altered outline icon family
is reused throughout.

- **Discover:** photo cover with live search, browsing categories and photo cards.
- **Trips and packing:** itinerary-first layouts, clearly separated progress and
  sharing controls, and practical forms.
- **Map and routes:** floating map controls, search, route summaries and
  numbered stops. Map controls stay clear of the dock.
- **Account and settings:** focused forms and grouped actions; the first-launch
  guide uses full-bleed, locally bundled photos.
- The floating dock uses five labeled destinations, OS safe-area padding,
  a single clipped blur and an opaque high-contrast fallback. Reduced-motion
  preferences disable the dock's selection animation.

Presentation changes keep the existing Riverpod providers, GoRouter routes,
Firebase configuration, repositories and integration endpoints intact. The app
does not require a new dependency for the visual system.

## Research references

- [Apple materials](https://developer.apple.com/design/human-interface-guidelines/materials)
  for separating floating controls from content.
- [Material 3 type](https://m3.material.io/styles/typography/applying-type)
  and [color roles](https://m3.material.io/styles/color/the-color-system/)
  for readable hierarchy and semantic contrast.
- [Mobbin: Airbnb Explore](https://mobbin.com/explore/screens/74bd15ab-2ebd-447b-aea4-68ce596c2140)
  and [map](https://mobbin.com/explore/screens/ff9ec8e7-5b5f-49b9-8053-30757e0d321c)
  for search and contextual map controls.
- [Travel concept on Dribbble](https://dribbble.com/shots/27469715-Travel-Booking-Mobile-App-UI-UX)
  and [travel case study on Behance](https://www.behance.net/gallery/247334571/-App-Redesign-UXUI-Case-Study)
  for the relationship between photography, discovery and itineraries.
- [Untitled UI inputs](https://www.untitledui.com/components/inputs) for
  field anatomy and state consistency.
