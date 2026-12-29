import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ispilo_lite/app/app.dart';
import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/system/app_runtime_status.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/briefings/data/briefing_repository.dart';
import 'package:ispilo_lite/features/chat/data/job_chat_repository.dart';
import 'package:ispilo_lite/features/chat/providers.dart';
import 'package:ispilo_lite/features/discovery/data/discovery_repository.dart';
import 'package:ispilo_lite/features/discovery/providers.dart';
import 'package:ispilo_lite/features/home/widgets/home_discovery_sections.dart';
import 'package:ispilo_lite/features/mall/providers.dart';
import 'package:ispilo_lite/features/notifications/providers.dart';
import 'package:ispilo_lite/features/profile/data/profile_repository.dart';
import 'package:ispilo_lite/features/profile/providers.dart';
import 'package:ispilo_lite/features/requests/providers.dart';
import 'package:ispilo_lite/features/quotations/providers.dart';
import 'package:ispilo_lite/features/social/data/social_repository.dart';
import 'package:ispilo_lite/features/social/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StaticRuntimeStatus extends AppRuntimeStatusController {
  @override
  AppRuntimeStatus build() => const AppRuntimeStatus(loaded: true);
}

class _EmptySocialRepository extends SocialRepository {
  _EmptySocialRepository() : super(Dio());

  @override
  Future<SocialFeedPage?> cachedFeed({String tab = 'for_you'}) async => null;

  @override
  Future<SocialFeedPage> feed({
    String tab = 'for_you',
    String? cursor,
    String? tag,
  }) async => const SocialFeedPage(items: [], nextCursor: '');
}

List<Override> _sharedHomeOverrides(AppPreferences preferences) => [
  appPreferencesProvider.overrideWithValue(preferences),
  appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
  featuredIspsProvider(null).overrideWith(
    (ref) async => const IspDiscoverySnapshot(cards: [], isStale: false),
  ),
  allIspsProvider(null).overrideWith(
    (ref) async => const IspDiscoverySnapshot(cards: [], isStale: false),
  ),
  allTechniciansProvider(null).overrideWith((ref) async => const []),
  publicBriefingsProvider('')
      .overrideWith((ref) async => const <IspBriefing>[]),
  homeStackQuestionsProvider.overrideWith(
    (ref) async => const <HomeStackQuestion>[],
  ),
  socialRepositoryProvider.overrideWithValue(_EmptySocialRepository()),
  mallEnabledProvider.overrideWithValue(false),
];

void main() {
  testWidgets('signed-out launch opens read-only guest home browsing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._sharedHomeOverrides(preferences),
          hasSessionProvider.overrideWith((ref) async => false),
          sessionRoleProvider.overrideWith((ref) async => null),
        ],
        child: const IspiloApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('Welcome to Ispilo'), findsOneWidget);
    expect(find.text('You are browsing as a guest'), findsOneWidget);
    expect(find.text('Keep browsing as a guest'), findsOneWidget);
    expect(find.text('Create Account & Verify Phone'), findsNothing);
  });

  testWidgets('the shell renders and exposes the security foundation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._sharedHomeOverrides(preferences),
          // Seed a session so the shell lands on the signed-in home.
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => 'customer'),
          currentProfileProvider.overrideWith(
            (ref) async => const CurrentProfile(
              userId: 'customer-1',
              name: 'Test Customer',
              username: 'testcustomer',
              role: 'customer',
              maskedPhone: '',
              email: '',
              avatarUrl: '',
            ),
          ),
          unreadNotificationCountProvider.overrideWith((ref) async => 0),
          chatConversationsProvider('')
              .overrideWith((ref) async => const <ChatConversation>[]),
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
