import 'package:firebase_auth/firebase_auth.dart';

class PreviewUser implements User {
  @override
  String get uid => 'preview-user';

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected user property');
}
