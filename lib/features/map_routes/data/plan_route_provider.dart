import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../plans/data/plans_repository.dart';
import '../../plans/data/trip_services.dart';
import '../../plans/domain/travel_plan.dart';
import '../../packing/data/packing_sharing.dart';

final sharedPlanRouteProvider = FutureProvider.autoDispose
    .family<DrivingEstimate, SharedPlanKey>((ref, key) async {
      final state = ref.watch(sharedPlanProvider(key));
      final plan = state.hasValue
          ? state.value
          : await ref.watch(sharedPlanProvider(key).future);
      if (plan == null) {
        throw const FormatException(
          'This shared travel plan is no longer available.',
        );
      }
      final result = await ref.watch(tripServicesProvider).estimate(plan);
      if (result.geometry.length < 2) {
        throw const FormatException(
          'The route map could not be loaded. Please retry.',
        );
      }
      return result;
    });

// Refetch on ordered coordinate changes; private titles/notes/visited markers
// never go to the routing provider or invalidate a cached road route.
final planRouteProvider = FutureProvider.autoDispose
    .family<DrivingEstimate, String>((ref, id) async {
      final state = ref.watch(planProvider(id));
      final plan = state.hasValue
          ? state.value
          : await ref.watch(planProvider(id).future);
      if (plan == null) {
        throw const FormatException('This travel plan is no longer available.');
      }
      final result = await ref.watch(tripServicesProvider).estimate(plan);
      if (result.geometry.length < 2) {
        throw const FormatException(
          'The route map could not be loaded. Please retry.',
        );
      }
      return result;
    });
