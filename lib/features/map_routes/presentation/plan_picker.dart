import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/friendly_error.dart';
import 'map_surfaces.dart';
import '../../../core/widgets/app_icon.dart';
import '../../plans/data/plans_repository.dart';
import '../../plans/presentation/plan_editor.dart' show planDate;

Future<void> chooseTravelPlan(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .65,
        ),
        child: const _PlanPicker(),
      ),
    );

class _PlanPicker extends ConsumerWidget {
  const _PlanPicker();
  @override
  Widget build(BuildContext context, WidgetRef ref) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const MapKicker('ROUTE LIBRARY'),
                      Text(
                        'Choose travel plan',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const AppIcon(AppIcons.close),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ref
                .watch(plansProvider)
                .when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: LinearProgressIndicator(),
                  ),
                  error: (e, _) => Center(
                    heightFactor: 1,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(friendlyError(e)),
                        TextButton(
                          onPressed: () => ref.invalidate(plansProvider),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  data: (plans) => plans.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: FilledButton(
                            onPressed: () {
                              Navigator.pop(context);
                              context.go('/plans');
                            },
                            child: const Text('Create a travel plan'),
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          children: [
                            for (final plan in plans)
                              Column(
                                children: [
                                  ListTile(
                                    leading: const MapPinTile(
                                      AppIcons.route_outlined,
                                    ),
                                    title: Text(plan.title),
                                    subtitle: Text(
                                      '${planDate(context, plan.departure)} · ${plan.stops.length} stops',
                                    ),
                                    trailing: const AppIcon(
                                      AppIcons.chevron_right,
                                    ),
                                    onTap: () {
                                      Navigator.pop(context);
                                      context.go(
                                        Uri(
                                          path: '/map',
                                          queryParameters: {'plan': plan.id},
                                        ).toString(),
                                      );
                                    },
                                  ),
                                  const Divider(indent: 68, endIndent: 12),
                                ],
                              ),
                          ],
                        ),
                ),
          ),
        ],
      ),
    ),
  );
}
