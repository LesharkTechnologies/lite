import 'session_route_memory_stub.dart'
    if (dart.library.html) 'session_route_memory_web.dart' as impl;

/// Ephemeral session-RAM route memory.
///
/// - On Web: uses `window.sessionStorage` (tab memory only — survives leaving
///   Chrome / tab reload, cleared automatically when the tab/browser closes,
///   never written to persistent `localStorage`).
/// - On Mobile/Desktop: uses process RAM only (paired with Flutter's
///   `restorationScopeId` OS temporary bundle — cleared when the user exits
///   the app from recents or clears RAM, never written to persistent cache).
abstract final class SessionRouteMemory {
  static bool isRestorableRoute(String location) {
    final trimmed = location.trim();
    if (!trimmed.startsWith('/') || trimmed.startsWith('//')) return false;
    final path = Uri.tryParse(trimmed)?.path ?? '';
    if (path.isEmpty) return false;
    // Never restore ephemeral auth / OTP / password-reset routes.
    if (path == '/sign-in' ||
        path == '/register' ||
        path == '/forgot-password' ||
        path == '/reset-password' ||
        path == '/sign-in/verify' ||
        path.startsWith('/sign-in/')) {
      return false;
    }
    return true;
  }

  static void remember(String location) {
    if (!isRestorableRoute(location)) return;
    impl.saveSessionRoute(location);
  }

  static String? restore() {
    final saved = impl.readSessionRoute();
    if (saved == null || !isRestorableRoute(saved)) return null;
    return saved;
  }

  static void clear() => impl.clearSessionRoute();
}
