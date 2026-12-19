import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/utils/mobile_number.dart';
import '../data/auth_repository.dart';
import 'auth_controller.dart';

enum _AuthPage { login, register, reset }

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, required this.onAuthenticated});
  final VoidCallback onAuthenticated;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _mobile = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  _AuthPage _page = _AuthPage.login;
  bool _showPassword = false;
  String? _error;
  String? _message;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _mobile.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _changePage(_AuthPage page) {
    _form.currentState?.reset();
    _password.clear();
    _confirmation.clear();
    if (page != _AuthPage.register) _mobile.clear();
    setState(() {
      _page = page;
      _showPassword = false;
      _error = null;
      _message = null;
    });
  }

  Future<void> _authenticate({bool google = false}) async {
    if (ref.read(authActionProvider)) return;
    if (!google && !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _message = null;
    });
    final reset = !google && _page == _AuthPage.reset;
    try {
      await ref.read(authActionProvider.notifier).run(() async {
        final repository = ref.read(authRepositoryProvider);
        if (google) {
          await repository.signIn();
        } else if (reset) {
          await repository.sendPasswordReset(_email.text);
        } else if (_page == _AuthPage.register) {
          await repository.registerWithEmail(
            _name.text,
            _email.text,
            _password.text,
            mobileNumber: normalizeMobileNumber(_mobile.text),
          );
        } else {
          await repository.signInWithEmail(_email.text, _password.text);
        }
        if (!reset) {
          TextInput.finishAutofillContext();
          widget.onAuthenticated();
        }
      });
      if (mounted && reset) {
        setState(
          () => _message = 'If an account uses this email, you will receive a password reset link. Check your inbox and spam folder.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authActionProvider);
    final ready = ref.watch(backendReadyProvider);
    final session = ref.watch(authStateProvider);
    final register = _page == _AuthPage.register;
    final reset = _page == _AuthPage.reset;
    final colors = Theme.of(context).colorScheme;
    final enabled = ready && !busy;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final heroHeight = register || reset || keyboardOpen || !ready
        ? 116.0
        : (screenHeight * .32).clamp(136.0, 264.0);
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _AuthMasthead(
                        minHeight: heroHeight,
                        photo: register
                            ? 'assets/images/auth-mirissa-coast.jpg'
                            : 'assets/images/auth-mirissa-sunset.jpg',
                        title: reset
                            ? 'Reset your password'
                            : register
                            ? 'Create your account'
                            : 'Welcome to TravelMate',
                        eyebrow: reset
                            ? 'ACCOUNT RECOVERY'
                            : register
                            ? 'YOUR TRAVEL JOURNAL'
                            : 'THE TRAVEL CLUB',
                      ),
                      const SizedBox(height: 22),
                      Text(
                        reset
                            ? 'Enter the email you use for TravelMate.'
                            : register
                            ? 'Make a space for the places you want to go.'
                            : 'Your saved places and travel plans are waiting.',
                        style: Theme.of(context).textTheme.bodyLarge
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 18),
                      if (!ready || session.hasError) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colors.errorContainer,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              !ready
                                  ? 'Sign-in is temporarily unavailable. Please reopen the app and try again.'
                                  : 'Your session could not be checked. Please retry.',
                              style: TextStyle(color: colors.onErrorContainer),
                            ),
                          ),
                        ),
                        if (session.hasError)
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => ref.invalidate(authStateProvider),
                            child: const Text('Retry'),
                          ),
                        const SizedBox(height: 16),
                      ],
                      if (register) ...[
                        TextFormField(
                          key: const Key('auth_name'),
                          controller: _name,
                          enabled: enabled,
                          autofillHints: const [AutofillHints.name],
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Name',
                            prefixIcon: AppIcon(AppIcons.person_outline),
                          ),
                          validator: (value) =>
                              value == null ||
                                  value.trim().isEmpty ||
                                  value.trim().length > 80
                              ? 'Enter your name (1–80 characters).'
                              : null,
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        key: const Key('auth_email'),
                        controller: _email,
                        enabled: enabled,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: reset
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onFieldSubmitted: reset && enabled
                            ? (_) => _authenticate()
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: AppIcon(AppIcons.email_outlined),
                        ),
                        validator: (value) =>
                            RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                .hasMatch(value?.trim() ?? '')
                            ? null
                            : 'Enter a valid email address.',
                      ),
                      if (register) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          key: const Key('auth_mobile_number'),
                          controller: _mobile,
                          enabled: enabled,
                          keyboardType: TextInputType.phone,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            helperText: 'Required. Verify it to share trips.',
                            hintText: '+94 77 123 4567',
                            prefixIcon: AppIcon(AppIcons.phone_outlined),
                          ),
                          validator: (value) {
                            final input = value?.trim() ?? '';
                            if (input.isEmpty)
                              return 'Enter your mobile number.';
                            if (normalizeMobileNumber(input) != null) {
                              return null;
                            }
                            return 'Enter a valid mobile number with country code.';
                          },
                        ),
                      ],
                      if (!reset) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          key: const Key('auth_password'),
                          controller: _password,
                          enabled: enabled,
                          obscureText: !_showPassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: [
                            register
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          textInputAction: register
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onFieldSubmitted: !register && enabled
                              ? (_) => _authenticate()
                              : null,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const AppIcon(AppIcons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _showPassword
                                  ? 'Hide password'
                                  : 'Show password',
                              onPressed: enabled
                                  ? () => setState(
                                      () => _showPassword = !_showPassword,
                                    )
                                  : null,
                              icon: AppIcon(
                                _showPassword
                                    ? AppIcons.visibility_off_outlined
                                    : AppIcons.visibility_outlined,
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? 'Enter your password.'
                              : register && value.length < 8
                              ? 'Use at least 8 characters.'
                              : null,
                        ),
                        if (register) ...[
                          const SizedBox(height: 16),
                          TextFormField(
                            key: const Key('auth_confirm_password'),
                            controller: _confirmation,
                            enabled: enabled,
                            obscureText: !_showPassword,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: enabled
                                ? (_) => _authenticate()
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Confirm password',
                              prefixIcon: AppIcon(AppIcons.lock_outline),
                            ),
                            validator: (value) => value == null || value.isEmpty
                                ? 'Confirm your password.'
                                : value != _password.text
                                ? 'Passwords do not match.'
                                : null,
                          ),
                        ] else
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: busy
                                  ? null
                                  : () => _changePage(_AuthPage.reset),
                              child: const Text('Forgot password?'),
                            ),
                          ),
                      ],
                      if (_error != null || _message != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _error ?? _message!,
                              style: TextStyle(
                                color: _error == null
                                    ? colors.primary
                                    : colors.error,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: enabled ? () => _authenticate() : null,
                        child: Text(
                          busy
                              ? 'Please wait…'
                              : reset
                              ? 'Send reset link'
                              : register
                              ? 'Create account'
                              : 'Log in',
                        ),
                      ),
                      if (!reset) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            children: [
                              Expanded(child: Divider()),
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 12),
                                child: Text('or'),
                              ),
                              Expanded(child: Divider()),
                            ],
                          ),
                        ),
                        Center(
                          child: IconButton(
                            tooltip: 'Continue with Google',
                            onPressed: enabled
                                ? () => _authenticate(google: true)
                                : null,
                            style: IconButton.styleFrom(
                              minimumSize: const Size.square(48),
                              padding: EdgeInsets.zero,
                            ),
                            // Unmodified Google pre-approved light icon button.
                            icon: Opacity(
                              opacity: enabled ? 1 : .45,
                              child: Image.asset(
                                'assets/images/google-sign-in-icon.png',
                                width: 48,
                                height: 48,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => _changePage(
                                register || reset
                                    ? _AuthPage.login
                                    : _AuthPage.register,
                              ),
                        child: Text(
                          register || reset
                              ? 'Already have an account? Log in'
                              : 'New to TravelMate? Register',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthMasthead extends StatelessWidget {
  const _AuthMasthead({
    required this.title,
    required this.eyebrow,
    required this.minHeight,
    required this.photo,
  });
  final String title;
  final String eyebrow;
  final double minHeight;
  final String photo;

  @override
  Widget build(BuildContext context) => ClipRRect(
    key: const ValueKey('auth_masthead'),
    borderRadius: BorderRadius.circular(30),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Stack(
        alignment: AlignmentDirectional.bottomStart,
        children: [
          Positioned.fill(
            child: Image.asset(
              photo,
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.16),
              excludeFromSemantics: true,
              errorBuilder: (context, error, stackTrace) =>
                  const ColoredBox(color: Color(0xff073748)),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0x7509232c), Color(0xf009232c)],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(21, 24, 21, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AppIcon(
                      AppIcons.travel_explore,
                      size: 20,
                      color: Color(0xffe5fd62),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        eyebrow,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: const Color(0xffe5fd62),
                              letterSpacing: 1.4,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 39,
                      height: 1,
                      fontFamily: 'Instrument Serif',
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
