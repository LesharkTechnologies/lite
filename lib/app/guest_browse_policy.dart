/// Shared route policy for unauthenticated (guest) browsing.
///
/// Guest visitors can read public directories, profiles, social content,
/// Stack Q&A, Mall, briefings, and app settings. Account, write, chat, cart,
/// billing, admin, and request-creation routes stay behind sign-in.
library;

const Set<String> _authPaths = {
  '/sign-in',
  '/register',
  '/verify-phone',
  '/forgot-password',
  '/reset-password',
  '/sign-in/verify',
};

/// Whether [path] is an authentication flow route that signed-in users should
/// be redirected away from.
bool isAuthAppPath(String path) =>
    _authPaths.contains(path) || path.startsWith('/sign-in/');

/// Whether [rawLocation] is a safe local app location (no scheme, host,
/// protocol-relative prefix, or user-info).
bool isSafeLocalAppLocation(String? rawLocation) {
  final raw = rawLocation?.trim() ?? '';
  if (raw.isEmpty || !raw.startsWith('/') || raw.startsWith('//')) {
    return false;
  }
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      uri.host.isNotEmpty ||
      uri.userInfo.isNotEmpty) {
    return false;
  }
  return true;
}

bool _isStackReadOnlyPath(String loc) {
  if (loc == '/stack' ||
      loc == '/stack/home' ||
      loc == '/stack/search' ||
      loc == '/stack/categories' ||
      loc.startsWith('/stack/categories/') ||
      loc.startsWith('/stack/profile/')) {
    return true;
  }
  if (loc.startsWith('/stack/questions/')) {
    final tail = loc.substring('/stack/questions/'.length);
    if (tail.isEmpty) return false;
    if (tail == 'ask') return false;
    if (tail.endsWith('/answer') ||
        tail.endsWith('/edit') ||
        tail.endsWith('/history')) {
      return false;
    }
    return true;
  }
  // `/stack/:id` is the legacy canonical question-detail alias. Private and
  // write routes stay behind sign-in.
  return loc.startsWith('/stack/') &&
      loc != '/stack/admin' &&
      !loc.startsWith('/stack/admin/') &&
      loc != '/stack/settings' &&
      loc != '/stack/hidden';
}

/// Public, read-only browsing routes available without an account.
bool isGuestBrowsePath(String rawLocation) {
  if (!isSafeLocalAppLocation(rawLocation)) return false;
  final uri = Uri.parse(rawLocation.trim());
  final loc = uri.path.isEmpty ? '/' : uri.path;
  if (loc == '/') return true;
  if (loc == '/marketplace' ||
      loc == '/mall' ||
      loc.startsWith('/mall/listing/') ||
      loc.startsWith('/mall/product/') ||
      loc.startsWith('/mall/shop/') ||
      loc.startsWith('/products/') ||
      loc.startsWith('/listings/') ||
      loc.startsWith('/shops/') ||
      loc == '/compare-plans' ||
      loc == '/area-check' ||
      loc == '/search' ||
      loc == '/speed-test' ||
      loc == '/market-summary' ||
      loc == '/briefings' ||
      loc.startsWith('/briefings/') ||
      loc == '/content' ||
      loc.startsWith('/content/') ||
      loc == '/app-updates' ||
      loc == '/settings' ||
      loc == '/social' ||
      loc == '/social/search' ||
      loc.startsWith('/social/posts/') ||
      loc.startsWith('/social/user/') ||
      loc.startsWith('/u/') ||
      loc.startsWith('/providers/') ||
      loc.startsWith('/isps/') ||
      loc.startsWith('/technicians/') ||
      loc.startsWith('/tech/') ||
      loc.startsWith('/quotation/') ||
      loc.startsWith('/public/quotations/') ||
      loc == '/rooms/discover' ||
      loc.startsWith('/rooms/join/') ||
      (loc.startsWith('/jobs/') && !loc.endsWith('/chat'))) {
    return true;
  }
  return loc.startsWith('/stack') && _isStackReadOnlyPath(loc);
}

/// Sanitizes a `next` destination for an authenticated redirect. Rejects
/// external URLs and auth screens to prevent redirect loops.
String? safePostAuthDestination(String? rawLocation) {
  if (!isSafeLocalAppLocation(rawLocation)) return null;
  final uri = Uri.tryParse(rawLocation!.trim());
  if (uri == null) return null;
  final path = uri.path.isEmpty ? '/' : uri.path;
  if (isAuthAppPath(path)) return null;
  return rawLocation.trim();
}

/// Returns the public route a guest may continue to after choosing a `next`
/// location, or `null` when that target requires an account.
String? safeGuestBrowseDestination(String? rawLocation) {
  final safe = safePostAuthDestination(rawLocation);
  if (safe == null) return null;
  return isGuestBrowsePath(safe) ? safe : null;
}
