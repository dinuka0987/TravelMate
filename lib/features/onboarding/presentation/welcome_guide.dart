import 'package:flutter/material.dart';

import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';
import '../../../core/theme/app_colors.dart';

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

  static const _photos = [
    'mirissa-coast',
    'ella-bridge',
    'sigiriya-view',
    'ella',
    'mirissa',
  ];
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
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AtlasPanel(
                          photo: Image.asset(
                            'assets/images/${_photos[index]}.jpg',
                            fit: BoxFit.cover,
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            height: (MediaQuery.sizeOf(context).height * .35)
                                .clamp(94, 280),
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: Row(
                                children: [
                                  AppIcon(
                                    step.icon,
                                    color: AppColors.sand,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      step.label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(color: AppColors.white),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          step.title,
                          style: Theme.of(context).textTheme.displaySmall,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          step.text,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 6),
              child: LinearProgressIndicator(
                value: (_page + 1) / _steps.length,
                minHeight: 4,
                borderRadius: BorderRadius.circular(8),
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
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? const Duration(milliseconds: 1)
                                  : const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            ),
                      child: const Text('Back'),
                    ),
                  if (_page > 0) const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving
                          ? null
                          : () {
                              if (_page == _steps.length - 1) {
                                _finish();
                              } else {
                                _controller.nextPage(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? const Duration(milliseconds: 1)
                                      : const Duration(milliseconds: 250),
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
