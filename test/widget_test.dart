import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ispilo_lite/app/app.dart';
import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/system/app_runtime_status.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/discovery/data/discovery_repository.dart';
import 'package:ispilo_lite/features/discovery/providers.dart';
import 'package:ispilo_lite/features/requests/providers.dart';
import 'package:ispilo_lite/features/quotations/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StaticRuntimeStatus extends AppRuntimeStatusController {
  @override
  AppRuntimeStatus build() => const AppRuntimeStatus(loaded: true);
}

void main() {
  testWidgets('signed-out launch opens registration instead of login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => false),
          sessionRoleProvider.overrideWith((ref) async => null),
        ],
        child: const IspiloApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('Create Account & Verify Phone'), findsOneWidget);
    expect(find.text('Log in'), findsNothing);
  });

  testWidgets('the shell renders and exposes the security foundation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          // The shell is auth-gated: seed a session so the router lands on
          // the home screen instead of redirecting to registration.
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => 'customer'),
          appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          featuredIspsProvider(null).overrideWith(
            (ref) async =>
                const IspDiscoverySnapshot(cards: [], isStale: false),
          ),
          allIspsProvider(null).overrideWith(
            (ref) async =>
                const IspDiscoverySnapshot(cards: [], isStale: false),
          ),
          allTechniciansProvider(null).overrideWith((ref) async => const []),
          customerRequestsProvider.overrideWith((ref) async => const []),
          quotationsProvider(null).overrideWith((ref) async => const []),
        ],
        child: const IspiloApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('Welcome to Ispilo'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byTooltip('Chats'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsOneWidget);
  });
}
