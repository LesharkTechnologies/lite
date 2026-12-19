import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/requests/data/job_request_repository.dart';
import 'package:ispilo_lite/features/requests/new_request_screen.dart';
import 'package:ispilo_lite/features/requests/providers.dart';
import 'package:ispilo_lite/theme/app_theme.dart';

class _FakeJobRequestRepository implements JobRequestRepository {
  Map<String, dynamic>? lastCreateData;

  @override
  Future<CustomerRequestPassStatus> fetchRequestPassStatus() async =>
      const CustomerRequestPassStatus();

  @override
  Future<String> payWeeklyRequestPass(String phone) async =>
      'M-Pesa prompt sent for KES 50 weekly confirmation pass.';

  @override
  Future<CreatedJobRequest> create({
    required String county,
    required String town,
    required String serviceType,
    required String mode,
    required String idempotencyKey,
    String? village,
    String? building,
    String? landmark,
    double? latitude,
    double? longitude,
    String? targetIspId,
    String? description,
    double? budget,
    int? speedMbps,
    List<String> photoUrls = const [],
  }) async {
    lastCreateData = {
      'county': county,
      'town': town,
      'serviceType': serviceType,
      'mode': mode,
      'village': village,
      'description': description,
      'budget': budget,
      'speedMbps': speedMbps,
      'photoUrls': photoUrls,
    };
    return const CreatedJobRequest(id: 'job-dynamic-1', status: 'open');
  }

  @override
  Future<CreatedJobRequest> createInstallation({
    required String county,
    required String town,
    required String serviceType,
    required String idempotencyKey,
    String? village,
    String? building,
    String? landmark,
    double? latitude,
    double? longitude,
    String? targetIspId,
    String? description,
    double? budget,
    int? speedMbps,
    List<String> photoUrls = const [],
  }) async {
    lastCreateData = {
      'installation': true,
      'county': county,
      'town': town,
      'serviceType': serviceType,
      'description': description,
    };
    return const CreatedJobRequest(id: 'job-inst-1', status: 'open');
  }

  @override
  Future<CreatedJobRequest> createTechnicianRequest({
    required String technicianId,
    required String county,
    required String town,
    required String serviceType,
    required String idempotencyKey,
    String? description,
    String? building,
    String? landmark,
    double? latitude,
    double? longitude,
    double? budget,
    List<String> photoUrls = const [],
  }) async {
    lastCreateData = {
      'technician': true,
      'technicianId': technicianId,
      'serviceType': serviceType,
      'description': description,
    };
    return const CreatedJobRequest(id: 'job-tech-1', status: 'open');
  }
}

