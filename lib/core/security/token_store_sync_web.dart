import 'dart:math';

import 'package:web/web.dart' as web;

const _kRevisionKey = 'ispilo_auth_store_rev_v1';

/// Reads the cross-tab token revision marker. This is only a cache-busting
/// signal; credentials themselves stay encrypted in flutter_secure_storage.
String? readTokenStoreRevision() =>
    web.window.localStorage.getItem(_kRevisionKey);

String? bumpTokenStoreRevision() {
  final revision =
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 32)}';
  web.window.localStorage.setItem(_kRevisionKey, revision);
  return revision;
}
