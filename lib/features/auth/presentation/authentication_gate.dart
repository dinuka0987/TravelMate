import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../data/auth_repository.dart';
import 'auth_controller.dart';
import 'mobile_profile_screen.dart';
import '../../profile/data/profile_repository.dart';
import '../../../core/utils/mobile_number.dart';
import 'auth_screen.dart';

final mobileProfileCompleteProvider = Provider<AsyncValue<bool>>((ref) {
  return ref
      .watch(profileProvider)
      .whenData(
        (profile) => normalizeMobileNumber(profile?.mobileNumber ?? '') != null,
      );
});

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
    final user = session.asData?.value;
    if (user != null && !busy) {
      final profile = ref.watch(mobileProfileCompleteProvider);
      return profile.when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load your TravelMate profile.'),
                TextButton(
                  onPressed: () => ref.invalidate(profileProvider),
                  child: const Text('Retry'),
                ),
                TextButton(
                  onPressed: () => ref.read(authRepositoryProvider).signOut(),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
        data: (complete) => complete
            ? child
            : MobileProfileScreen(key: ValueKey(user.uid), user: user),
      );
    }
    return AuthScreen(onAuthenticated: onAuthenticated);
  }
}
