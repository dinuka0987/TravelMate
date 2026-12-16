import '../../../core/widgets/atlas_surfaces.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/utils/mobile_number.dart';
import '../../../core/widgets/app_icon.dart';

class PhoneDiscoveryScreen extends ConsumerStatefulWidget {
  const PhoneDiscoveryScreen({
    super.key,
    required this.uid,
    required this.number,
  });

  final String uid;
  final String number;

  @override
  ConsumerState<PhoneDiscoveryScreen> createState() =>
      _PhoneDiscoveryScreenState();
}

class _PhoneDiscoveryScreenState extends ConsumerState<PhoneDiscoveryScreen> {
  late final _number = TextEditingController(text: widget.number);
  final _code = TextEditingController();
  String? _verificationId;
  String? _requestedNumber;
  String? _error;
  int _attempt = 0;
  bool _sending = false;
  bool _saving = false;

  bool get _busy => _sending || _saving;

  DocumentReference<Map<String, dynamic>> get _setting => ref
      .read(firestoreProvider)
      .doc('users/${widget.uid}/sharing_settings/phone');

  User _currentUser(FirebaseAuth auth) {
    final user = auth.currentUser;
    if (user == null || user.uid != widget.uid) {
      throw const FormatException('Sign in again to verify your number.');
    }
    return user;
  }

  @override
  void dispose() {
    _number.dispose();
    _code.dispose();
    super.dispose();
  }

  String _message(Object error) {
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'invalid-phone-number' => 'Check the mobile number and country code.',
        'invalid-verification-code' => 'The SMS code is incorrect.',
        'session-expired' || 'invalid-verification-id' =>
          'This code has expired. Request a new code.',
        'credential-already-in-use' || 'phone-number-already-exists' =>
          'That number is already linked to another account.',
        'operation-not-allowed' ||
        'billing-not-enabled' => 'SMS verification is unavailable right now.',
        'quota-exceeded' => 'The SMS limit has been reached. Try again later.',
        _ => friendlyError(error),
      };
    }
    return friendlyError(error);
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    final number = normalizeMobileNumber(_number.text);
    if (number == null) {
      setState(() => _error = 'Enter a mobile number with its country code.');
      return;
    }
    FocusScope.of(context).unfocus();
    final auth = ref.read(authProvider);
    final attempt = ++_attempt;
    setState(() {
      _error = null;
      _verificationId = null;
      _requestedNumber = number;
      _code.clear();
      _sending = true;
    });
    void failed(Object error) {
      if (!mounted || attempt != _attempt || _saving) return;
      setState(() {
        _error = _message(error);
        _sending = false;
      });
    }

    void codeReady(String id) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _verificationId = id;
        _sending = false;
      });
    }

    try {
      final user = _currentUser(auth);
      await user.reload();
      if (!mounted || attempt != _attempt) return;
      if (_currentUser(auth).phoneNumber == number) {
        await _enable(number);
        return;
      }
      await auth.verifyPhoneNumber(
        phoneNumber: number,
        verificationCompleted: (credential) async {
          if (mounted && attempt == _attempt) await _enable(number, credential);
        },
        verificationFailed: failed,
        codeSent: (id, _) => codeReady(id),
        codeAutoRetrievalTimeout: codeReady,
      );
    } catch (error) {
      failed(error);
    }
  }

  Future<void> _enable(String number, [PhoneAuthCredential? credential]) async {
    if (_saving || !mounted) return;
    final auth = ref.read(authProvider);
    final setting = _setting;
    setState(() {
      _sending = false;
      _saving = true;
      _error = null;
    });
    try {
      final user = _currentUser(auth);
      if (credential != null && user.phoneNumber != number) {
        if (user.phoneNumber == null) {
          await user.linkWithCredential(credential);
        } else {
          await user.updatePhoneNumber(credential);
        }
      }
      await _currentUser(auth).reload();
      if (_currentUser(auth).phoneNumber != number) {
        throw const FormatException('Verify this mobile number again.');
      }
      await _currentUser(auth).getIdToken(true);
      _currentUser(auth);
      await setting.set({'phoneNumber': number});
      if (!mounted) return;
      _attempt++;
      setState(() => _verificationId = null);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _disable() async {
    if (_busy) return;
    _attempt++;
    setState(() {
      _saving = true;
      _error = null;
      _verificationId = null;
    });
    try {
      await _setting.delete();
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _verifyCode() {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the six-digit SMS code.');
      return;
    }
    _enable(
      _requestedNumber!,
      PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: code,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(phoneSharingEnabledProvider);
    return PopScope(
      canPop: !_saving,
      child: AtlasPage(
        appBar: AtlasAppBar(title: const Text('Mobile discovery')),
        body: StreamBuilder(
          stream: _settingsStream,
          builder: (context, snapshot) {
            final activeNumber =
                snapshot.data?.data()?['phoneNumber'] as String?;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                AtlasPanel(
                  radius: 26,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppIcon(
                        AppIcons.people_outline,
                        size: 29,
                        color: Color(0xffe5fd62),
                      ),
                      const SizedBox(height: 11),
                      const Text(
                        'Find your travel crew',
                        style: TextStyle(
                          color: Colors.white,
                          fontFamily: 'Instrument Serif',
                          fontSize: 37,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        'Verify your mobile number to let friends add you to trips with that number.',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: const Color(0xffe5ece8)),
                      ),
                    ],
                  ),
                ),
                if (activeNumber != null) ...[
                  const SizedBox(height: 16),
                  SectionLabel('Discovery is on for $activeNumber'),
                  OutlinedButton(
                    onPressed: _busy ? null : _disable,
                    child: const Text('Turn off discovery'),
                  ),
                ],
                if (snapshot.hasError)
                  const Text('Could not load mobile discovery settings.'),
                if (enabled) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _number,
                    enabled: !_busy && _verificationId == null,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    decoration: const InputDecoration(
                      labelText: 'Mobile number',
                      hintText: '+94 77 123 4567',
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_verificationId != null) ...[
                    TextField(
                      controller: _code,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      maxLength: 6,
                      decoration: const InputDecoration(labelText: 'SMS code'),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : _verifyCode,
                      child: const Text('Verify and enable discovery'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              _attempt++;
                              setState(() {
                                _verificationId = null;
                                _error = null;
                              });
                            },
                      child: const Text('Request a new code or change number'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: _busy ? null : _sendCode,
                      child: const Text('Verify mobile number'),
                    ),
                ] else
                  const Text('Mobile verification is unavailable.'),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  late final _settingsStream = _setting.snapshots();
}
