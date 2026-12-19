import '../../../core/widgets/atlas_surfaces.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/utils/mobile_number.dart';
import '../../../core/widgets/app_icon.dart';

bool get supportsMobileVerification =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

class PhoneDiscoveryScreen extends ConsumerStatefulWidget {
  const PhoneDiscoveryScreen({
    super.key,
    required this.uid,
    required this.number,
    this.returnOnVerified = false,
  });

  final String uid;
  final String number;
  final bool returnOnVerified;

  @override
  ConsumerState<PhoneDiscoveryScreen> createState() =>
      _PhoneDiscoveryScreenState();
}

class _PhoneDiscoveryScreenState extends ConsumerState<PhoneDiscoveryScreen> {
  late final _number = TextEditingController(text: widget.number);
  final _code = TextEditingController();
  String? _verificationId;
  ConfirmationResult? _webConfirmation;
  bool get _codeReady => _verificationId != null || _webConfirmation != null;
  String? _requestedNumber;
  String? _error;
  int _attempt = 0;
  bool _sending = false;
  bool _saving = false;
  bool _optIn = false;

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
      _webConfirmation = null;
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
      if (kIsWeb) {
        final account = _currentUser(auth);
        if (account.phoneNumber != null) {
          throw const FormatException(
            'Use the Android or iOS app to change a verified number.',
          );
        }
        final confirmation = await account.linkWithPhoneNumber(number);
        if (mounted && attempt == _attempt) {
          setState(() {
            _webConfirmation = confirmation;
            _sending = false;
          });
        }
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

  Future<void> _enable(
    String number, [
    PhoneAuthCredential? credential,
    String? webCode,
  ]) async {
    if (_saving || !mounted) return;
    final auth = ref.read(authProvider);
    final setting = _setting;
    final db = ref.read(firestoreProvider);
    setState(() {
      _sending = false;
      _saving = true;
      _error = null;
    });
    try {
      final user = _currentUser(auth);
      final previousNumber = user.phoneNumber;
      if (webCode != null) {
        await _webConfirmation!.confirm(webCode);
      } else if (credential != null && user.phoneNumber != number) {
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
      final batch = db.batch();
      batch.update(db.doc('users/${widget.uid}'), {
        'mobileNumber': number,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      // An old opt-in never carries over to a new number without consent.
      if (_optIn) {
        batch.set(setting, {'phoneNumber': number});
      } else if (previousNumber != number) {
        batch.delete(setting);
      }
      await batch.commit();
      if (widget.returnOnVerified && mounted) {
        Navigator.of(context).pop();
        return;
      }
      if (!mounted) return;
      _attempt++;
      setState(() {
        _verificationId = null;
        _webConfirmation = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setDiscovery(String? number) async {
    if (_busy) return;
    _attempt++;
    setState(() {
      _saving = true;
      _error = null;
      _verificationId = null;
      _webConfirmation = null;
    });
    try {
      if (number == null) {
        await _setting.delete();
      } else {
        final auth = ref.read(authProvider);
        final user = _currentUser(auth);
        if (user.phoneNumber != number) {
          throw const FormatException('Verify this mobile number again.');
        }
        await user.getIdToken(true);
        _currentUser(auth);
        await _setting.set({'phoneNumber': number});
      }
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
    if (_webConfirmation != null) {
      _enable(_requestedNumber!, null, code);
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
    final verified = ref.watch(verifiedMobileProvider).asData?.value;
    return PopScope(
      canPop: !_saving,
      child: AtlasPage(
        appBar: AtlasAppBar(title: const Text('Mobile verification')),
        body: StreamBuilder(
          stream: _settingsStream,
          builder: (context, snapshot) {
            final activeNumber =
                snapshot.data?.data()?['phoneNumber'] as String?;
            final discovering = verified != null && activeNumber == verified;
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
                        'Verify your number to add friends. Turn on discovery separately if you want friends to add you using your number.',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: const Color(0xffe5ece8)),
                      ),
                    ],
                  ),
                ),
                if (verified != null) ...[
                  const SizedBox(height: 16),
                  SectionLabel('Verified · $verified'),
                  const SizedBox(height: 6),
                  Text(
                    discovering
                        ? 'Friends with this number can add you. Your number is never shown in the trip.'
                        : 'Discovery is off. You can still add friends who have turned theirs on.',
                  ),
                  OutlinedButton(
                    onPressed: _busy || (!enabled && !discovering)
                        ? null
                        : () => _setDiscovery(discovering ? null : verified),
                    child: Text(
                      discovering ? 'Turn off discovery' : 'Turn on discovery',
                    ),
                  ),
                ],
                if (snapshot.hasError)
                  const Text('Could not load mobile discovery settings.'),
                if (enabled &&
                    supportsMobileVerification &&
                    (!kIsWeb || verified == null)) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _number,
                    enabled: !_busy && !_codeReady,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    decoration: const InputDecoration(
                      labelText: 'Mobile number',
                      hintText: '+94 77 123 4567',
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _optIn,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _optIn = value ?? false),
                    title: const Text('Let friends find me by this number'),
                    subtitle: const Text(
                      'Optional. Your number won’t appear on shared trips.',
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                  const SizedBox(height: 8),
                  if (_codeReady) ...[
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
                      child: const Text('Verify SMS code'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              _attempt++;
                              setState(() {
                                _verificationId = null;
                                _webConfirmation = null;
                                _error = null;
                              });
                            },
                      child: const Text('Request a new code or change number'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: _busy ? null : _sendCode,
                      child: Text(
                        verified == null
                            ? 'Send SMS code'
                            : 'Verify a different number',
                      ),
                    ),
                ] else if (!enabled || !supportsMobileVerification)
                  const Text(
                    'Mobile verification is unavailable on this device or service.',
                  ),
                if (enabled && kIsWeb && verified != null)
                  const Text(
                    'To change this number, use the Android or iOS app.',
                  ),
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
