import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../../app/guest_browse_policy.dart';
import 'data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(safeDioProvider),
    ref.watch(secureTokenStoreProvider),
    ref.watch(authSessionCoordinatorProvider),
  );
});

final hasSessionProvider = FutureProvider<bool>((ref) async {
  ref.watch(sessionRevisionProvider);
  final tokens =
      (await ref.watch(authSessionCoordinatorProvider).snapshot()).tokens;
  // Keep an encrypted session while offline. Expired access credentials are
  // rotated by AuthInterceptor when the API is reachable again.
  return tokens?.hasAccessToken ?? false;
});

/// The authenticated account role restored from encrypted device storage.
/// Screens use this for early UX gates; the Go API remains authoritative.
final sessionRoleProvider = FutureProvider<String?>((ref) async {
  if (!await ref.watch(hasSessionProvider.future)) return null;
  final tokens =
      (await ref.watch(authSessionCoordinatorProvider).snapshot()).tokens;
  final role = tokens?.role?.trim().toLowerCase();
  return role == null || role.isEmpty ? null : role;
});

class AuthContinuationController extends Notifier<String?> {
  @override
  String? build() => null;

  void requestAfterSignIn({
    String? ispId,
    String? technicianId,
    bool installation = false,
  }) {
    if (technicianId != null &&
        RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(technicianId)) {
      state = '/requests/new?tech_id=${Uri.encodeQueryComponent(technicianId)}';
      return;
    }
    if (ispId == null ||
        ispId.isEmpty ||
        !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(ispId)) {
      state = installation ? '/installations/new' : '/requests/new';
      return;
    }
    final path = installation ? '/installations/new' : '/requests/new';
    state = '$path?isp_id=${Uri.encodeQueryComponent(ispId)}';
  }

  void viewRequestsAfterSignIn() {
    state = '/?tab=requests';
  }

  /// Preserves the exact local screen the user was trying to open before the
  /// router sent them to sign in.
  void rememberAfterSignIn(String? next) {
    final safe = safePostAuthDestination(next);
    if (safe != null) state = safe;
  }

  String? peek() => state;

  void clear() => state = null;

  String take() {
    final destination = state ?? '/';
    state = null;
    return destination;
  }

  /// Returns and clears the remembered post-auth destination, or `null` when
  /// no explicit continuation was stored (allowing callers to route by role).
  String? takeOrNull() {
    final destination = state;
    state = null;
    return destination;
  }
}

final authContinuationProvider =
    NotifierProvider<AuthContinuationController, String?>(
      AuthContinuationController.new,
    );

/// Cached registration form draft so returning via "Edit phone number" always
/// restores every previously entered detail.
class RegisterDraft {
  const RegisterDraft({
    this.roleIndex = 0,
    this.name = '',
    this.phone = '',
    this.email = '',
    this.username = '',
    this.password = '',
    this.county = '',
    this.town = '',
  });

  final int roleIndex;
  final String name;
  final String phone;
  final String email;
  final String username;
  final String password;
  final String county;
  final String town;
}

class RegisterDraftController extends Notifier<RegisterDraft?> {
  @override
  RegisterDraft? build() => null;

  void save(RegisterDraft draft) => state = draft;
  void clear() => state = null;
}

final registerDraftProvider =
    NotifierProvider<RegisterDraftController, RegisterDraft?>(
      RegisterDraftController.new,
    );

class ForgotPasswordDraftController extends Notifier<String?> {
  @override
  String? build() => null;

  void save(String identifier) => state = identifier;
  void clear() => state = null;
}

final forgotPasswordDraftProvider =
    NotifierProvider<ForgotPasswordDraftController, String?>(
      ForgotPasswordDraftController.new,
    );

/// Ephemeral in-RAM credential handoff between Login <-> Register so a user who
/// typed their phone/username and password on the wrong auth screen doesn't
/// have to retype them. Never persisted to disk and cleared on sign-in.
class AuthCredentialsHandoff {
  const AuthCredentialsHandoff({this.identifier = '', this.password = ''});

  final String identifier;
  final String password;

  bool get isEmpty => identifier.trim().isEmpty && password.isEmpty;
}

class AuthCredentialsHandoffController
    extends Notifier<AuthCredentialsHandoff?> {
  @override
  AuthCredentialsHandoff? build() => null;

  void save({String identifier = '', String password = ''}) {
    final cleanId = identifier.trim();
    if (cleanId.isEmpty && password.isEmpty) return;
    state = AuthCredentialsHandoff(identifier: cleanId, password: password);
  }

  void clear() => state = null;
}

final authCredentialsHandoffProvider =
    NotifierProvider<AuthCredentialsHandoffController, AuthCredentialsHandoff?>(
      AuthCredentialsHandoffController.new,
    );

/// Tracks whether an unauthenticated user explicitly chose to browse as a
/// guest during the current app session. Starts false so the app opens on
/// `/register` instead of `/` as a guest.
class GuestBrowseApprovedController extends Notifier<bool> {
  @override
  bool build() => false;

  void approve() => state = true;
  void reset() => state = false;
}

final guestBrowseApprovedProvider =
    NotifierProvider<GuestBrowseApprovedController, bool>(
      GuestBrowseApprovedController.new,
    );
