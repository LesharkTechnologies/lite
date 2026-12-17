import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/features/auth/login_screen.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/requests/new_request_screen.dart';
import 'package:ispilo_lite/features/discovery/marketplace_screen.dart';
import 'package:ispilo_lite/features/discovery/providers.dart';
import 'package:ispilo_lite/features/discovery/data/discovery_repository.dart';
import 'package:ispilo_lite/features/discovery/data/isp_card.dart';
import 'package:ispilo_lite/features/discovery/data/technician_card.dart';
import 'package:ispilo_lite/features/home/customer_home_screen.dart';
import 'package:ispilo_lite/features/requests/providers.dart';
import 'package:ispilo_lite/features/quotations/providers.dart';
import 'package:ispilo_lite/theme/app_theme.dart';

void main() {
  for (final kind in ['isp', 'technician']) {
    testWidgets('$kind directory never mixes other provider types', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await AppPreferences.load();
      var ispLoads = 0;
      var techLoads = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(preferences),
            allIspsProvider(null).overrideWith((ref) async {
              ispLoads++;
              return IspDiscoverySnapshot(
                cards: [
                  IspCard.fromJson({
                    'id': 'isp-test',
                    'display_name': 'Focused ISP',
                    'is_active': true,
                  }),
                ],
                isStale: false,
              );
            }),
            allTechniciansProvider(null).overrideWith((ref) async {
              techLoads++;
              return [
                TechnicianDirectoryCard.fromJson({
                  'id': 'tech-test',
                  'display_name': 'Focused Technician',
                }),
              ];
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: MarketplaceScreen(initialKind: kind),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(ispLoads, kind == 'isp' ? 1 : 0);
      expect(techLoads, kind == 'technician' ? 1 : 0);
      expect(
        find.text(kind == 'isp' ? 'Focused ISP' : 'Focused Technician'),
        findsOneWidget,
      );
      expect(
        find.text(kind == 'isp' ? 'Focused Technician' : 'Focused ISP'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('sample-style login has one form and no competing role tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Instant Passwordless Login'), findsNothing);
    expect(find.textContaining('SMS', findRichText: true), findsNothing);
    expect(
      find.textContaining('one-time code', findRichText: true),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('request wizard keeps its form visible above the bottom action', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await AppPreferences.load();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => 'customer'),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const NewRequestScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What do you need?'), findsOneWidget);
    final action = tester.getRect(
      find.widgetWithText(FilledButton, 'Continue'),
    );
    expect(action.height, lessThan(100));
    expect(action.top, greaterThan(600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('technicians cannot enter the customer request wizard', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => 'technician'),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const NewRequestScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Customer account required'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('isps can enter the request wizard', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await AppPreferences.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => 'isp'),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const NewRequestScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What do you need?'), findsOneWidget);
    expect(find.text('Customer account required'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'bottom navigation bar has Home, Explore, Profile and Quick Access has My Requests, Request Quote, Quotations',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await AppPreferences.load();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(preferences),
            hasSessionProvider.overrideWith((ref) async => true),
            sessionRoleProvider.overrideWith((ref) async => 'customer'),
            featuredIspsProvider(null).overrideWith(
              (ref) async =>
                  const IspDiscoverySnapshot(cards: [], isStale: false),
            ),
            technicianDirectoryProvider(null).overrideWith((ref) async => []),
            customerRequestsProvider.overrideWith((ref) async => const []),
            quotationsProvider(null).overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const CustomerHomeScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      // 1. Verify NavigationBar has exactly 3 destinations: Home, Explore, Profile
      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.destinations.length, 3);
      final labels = navBar.destinations
          .whereType<NavigationDestination>()
          .map((d) => d.label)
          .toList();
      expect(labels, ['Home', 'Explore', 'Profile']);

      // 2. Verify current customer quick actions
      expect(find.text('Request quote'), findsOneWidget);
      expect(find.text('Quotations'), findsOneWidget);
      expect(find.text('Compare plans'), findsOneWidget);

      // 3. Verify Explore and Profile are NOT in Quick Access (they are in bottom nav)
      expect(find.text('Find internet'), findsNothing);
      expect(find.text('Browse local ISPs'), findsNothing);
      expect(find.text('Technicians'), findsNothing);
    },
  );

  testWidgets('Customer explore page never shows open jobs', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await AppPreferences.load();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => 'customer'),
          featuredIspsProvider(null).overrideWith(
            (ref) async =>
                const IspDiscoverySnapshot(cards: [], isStale: false),
          ),
          allIspsProvider(null).overrideWith(
            (ref) async =>
                const IspDiscoverySnapshot(cards: [], isStale: false),
          ),
          technicianDirectoryProvider(null).overrideWith((ref) async => []),
          allTechniciansProvider(null).overrideWith((ref) async => []),
          customerRequestsProvider.overrideWith((ref) async => const []),
          quotationsProvider(null).overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const CustomerHomeScreen(initialDestination: 1),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    // Verify Open Jobs is NOT in the segmented switch
    expect(find.text('Open Jobs'), findsNothing);
    expect(find.text('Providers'), findsOneWidget);
    expect(find.text('Technicians'), findsOneWidget);
    expect(find.text('Search job ID, service, location...'), findsNothing);
  });
}
