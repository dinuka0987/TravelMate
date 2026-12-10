import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_icon.dart';

import '../services/backend_providers.dart';
import '../utils/friendly_error.dart';
import '../../features/auth/data/auth_repository.dart';

class AccountGate extends ConsumerStatefulWidget {
  const AccountGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends ConsumerState<AccountGate> {
  bool _busy = false;
  String? _error;
  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signIn();
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(backendReadyProvider);
    final auth = ref.watch(authStateProvider);
    if (ready && auth.asData?.value != null && !_busy) return widget.child;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppIcon(AppIcons.account_circle_outlined, size: 72),
            const SizedBox(height: 16),
            Text(
              ready
                  ? 'Your TravelMate account'
                  : 'Connect TravelMate to Firebase',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              ready ? 'Sign-in required.' : 'Account features are unavailable.',
              textAlign: TextAlign.center,
            ),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
            if (ready)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _signIn,
                  icon: const AppIcon(AppIcons.login),
                  label: Text(_busy ? 'Signing in…' : 'Continue with Google'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
