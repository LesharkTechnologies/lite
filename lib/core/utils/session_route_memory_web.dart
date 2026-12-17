// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

const _kSessionRouteKey = 'ispilo_session_last_route_v1';

void saveSessionRoute(String location) {
  try {
    html.window.sessionStorage[_kSessionRouteKey] = location;
  } catch (_) {}
}

String? readSessionRoute() {
  try {
    final value = html.window.sessionStorage[_kSessionRouteKey]?.trim();
    return (value == null || value.isEmpty) ? null : value;
  } catch (_) {
    return null;
  }
}

void clearSessionRoute() {
  try {
    html.window.sessionStorage.remove(_kSessionRouteKey);
  } catch (_) {}
}
