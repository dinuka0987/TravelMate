import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  bool _warmedPhotos = false;

  static const _photos = [
    'assets/images/guide-sigiriya.jpg',
    'assets/images/guide-galle.jpg',
    'assets/images/guide-train.jpg',
    'assets/images/guide-together.jpg',
    'assets/images/guide-falls.jpg',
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
      label: 'Bring Your Friends',
      title: 'Travel Together',
      text: 'Share your itinerary and pack together with friends, so everyone can see what’s planned and what’s ready.',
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_warmedPhotos) return;
    _warmedPhotos = true;
    // These bundled, resized images can be decoded before the user swipes.
    for (final photo in _photos) {
      unawaited(precacheImage(AssetImage(photo), context, onError: (_, _) {}));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xff09232c);
    const citron = Color(0xffe5fd62);
    final theme = Theme.of(context);
    final motion = MediaQuery.disableAnimationsOf(context);
    final duration = motion ? Duration.zero : const Duration(milliseconds: 260);
    final highContrast = MediaQuery.highContrastOf(context);
    final stepNumber = 'Step ${_page + 1} of ${_steps.length}';
    void pageTo(int page) {
      if (motion) {
        _controller.jumpToPage(page);
      } else {
        _controller.animateToPage(
          page,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      }
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: ink,
      ),
      child: Scaffold(
        backgroundColor: ink,
        body: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: duration,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: Image.asset(
                _photos[_page],
                key: ValueKey(_photos[_page]),
                fit: BoxFit.cover,
                alignment: const Alignment(0, -.22),
                excludeFromSemantics: true,
                errorBuilder: (context, error, stackTrace) =>
                    const ColoredBox(color: Color(0xff16404a)),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xa009232c),
                    ink.withValues(alpha: highContrast ? .72 : .04),
                    ink.withValues(alpha: highContrast ? .91 : .89),
                    ink,
                  ],
                  stops: const [0, .24, .71, 1],
                ),
              ),
            ),
            SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const AppIcon(
                            AppIcons.explore_outlined,
                            color: citron,
                            size: 26,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'TravelMate',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Flexible(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(30),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: 12,
                                  sigmaY: 12,
                                ),
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    backgroundColor: ink.withValues(
                                      alpha: highContrast ? 1 : .58,
                                    ),
                                    foregroundColor: Colors.white,
                                    disabledForegroundColor: Colors.white70,
                                    minimumSize: const Size(48, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    side: const BorderSide(
                                      color: Colors.white30,
                                    ),
                                  ),
                                  onPressed: _saving ? null : _finish,
                                  child: const Text(
                                    'Skip guide',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: PageView.builder(
                          controller: _controller,
                          itemCount: _steps.length,
                          onPageChanged: (page) => setState(() => _page = page),
                          itemBuilder: (context, index) {
                            final step = _steps[index];
                            return LayoutBuilder(
                              builder: (context, bounds) =>
                                  SingleChildScrollView(
                                    padding: const EdgeInsets.only(
                                      top: 18,
                                      bottom: 20,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: (bounds.maxHeight - 38)
                                            .clamp(0, double.infinity),
                                      ),
                                      child: Align(
                                        alignment: Alignment.bottomLeft,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                AppIcon(
                                                  step.icon,
                                                  color: citron,
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    step.label,
                                                    style: theme
                                                        .textTheme
                                                        .labelLarge
                                                        ?.copyWith(
                                                          color: citron,
                                                          letterSpacing: .6,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 11),
                                            Semantics(
                                              header: true,
                                              child: Text(
                                                step.title,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontFamily:
                                                      'Instrument Serif',
                                                  fontSize:
                                                      bounds.maxWidth >= 460
                                                      ? 68
                                                      : 53,
                                                  height: .97,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              step.text,
                                              style: theme.textTheme.bodyLarge
                                                  ?.copyWith(
                                                    color: const Color(
                                                      0xffe5ece8,
                                                    ),
                                                    height: 1.45,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                            );
                          },
                        ),
                      ),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          stepNumber,
                          semanticsLabel:
                              'Guide step ${_page + 1} of ${_steps.length}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 9),
                      ExcludeSemantics(
                        child: Row(
                          children: [
                            for (var i = 0; i < _steps.length; i++) ...[
                              if (i != 0) const SizedBox(width: 5),
                              Expanded(
                                child: AnimatedContainer(
                                  duration: duration,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: i <= _page ? citron : Colors.white38,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 17),
                      Row(
                        children: [
                          if (_page > 0) ...[
                            Flexible(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  disabledForegroundColor: Colors.white70,
                                  side: const BorderSide(color: Colors.white54),
                                  minimumSize: const Size(48, 54),
                                ),
                                onPressed: _saving
                                    ? null
                                    : () => pageTo(_page - 1),
                                child: const Text('Back'),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: citron,
                                foregroundColor: ink,
                                disabledBackgroundColor: const Color(
                                  0xff45666c,
                                ),
                                disabledForegroundColor: Colors.white,
                                minimumSize: const Size(48, 54),
                              ),
                              onPressed: _saving
                                  ? null
                                  : () {
                                      if (_page == _steps.length - 1) {
                                        _finish();
                                      } else {
                                        pageTo(_page + 1);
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
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
