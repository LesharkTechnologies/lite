import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/app_providers.dart';
import 'core/preferences/app_preferences.dart';
import 'core/telemetry/crash_reporter.dart';
import 'core/utils/url_strategy.dart';
import 'features/system/system_screens.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  configurePathUrlStrategy();
  if (kIsWeb) {
    // Emit accessible DOM nodes on Flutter Web so search engines & screen readers
    // can index visible headings, links, and descriptions.
    SemanticsBinding.instance.ensureSemantics();
  }
  CrashReporter.install();
  runApp(const _BootstrapApp());
}

/// Loads preferences before the first themed frame, while showing a skeleton
/// instead of a blank or flashing default theme.
class _BootstrapApp extends StatefulWidget {
  const _BootstrapApp();

  @override
  State<_BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<_BootstrapApp> {
  late Future<AppPreferences> _preferences;

  @override
  void initState() {
    super.initState();
    _preferences = AppPreferences.load();
  }

  void _retry() {
    setState(() => _preferences = AppPreferences.load());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppPreferences>(
      future: _preferences,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _BootShell(child: const LaunchFallbackScreen());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return _BootShell(
            child: ErrorScreen(
              onRetry: _retry,
              footer: 'Your settings could not be loaded.',
            ),
          );
        }
        return ProviderScope(
          overrides: [appPreferencesProvider.overrideWithValue(snapshot.data!)],
          child: const IspiloApp(),
        );
      },
    );
  }
}

class _BootShell extends StatelessWidget {
  const _BootShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ispilo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: child,
    );
  }
}
