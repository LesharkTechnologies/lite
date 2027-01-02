import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';

import '../core/utils/session_route_memory.dart';
import 'guest_browse_policy.dart';

/// Converts an incoming `https://ispilo.co.ke/...`, `https://lite.ispilo.co.ke/...`,
/// or `ispilo://...` URI into a safe local app route, or returns null if the
/// host/scheme is untrusted.
String? deepLinkUriToLocalRoute(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();

  String path;
  if (scheme == 'ispilo') {
    // Handles both `ispilo://rooms/join/abc` and `ispilo:///rooms/join/abc`.
    path = host.isNotEmpty ? '/$host${uri.path}' : uri.path;
  } else if (scheme == 'https' || scheme == 'http') {
    if (host != 'ispilo.co.ke' &&
        host != 'www.ispilo.co.ke' &&
        host != 'lite.ispilo.co.ke') {
      return null;
    }
    path = uri.path;
  } else {
    return null;
  }

  // Support hash URLs such as `https://ispilo.co.ke/#/rooms/join/abc`.
  if (uri.fragment.startsWith('/')) {
    return isSafeLocalAppLocation(uri.fragment) ? uri.fragment : null;
  }

  if (path.isEmpty) path = '/';
  final candidate = uri.hasQuery ? '$path?${uri.query}' : path;
  return isSafeLocalAppLocation(candidate) ? candidate : null;
}

/// Attaches a warm-start deep-link listener so tapping a link while the app is
/// backgrounded on Messages or any other screen immediately overrides it and
/// navigates to the target link (preserving `?next=` through auth when needed).
StreamSubscription<Uri>? attachWarmStartDeepLinkListener(GoRouter router) {
  if (kIsWeb) return null;
  final appLinks = AppLinks();
  return appLinks.uriLinkStream.listen((uri) {
    final target = deepLinkUriToLocalRoute(uri);
    if (target == null || target.isEmpty) return;
    SessionRouteMemory.clear();
    router.go(target);
  }, onError: (_) {});
}
