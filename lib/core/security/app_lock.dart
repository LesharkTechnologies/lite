import 'package:local_auth/local_auth.dart';

/// Thin wrapper around device authentication.
///
/// The result is only a local convenience gate. It is never sent to the API and
/// never replaces server-side authorization.
class AppLock {
  AppLock({LocalAuthentication? auth}) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  Future<bool> authenticate({String reason = 'Unlock Ispilo'}) async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      return false;
    }
  }
}
