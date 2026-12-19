import '../../../core/widgets/atlas_surfaces.dart';

import 'package:flutter/material.dart';

import '../../../core/widgets/app_icon.dart';

typedef _GuideTopic = ({
  String id,
  String title,
  AppIconData icon,
  List<String> steps,
});

class AppGuideScreen extends StatefulWidget {
  const AppGuideScreen({super.key});

  @override
  State<AppGuideScreen> createState() => _AppGuideScreenState();
}

class _AppGuideScreenState extends State<AppGuideScreen> {
  final _search = TextEditingController();
  final _expanded = <String, bool>{};
  String _query = '';

  static const List<_GuideTopic> _topics = [
    (
      id: 'account',
      title: 'Get started and sign in',
      icon: AppIcons.person_outline,
      steps: [
        'On your first visit, swipe through the introduction and tap Get Started, or skip the guide.',
        'Register with your name, email and password, or continue with Google. Use your existing account to log in next time.',
        'Forgot your password? Tap Forgot password? on the login screen and enter your account email to request a reset link.',
        'Your registered name appears on Home and Profile. Google sign-in uses the name, email and photo from your Google account.',
        'Use the bottom tabs to move between Home, Plans, Map, Packing and Profile.',
      ],
    ),
    (
      id: 'search',
      title: 'Search and discover places',
      icon: AppIcons.search,
      steps: [
        'Open Home and use the search bar below your account details to search places added to TravelMate.',
        'Choose a category such as hotels, mountains, beaches, rivers or waterfalls to browse that kind of destination.',
        'Swipe horizontally through the recommended and favorite place cards. Tap a place card to open its details.',
        'Clear the search text to return to browsing. To find addresses or locations beyond the TravelMate collection, use the Map tab.',
      ],
    ),
    (
      id: 'details',
      title: 'Place photos, weather and booking',
      icon: AppIcons.photo_library_outlined,
      steps: [
        'Open a place card to see its name, area, category and description. Swipe its photos left or right to see more images.',
        'Weather loads automatically for the selected location and refreshes while you use the screen. It shows temperature, conditions, feels-like temperature, humidity and wind.',
        'Tap Official website to visit the location’s website. When a booking link is available, tap Book to open the reservation website.',
        'Tap Get directions to select the place in TravelMate’s Map tab. Close the place details by swiping the sheet down or tapping outside it.',
      ],
    ),
    (
      id: 'favorites',
      title: 'Save favorites and visited places',
      icon: AppIcons.bookmark_border,
      steps: [
        'Sign in and open a place card. Tap Save place to add it to your favorites; the button changes to Saved.',
        'Tap Saved again to remove that place from your favorites.',
        'Find saved destinations in the favorite places section on Home or in Profile → Saved places.',
        'Tap Mark as visited after visiting a destination. Find that history in Profile → Visited places. Tap Visited to undo it.',
      ],
    ),
    (
      id: 'map',
      title: 'Find locations and navigate on the map',
      icon: AppIcons.map_outlined,
      steps: [
        'Open Map and type a place or address in the search bar. Suggestions appear as you type; choose a result to mark it on the map.',
        'Previously selected search results can appear as recent suggestions. The clear button removes the current search text.',
        'Tap a named map location, or tap or long-press a spot to place a pin. The selected location’s details appear below the map. A spot may show coordinates when its name is unavailable.',
        'Tap My location and allow location access when you want to use your current position. Use the zoom controls to change the map view.',
        'Use Show route when available to preview the route. Navigate opens the navigation app for directions. Displayed distance and travel time are estimates.',
      ],
    ),
    (
      id: 'plans',
      title: 'Create and manage travel plans',
      icon: AppIcons.route_outlined,
      steps: [
        'Open Plans and tap New travel plan. Enter a plan name, choose the departure date and time, then tap Save plan.',
        'Create a separate plan for each journey. Use Search travel plans to find a plan by name or location.',
        'Tap a plan card to open it. Swipe the card right to edit its name or departure, or left to delete it after confirmation.',
        'Long-press a plan card until it lifts, drag it to the position you want, then release. The new order is saved.',
      ],
    ),
    (
      id: 'stops',
      title: 'Add, edit and reorder trip stops',
      icon: AppIcons.add_location_alt_outlined,
      steps: [
        'Open a plan and tap Add stop to go to Map. Search for a location or select a pin, then tap Add to plan.',
        'Choose your plan, or create one there. Tap Add as starting point for its first location, or Add stop for a later location. A plan supports up to 20 stops.',
        'Tap a stop card to mark it visited; its color changes. Tap again to undo. Explore opens that stop in the map.',
        'Swipe a stop right to change its location on the map, then tap Save location. Swipe left to delete it after confirmation.',
        'Long-press and drag stops into journey order. The first becomes Starting point, the last becomes End point, and the stops between are numbered.',
        'Tap View route map to see the full trip route. You can also use Choose travel plan on Map to display a saved plan.',
      ],
    ),
    (
      id: 'packing',
      title: 'Create and manage packing lists',
      icon: AppIcons.check_circle_outline,
      steps: [
        'Create a travel plan and TravelMate starts a packing list with the same name. Open it from Packing or use View packing list inside the plan.',
        'Tap a list card to open it. Use Search packing lists to find a list by its name or, for a shared list, the friend’s name.',
        'Swipe right to edit a list. For an automatically linked list, this opens the plan editor. Long-press and drag to reorder your lists.',
        'Tap View travel plan inside a linked list to open its journey. Deleting the plan keeps its packing list and items. Swipe left to delete a standalone packing list after confirmation.',
      ],
    ),
    (
      id: 'items',
      title: 'Add items and mark them packed',
      icon: AppIcons.event_note_outlined,
      steps: [
        'Inside a packing list, tap Add item. Enter its name, choose a category and quantity calculation, then tap Save item.',
        'For the whole group uses the quantity once. Per person multiplies it by the number of participants. People per item calculates how many items are needed for the group, such as tents or vehicles.',
        'Tap an item card when it is packed. Its color changes and the packed count updates. Tap again to unmark it.',
        'Swipe an item right to edit, or left to delete after confirmation. Long-press and drag to reorder items. Category filters help you find a particular kind of item.',
        'Participant count is the owner plus the friends added to that list. Adding or removing friends updates quantities. Recheck per-person or capacity items when the group changes, and recheck any item after editing it.',
      ],
    ),
    (
      id: 'friends',
      title: 'Add friends and share a trip',
      icon: AppIcons.people_outline,
      steps: [
        'Open your travel plan or packing list and tap Add Friends. Verify your number before adding friends. Friends can opt in to mobile discovery from Edit profile.',
        'Tap Choose from contacts to select a saved name and phone number. Repeat to pick more contacts, or enter numbers manually. Tap Add Friends when ready. Each plan or list can have up to 20 friends.',
        'Friends on this trip shows the added friends’ TravelMate names and count. If a number cannot be added, it stays on the screen for retry.',
        'A friend added to a travel plan can view its stops and route. A friend added to a packing list can edit its items and view its linked plan. Adding a friend to a plan does not add them to a packing list.',
        'Friends find received plans or lists under Shared with you in the relevant tab. They can leave a shared plan or list.',
        'To remove a friend, use Remove friend beside their name and confirm. Access granted through another shared packing list or plan is managed separately.',
      ],
    ),
    (
      id: 'profile',
      title: 'Your profile',
      icon: AppIcons.account_circle_outlined,
      steps: [
        'Open Profile to see your photo, name, email and mobile number. Tap Edit profile to update your details or manage mobile verification and discovery.',
        'Your Google photo appears when you sign in with Google. To change it, tap the camera button beside your photo in Edit profile, choose an image, then tap Save profile.',
        'Profile also opens Saved places and Visited places.',
      ],
    ),
    (
      id: 'settings',
      title: 'Appearance, feedback and settings',
      icon: AppIcons.settings_outlined,
      steps: [
        'Open Profile → Settings → Appearance. Choose Use device theme, Light or Dark. Your choice is saved on this device.',
        'Open Send feedback to send a message about the app. Sign in first, write your feedback, then tap Send.',
        'About TravelMate explains the app. Your data and privacy explains account information and external services. Photo credits and Map credits show source information.',
        'Use Sign out when you want to leave your account on this device. App guide brings you back to these instructions whenever you need help.',
        'Delete account is in Settings. When account deletion is available, it asks you to confirm and sign in again. If unavailable, the app explains how to request help.',
      ],
    ),
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topics = _topics.where((topic) {
      final text = '${topic.title} ${topic.steps.join(' ')}'.toLowerCase();
      return _query.isEmpty ||
          _query.split(RegExp(r'\s+')).every(text.contains);
    }).toList();
    return AtlasPage(
      appBar: AtlasAppBar(
        title: const Text('App guide'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
          icon: const AppIcon(AppIcons.arrow_back),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          TextField(
            key: const Key('guide_search'),
            controller: _search,
            onChanged: (value) => setState(() {
              _query = value.trim().toLowerCase();
              _expanded.clear();
            }),
            decoration: InputDecoration(
              labelText: 'Search app guide',
              hintText: 'Search places, favorites, plans or friends',
              prefixIcon: const AppIcon(AppIcons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear guide search',
                      icon: const AppIcon(AppIcons.close),
                      onPressed: () => setState(() {
                        _search.clear();
                        _query = '';
                        _expanded.clear();
                      }),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_query.isEmpty) ...[
            AtlasPanel(
              radius: 27,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TRAVELMATE FIELD GUIDE',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: const Color(0xffe5fd62),
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Find your way',
                    style: TextStyle(
                      fontFamily: 'Instrument Serif',
                      height: 1,
                      fontSize: 39,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Short answers for every part of the journey.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: const Color(0xffe5ece8)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (topics.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No matching guide topics. Try another word.'),
            ),
          for (final topic in topics)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: ValueKey('guide_${topic.id}_$_query'),
                leading: AtlasIconTile(topic.icon),
                title: Text(topic.title),
                initiallyExpanded: _expanded[topic.id] ?? _query.isNotEmpty,
                trailing: AppIcon(
                  (_expanded[topic.id] ?? _query.isNotEmpty)
                      ? AppIcons.expand_less
                      : AppIcons.expand_more,
                ),
                onExpansionChanged: (value) =>
                    setState(() => _expanded[topic.id] = value),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  for (var i = 0; i < topic.steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i + 1}.',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(topic.steps[i])),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
