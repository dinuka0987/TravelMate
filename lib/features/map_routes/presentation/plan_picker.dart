import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/app_icon.dart';
import '../../plans/data/plans_repository.dart';

Future<void> chooseTravelPlan(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => const _PlanPicker(),
    );

class _PlanPicker extends ConsumerWidget {
  const _PlanPicker();
  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .65,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Choose travel plan',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ref
                .watch(plansProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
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
                      ? Center(
                          child: TextButton(
                            onPressed: () {
                              Navigator.pop(context);
                              context.go('/plans');
                            },
                            child: const Text('Create a travel plan'),
                          ),
                        )
                      : ListView(
                          children: [
                            for (final plan in plans)
                              ListTile(
                                leading: const AppIcon(AppIcons.route_outlined),
                                title: Text(plan.title),
                                subtitle: Text('${plan.stops.length} stops'),
                                trailing: const AppIcon(AppIcons.chevron_right),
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
                          ],
                        ),
                ),
          ),
        ],
      ),
    ),
  );
}
