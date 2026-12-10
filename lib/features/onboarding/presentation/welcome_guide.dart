import 'package:flutter/material.dart';

import '../../../core/widgets/app_icon.dart';

class WelcomeGuide extends StatefulWidget {
  const WelcomeGuide({super.key, required this.onComplete});

  final Future<void> Function() onComplete;

  @override
  State<WelcomeGuide> createState() => _WelcomeGuideState();
}

class _WelcomeGuideState extends State<WelcomeGuide> {
  final _controller = PageController();
  int _page = 0;
  bool _saving = false;

  static const _steps = [
    (
      icon: AppIcons.explore_outlined,
      label: 'Discover Amazing Places',
      title: 'Explore the World',
      text: 'Discover beautiful destinations, hidden gems, and amazing places to visit around the world.',
    ),
    (
      icon: AppIcons.map_outlined,
      label: 'Explore with an Interactive Map',
      title: 'Find Places Around You',
      text: 'Explore destinations on an interactive map, find nearby attractions, and navigate places you want to visit.',
    ),
    (
      icon: AppIcons.event_note_outlined,
      label: 'Plan Your Adventures',
      title: 'Plan Your Perfect Trip',
      text: 'Organize your trips, save destinations, and create your own travel plans with everything in one place.',
    ),
    (
      icon: AppIcons.people_outline,
      label: 'Share Your Experiences',
      title: 'Travel Together',
      text: 'Share your favorite places, rate destinations, add reviews, and help other travelers discover new experiences.',
    ),
    (
      icon: AppIcons.travel_explore,
      label: 'Start Your Journey',
      title: 'Your Next Adventure Starts Here',
      text: 'Your travel journey begins now. Discover new places, plan unforgettable trips, and create memories.',
    ),
  ];

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      await widget.onComplete();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _saving ? null : _finish,
                child: const Text('Skip guide'),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _steps.length,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, index) {
                  final step = _steps[index];
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 64,
                            backgroundColor: colors.primaryContainer,
                            child: AppIcon(
                              step.icon,
                              size: 64,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 32),
                          Text(
                            step.label,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: colors.primary),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            step.title,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            step.text,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Text(
              'Step ${_page + 1} of ${_steps.length}',
              semanticsLabel: 'Guide step ${_page + 1} of ${_steps.length}',
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  if (_page > 0)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => _controller.previousPage(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            ),
                      child: const Text('Back'),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _saving
                        ? null
                        : () {
                            if (_page == _steps.length - 1) {
                              _finish();
                            } else {
                              _controller.nextPage(
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              );
                            }
                          },
                    child: Text(
                      _saving
                          ? 'Opening…'
                          : _page == _steps.length - 1
                          ? 'Get Started'
                          : 'Next',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
