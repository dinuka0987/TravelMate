import 'package:flutter_riverpod/flutter_riverpod.dart';

final authActionProvider = NotifierProvider<AuthActionController, bool>(
  AuthActionController.new,
);

class AuthActionController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<void> run(Future<void> Function() action) async {
    if (state) return;
    state = true;
    try {
      await action();
    } finally {
      state = false;
    }
  }
}
