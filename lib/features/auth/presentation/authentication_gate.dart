import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import 'auth_controller.dart';
import 'auth_screen.dart';

class AuthenticationGate extends ConsumerWidget {
  const AuthenticationGate({
    super.key,
    required this.child,
    required this.onAuthenticated,
  });

  final Widget child;
  final VoidCallback onAuthenticated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authStateProvider);
    final busy = ref.watch(authActionProvider);
    if (session.isLoading && !busy) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (session.asData?.value != null && !busy) return child;
    return AuthScreen(onAuthenticated: onAuthenticated);
  }
}
