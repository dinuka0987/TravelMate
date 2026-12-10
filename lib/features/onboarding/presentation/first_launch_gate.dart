import 'package:flutter/material.dart';

import '../data/guide_preferences.dart';
import 'welcome_guide.dart';

class FirstLaunchGate extends StatefulWidget {
  const FirstLaunchGate({super.key, required this.child, this.preferences});

  final Widget child;
  final GuidePreferences? preferences;

  @override
  State<FirstLaunchGate> createState() => _FirstLaunchGateState();
}

class _FirstLaunchGateState extends State<FirstLaunchGate> {
  late final _preferences = widget.preferences ?? GuidePreferences();
  bool? _completed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool completed;
    try {
      completed = await _preferences.isCompleted();
    } catch (_) {
      completed = false;
    }
    if (mounted) setState(() => _completed = completed);
  }

  Future<void> _finish() async {
    try {
      await _preferences.complete();
    } catch (_) {
      // A preferences failure must not prevent access to the app.
    }
    if (mounted) setState(() => _completed = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_completed == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _completed! ? widget.child : WelcomeGuide(onComplete: _finish);
  }
}