void main() {
  testWidgets(
    'dynamic service request form requires subtype before proceeding',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await AppPreferences.load();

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

      // Verify header and Step 0
      expect(find.text('What do you need?'), findsOneWidget);
      expect(find.text('Service type'), findsOneWidget);
      expect(find.text('Internet installation'), findsWidgets);
      expect(find.text('Wi-Fi setup'), findsOneWidget);
      expect(find.text('CCTV installation'), findsOneWidget);

      // Subtype prompt for initial service (internet_installation)
      expect(find.text('What type of internet installation?'), findsOneWidget);
      expect(find.text('Home internet'), findsOneWidget);
      expect(find.text('Business internet'), findsOneWidget);

      // Attempting to proceed without selecting subtype
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      // SnackBar should appear requiring subtype selection and stay on step 0
      expect(find.text('Select a service subtype'), findsOneWidget);
      expect(find.text('What do you need?'), findsOneWidget);
    },
  );

  testWidgets(
    'selecting subtype displays dynamic fields and allows navigating steps',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({'discovery.county': 'Machakos'});
      final preferences = await AppPreferences.load();
      final fakeRepo = _FakeJobRequestRepository();

      final router = GoRouter(
        initialLocation: '/requests/new',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Text('Home screen')),
          ),
          GoRoute(
            path: '/requests/new',
            builder: (context, state) => const NewRequestScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(preferences),
            hasSessionProvider.overrideWith((ref) async => true),
            sessionRoleProvider.overrideWith((ref) async => 'customer'),
            jobRequestRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Select subtype: Home internet
      await tester.ensureVisible(find.text('Home internet'));
      await tester.tap(find.text('Home internet'));
      await tester.pumpAndSettle();

      // "Service details" heading should now appear
      expect(find.text('Service details'), findsOneWidget);
      expect(find.text('Preferred speed (optional)'), findsOneWidget);
      expect(find.text('20 Mbps'), findsOneWidget);

      // Pick 20 Mbps speed
      await tester.ensureVisible(find.text('20 Mbps'));
      await tester.tap(find.text('20 Mbps'));
      await tester.pumpAndSettle();

      // Advance to Step 1 (Where)
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Where do you need it?'), findsOneWidget);

      // Fill Town
      final townField = find.widgetWithText(TextFormField, 'Town or area');
      await tester.ensureVisible(townField);
      await tester.enterText(townField, 'Kathemboni');
      await tester.pumpAndSettle();

      // Advance to Step 2 (Responses)
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(find.text('How should providers respond?'), findsOneWidget);
      expect(find.text('Subtype: Home internet'), findsOneWidget);
      expect(find.text('Preferred speed: 20 Mbps'), findsWidgets);

      // The button on response page must say "Submit request"
      final submitButton = find.widgetWithText(FilledButton, 'Submit request');
      expect(submitButton, findsOneWidget);

      // Submit request
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      // Navigates to home and displays the success SnackBar
      expect(find.text('Home screen'), findsOneWidget);
      expect(
        find.text('Your request have been submited successfully'),
        findsOneWidget,
      );

      // Verify structured repository payload
      expect(fakeRepo.lastCreateData, isNotNull);
      expect(fakeRepo.lastCreateData!['serviceType'], 'Internet installation');
      expect(fakeRepo.lastCreateData!['speedMbps'], 20);
      expect(
        fakeRepo.lastCreateData!['description'],
        contains('Subtype: Home internet'),
      );
    },
  );

  testWidgets(
    'switching service to CCTV installation updates dynamic subtypes and schema',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({'discovery.county': 'Nairobi'});
      final preferences = await AppPreferences.load();
      final fakeRepo = _FakeJobRequestRepository();

      final router = GoRouter(
        initialLocation: '/requests/new',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Text('Home screen')),
          ),
          GoRoute(
            path: '/requests/new',
            builder: (context, state) => const NewRequestScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(preferences),
            hasSessionProvider.overrideWith((ref) async => true),
            sessionRoleProvider.overrideWith((ref) async => 'customer'),
            jobRequestRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Select CCTV installation
      await tester.ensureVisible(find.text('CCTV installation'));
      await tester.tap(find.text('CCTV installation'));
      await tester.pumpAndSettle();

      // Subtypes for CCTV installation
      expect(find.text('What type of cctv installation?'), findsOneWidget);
      expect(find.text('New CCTV installation'), findsOneWidget);
      expect(find.text('Additional camera installation'), findsOneWidget);

      // Pick subtype
      await tester.ensureVisible(find.text('New CCTV installation'));
      await tester.tap(find.text('New CCTV installation'));
      await tester.pumpAndSettle();

      // Verify dynamic CCTV fields are displayed
      expect(find.text('Service details'), findsOneWidget);
      expect(find.text('Number of cameras (optional)'), findsOneWidget);
      expect(find.text('Camera type (optional)'), findsOneWidget);
      expect(find.text('Installation environment (optional)'), findsOneWidget);
      expect(find.text('Installation details (optional)'), findsOneWidget);

      // Enter number of cameras
      final camerasField = find.widgetWithText(
        TextFormField,
        'Number of cameras (optional)',
      );
      await tester.ensureVisible(camerasField);
      await tester.enterText(camerasField, '4');
      await tester.pumpAndSettle();

      // Advance to Step 1 (Where)
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Where do you need it?'), findsOneWidget);

      // Fill Town
      final townField = find.widgetWithText(TextFormField, 'Town or area');
      await tester.ensureVisible(townField);
      await tester.enterText(townField, 'Westlands');
      await tester.pumpAndSettle();

      // Advance to Step 2 (Responses)
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(find.text('How should providers respond?'), findsOneWidget);
      expect(find.text('Subtype: New CCTV installation'), findsOneWidget);

      // Submit request
      final submitButton = find.widgetWithText(FilledButton, 'Submit request');
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(find.text('Home screen'), findsOneWidget);
      expect(
        find.text('Your request have been submited successfully'),
        findsOneWidget,
      );

      expect(fakeRepo.lastCreateData, isNotNull);
      expect(fakeRepo.lastCreateData!['serviceType'], 'CCTV installation');
      expect(
        fakeRepo.lastCreateData!['description'],
        contains('Subtype: New CCTV installation'),
      );
      expect(
        fakeRepo.lastCreateData!['description'],
        contains('Number of cameras: 4'),
      );
    },
  );
}
