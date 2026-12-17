String? _ramRoute;

void saveSessionRoute(String location) {
  _ramRoute = location;
}

String? readSessionRoute() => _ramRoute;

void clearSessionRoute() {
  _ramRoute = null;
}
