import 'package:go_router/go_router.dart';
import 'package:flutter/widgets.dart';

import 'main_shell.dart';
import '../../features/map_routes/presentation/map_screen.dart';
import '../../features/map_routes/presentation/plan_route_screen.dart';

import '../../features/home/presentation/home_screen.dart';
import '../../features/plans/presentation/plans_screen.dart';
import '../../features/plans/presentation/plan_details_screen.dart';
import '../../features/places/domain/place.dart';
import '../../features/saved/presentation/saved_screen.dart';
import '../../features/packing/presentation/packing_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    ShellRoute(
      builder: (context, state, child) {
        return MainShell(child: child);
      },
      routes: [
        GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
        GoRoute(
          path: '/map',
          builder: (context, state) {
            final id = state.uri.queryParameters['plan'];
            final place = state.extra is Place ? state.extra as Place : null;
            final placeId = state.uri.queryParameters['place'];
            final targetPlan = state.uri.queryParameters['addTo'];
            final stopPlan = state.uri.queryParameters['stopPlan'];
            final stopId = state.uri.queryParameters['stop'];
            final editStop =
                stopPlan != null &&
                stopPlan.isNotEmpty &&
                stopId != null &&
                stopId.isNotEmpty &&
                state.uri.queryParameters['editStop'] == 'true';
            return id == null || id.isEmpty
                ? MapScreen(
                    key: ValueKey(
                      stopPlan != null && stopId != null
                          ? 'stop:$stopPlan:$stopId:$editStop'
                          : targetPlan == null
                          ? placeId ?? place?.name ?? 'map'
                          : 'add:$targetPlan',
                    ),
                    initialPlace: place,
                    placeId: placeId,
                    targetPlanId: targetPlan,
                    stopPlanId: stopPlan,
                    stopId: stopId,
                    editStop: editStop,
                  )
                : PlanRouteScreen(key: ValueKey(id), id: id);
          },
        ),
        GoRoute(
          path: '/plans',
          builder: (context, state) => const PlansScreen(),
        ),
        GoRoute(
          path: '/plans/:id',
          builder: (context, state) =>
              PlanDetailsScreen(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/shared-travel-plan/:owner/:plan',
          builder: (context, state) => PlanRouteScreen(
            id: state.pathParameters['plan']!,
            ownerUid: state.pathParameters['owner']!,
            backPath: '/plans',
          ),
        ),
        GoRoute(path: '/search', redirect: (context, state) => '/plans'),
        GoRoute(path: '/add-place', redirect: (context, state) => '/profile'),
        GoRoute(
          path: '/saved',
          builder: (context, state) => const SavedScreen(),
        ),
        GoRoute(
          path: '/packing',
          builder: (context, state) => const PackingScreen(),
        ),
        GoRoute(
          path: '/packing/:id',
          builder: (context, state) =>
              PackingDetailsScreen(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/shared-packing/:owner/:id',
          builder: (context, state) => PackingDetailsScreen(
            id: state.pathParameters['id']!,
            ownerUid: state.pathParameters['owner']!,
          ),
        ),
        GoRoute(
          path: '/shared-plan/:owner/:list/:plan',
          builder: (context, state) => PlanRouteScreen(
            id: state.pathParameters['plan']!,
            ownerUid: state.pathParameters['owner']!,
            backPath:
                '/shared-packing/${Uri.encodeComponent(state.pathParameters['owner']!)}/${Uri.encodeComponent(state.pathParameters['list']!)}',
          ),
        ),
        GoRoute(
          path: '/profile',
          builder: (context, state) => const ProfileScreen(),
        ),
      ],
    ),
  ],
);
