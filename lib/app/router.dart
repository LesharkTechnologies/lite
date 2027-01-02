import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_screens.dart';
import '../features/auth/change_password_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/verify_phone_screen.dart';
import '../features/isp/isp_workspace_screen.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/auth/providers.dart';
import '../features/home/customer_home_screen.dart';
import '../features/discovery/area_check_screen.dart';
import '../features/discovery/compare_plans_screen.dart';
import '../features/discovery/isp_detail_screen.dart';
import '../features/discovery/marketplace_screen.dart';
import '../features/discovery/public_profile_resolver_screen.dart';
import '../features/mall/mall_admin_console_screen.dart';
import '../features/mall/mall_product_detail_screen.dart';
import '../features/mall/mall_shell_screen.dart';
import '../features/mall/mall_shop_storefront_screen.dart';
import '../features/discovery/technician_detail_screen.dart';
import '../features/discovery/data/isp_card.dart';
import '../features/discovery/data/technician_card.dart';
import '../features/settings/app_updates_screen.dart';
import '../features/settings/admin_content_screen.dart';
import '../features/settings/content_page_screen.dart';
import '../features/settings/secure_preview_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/requests/data/job_request_repository.dart';
import '../features/requests/data/customer_requests_repository.dart';
import '../features/requests/installations_screen.dart';
import '../features/requests/new_request_screen.dart';
import '../features/requests/request_detail_screen.dart';
import '../features/requests/requests_tab.dart';
import '../features/technician/technician_workspace_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/jobs/job_detail_screen.dart';
import '../features/jobs/data/job_detail_repository.dart';
import '../features/chat/job_chat_screen.dart';
import '../features/chat/chat_list_screen.dart';
import '../features/chat_rooms/chat_rooms_screen.dart';
import '../features/chat_rooms/create_chat_room_screen.dart';
import '../features/chat_rooms/chat_room_conversation_screen.dart';
import '../features/chat_rooms/chat_room_info_screen.dart';
import '../features/chat_rooms/chat_room_invite_preview_screen.dart';
import '../features/quotations/data/quotation_repository.dart';
import '../features/quotations/pdf_preview_screen.dart';
import '../features/quotations/quotation_screens.dart';
import '../features/quotations/create_quotation_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile/identity_upload_screen.dart';
import '../features/referrals/referrals_screen.dart';
import '../features/search/universal_search_screen.dart';
import '../features/admin/admin_console_screen.dart';
import '../features/admin/widgets/admin_security_gate.dart';
import '../features/support/support_report_screen.dart';
import '../features/support/admin_support_reports_screen.dart';
import '../features/support_issues/support_chat_screen.dart';
import '../features/billing/billing_screens.dart';
import '../features/billing/billing_portal_screens.dart';
import '../features/operations/business_tax_screen.dart';
import '../features/operations/isp_operations_screen.dart';
import '../features/operations/technician_operations_screen.dart';
import '../features/social/saved_and_following_screen.dart';
import '../features/social/social_feed_screen.dart';
import '../features/social/data/social_repository.dart';
import '../features/social/social_chat_screen.dart';
import '../features/social/social_user_search_screen.dart';
import '../features/admin/social_reports_screen.dart';
import '../features/speed_test/speed_test_screen.dart';
import '../features/market_summary/market_summary_screen.dart';
import '../features/subscriptions/subscriptions_screen.dart';
import '../features/support_issues/support_issues_screen.dart';
import '../features/briefings/briefings_screens.dart';
import '../features/stack/stack_admin_screen.dart';
import '../features/stack/stack_screen.dart';
import '../features/stack/stack_history_screen.dart';
import '../features/stack/stack_hidden_screen.dart';
import '../core/security/secure_screen.dart';
import '../core/utils/session_route_memory.dart';
import 'app_providers.dart';
import 'deep_link_listener.dart';
import 'guest_browse_policy.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen<int>(sessionRevisionProvider, (_, _) {
    refresh.value++;
  });
  ref.listen(hasSessionProvider, (prev, next) {
    if (prev?.asData?.value == true && next.asData?.value == false) {
      SessionRouteMemory.clear();
      ref.read(guestBrowseApprovedProvider.notifier).reset();
    }
    if (!next.isLoading && next.hasValue) {
      refresh.value++;
    }
  });
  final restoredRoute = SessionRouteMemory.restore();
  final router = GoRouter(
    restorationScopeId: 'ispilo_router',
    initialLocation: restoredRoute ?? '/register',
    overridePlatformDefaultLocation: false,
    refreshListenable: refresh,
    redirect: (context, state) async {
      final loc = state.uri.path;
      final isAuthPath = isAuthAppPath(loc);
      final isPublicBrowsePath = isGuestBrowsePath(loc);
      final queryNext = safePostAuthDestination(
        state.uri.queryParameters['next'],
      );
      if (isAuthPath && queryNext != null) {
        ref
            .read(authContinuationProvider.notifier)
            .rememberAfterSignIn(queryNext);
      }

      // Read directly from the serialized session coordinator so redirects
      // never race with or get cancelled by FutureProvider invalidations.
      final tokens = (await ref
              .read(authSessionCoordinatorProvider)
              .snapshot())
          .tokens;
      final hasSession = tokens?.hasAccessToken ?? false;
      final rawRole = tokens?.role?.trim().toLowerCase();
      final role = (rawRole == null || rawRole.isEmpty) ? null : rawRole;
      if (!hasSession &&
          loc == '/' &&
          !ref.read(guestBrowseApprovedProvider)) {
        return '/register';
      }
      if (!hasSession && !isAuthPath && !isPublicBrowsePath) {
        final target = state.uri.toString();
        if (target.isNotEmpty && target != '/') {
          ref
              .read(authContinuationProvider.notifier)
              .rememberAfterSignIn(target);
          return '/sign-in?next=${Uri.encodeQueryComponent(target)}';
        }
        return '/sign-in';
      }
      if (hasSession && isAuthPath) {
        final remembered = safePostAuthDestination(
          ref.read(authContinuationProvider.notifier).takeOrNull(),
        );
        final next = queryNext ?? remembered;
        if (next != null) return next;
        if (role == 'admin') return '/admin';
        if (role == 'technician') return '/technician';
        if (role == 'isp') return '/isp';
        return '/';
      }
      if (hasSession) {
        if (loc.startsWith('/admin') && role != 'admin') return '/';
        if (loc == '/') {
          if (role == 'admin') return '/admin';
          if (role == 'technician') return '/technician';
          if (role == 'isp') return '/isp';
        }
        if (loc == '/technician' && role != 'technician') return '/';
        if (loc == '/isp' && role != 'isp') return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) {
          final destination = state.uri.queryParameters['tab'] == 'requests'
              ? 3
              : 0;
          return CustomerHomeScreen(
            key: ValueKey('home-destination-$destination'),
            initialDestination: destination,
          );
        },
      ),
      GoRoute(
        path: '/stack',
        builder: (context, state) =>
            IspiloStackScreen(initialTag: state.uri.queryParameters['tag']),
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) =>
            UniversalSearchScreen(initialQuery: state.uri.queryParameters['q']),
      ),
      GoRoute(
        path: '/referrals',
        builder: (context, state) => const ReferralsScreen(),
      ),
      GoRoute(
        path: '/social',
        builder: (context, state) => SocialFeedScreen(
          initialPostId: state.uri.queryParameters['post_id'],
        ),
      ),
      GoRoute(
        path: '/social/create',
        builder: (context, state) => const SocialCreatePostScreen(),
      ),
      GoRoute(
        path: '/social/posts/:postId',
        builder: (context, state) {
          final post = state.extra;
          if (post is SocialPost) return SocialPostDetailScreen(post: post);
          return SocialFeedScreen(
            initialPostId: state.pathParameters['postId'],
          );
        },
      ),
      GoRoute(
        path: '/social/chat/:userId',
        builder: (context, state) => SocialChatScreen(
          recipientId: state.pathParameters['userId']!,
          recipientName: state.uri.queryParameters['name'] ?? 'ISPilo user',
          recipientAvatar: state.uri.queryParameters['avatar'] ?? '',
          initialRequestContact:
              state.uri.queryParameters['request_contact'] == '1',
          initialMessage: state.uri.queryParameters['initial_msg'],
        ),
      ),
      GoRoute(
        path: '/rooms',
        builder: (context, state) => ChatRoomsScreen(
          initialQuery: state.uri.queryParameters['q'] ?? '',
        ),
      ),
      GoRoute(
        path: '/rooms/create',
        builder: (context, state) => const CreateChatRoomScreen(),
      ),
      GoRoute(
        path: '/rooms/join/:token',
        builder: (context, state) => ChatRoomInvitePreviewScreen(
          token: state.pathParameters['token']!,
        ),
      ),
      GoRoute(
        path: '/rooms/:roomId/info',
        builder: (context, state) => ChatRoomInfoScreen(
          roomId: state.pathParameters['roomId']!,
        ),
      ),
      GoRoute(
        path: '/rooms/:roomId',
        builder: (context, state) => ChatRoomConversationScreen(
          roomId: state.pathParameters['roomId']!,
        ),
      ),
      GoRoute(
        path: '/social/search',
        builder: (context, state) => const SocialUserSearchScreen(),
      ),
      GoRoute(path: '/social/users', redirect: (_, _) => '/social/search'),
      GoRoute(
        path: '/social/user/:userId',
        builder: (context, state) => SocialUserProfileScreen(
          userId: state.pathParameters['userId']!,
          name: state.uri.queryParameters['name'] ?? 'ISPilo user',
          role: state.uri.queryParameters['role'] ?? 'member',
          avatarUrl: state.uri.queryParameters['avatar'] ?? '',
        ),
      ),
      GoRoute(
        path: '/social/admin/reports',
        builder: (context, state) => const _AdminAccessGate(
          protectScreen: false,
          child: SocialReportsScreen(),
        ),
      ),
      GoRoute(
        path: '/stack/admin/moderation',
        builder: (context, state) => const _AdminAccessGate(
          protectScreen: false,
          child: StackAdminScreen(),
        ),
      ),
      GoRoute(
        path: '/stack/home',
        builder: (context, state) =>
            IspiloStackScreen(initialTag: state.uri.queryParameters['tag']),
      ),
      GoRoute(
        path: '/stack/search',
        builder: (context, state) =>
            IspiloStackScreen(initialTag: state.uri.queryParameters['tag']),
      ),
      GoRoute(
        path: '/stack/categories',
        builder: (context, state) => const IspiloStackScreen(),
      ),
      GoRoute(
        path: '/stack/categories/:categoryId',
        builder: (context, state) => StackCategoryScreen(
          categoryID: state.pathParameters['categoryId']!,
        ),
      ),
      GoRoute(
        path: '/stack/profile/:userId',
        builder: (context, state) =>
            StackContributorScreen(userID: state.pathParameters['userId']!),
      ),
      GoRoute(
        path: '/stack/settings',
        builder: (context, state) => const StackSettingsScreen(),
      ),
      GoRoute(
        path: '/stack/hidden',
        builder: (context, state) => const StackHiddenScreen(),
      ),
      GoRoute(
        path: '/stack/questions/ask',
        builder: (context, state) => const StackComposerScreen(),
      ),
      GoRoute(
        path: '/stack/questions/:questionId',
        builder: (context, state) => StackQuestionDetailScreen(
          questionID: state.pathParameters['questionId']!,
        ),
      ),
      GoRoute(
        path: '/stack/questions/:questionId/answers/:answerId',
        builder: (context, state) => StackQuestionDetailScreen(
          questionID: state.pathParameters['questionId']!,
          answerID: state.pathParameters['answerId']!,
        ),
      ),
      GoRoute(
        path: '/stack/questions/:questionId/answer',
        builder: (context, state) => StackComposerScreen(
          questionID: state.pathParameters['questionId']!,
          answering: true,
        ),
      ),
      GoRoute(
        path: '/stack/questions/:questionId/edit',
        builder: (context, state) => StackComposerScreen(
          questionID: state.pathParameters['questionId']!,
          initial: state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null,
        ),
      ),
      GoRoute(
        path: '/stack/questions/:questionId/answers/:answerId/edit',
        builder: (context, state) => StackComposerScreen(
          questionID: state.pathParameters['questionId']!,
          answerID: state.pathParameters['answerId']!,
          initial: state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null,
        ),
      ),
      GoRoute(
        path: '/stack/questions/:questionId/history',
        builder: (context, state) {
          final extra = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : const <String, dynamic>{};
          final questionID = state.pathParameters['questionId']!;
          return StackHistoryScreen(
            id: questionID,
            questionID: questionID,
            canRestore: extra['can_restore'] == true,
            currentRevision: (extra['current_revision'] as num?)?.toInt(),
          );
        },
      ),
      GoRoute(
        path: '/stack/questions/:questionId/answers/:answerId/history',
        builder: (context, state) {
          final extra = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : const <String, dynamic>{};
          return StackHistoryScreen(
            id: state.pathParameters['answerId']!,
            questionID: state.pathParameters['questionId']!,
            answer: true,
            canRestore: extra['can_restore'] == true,
            currentRevision: (extra['current_revision'] as num?)?.toInt(),
          );
        },
      ),
      GoRoute(
        path: '/stack/:id',
        builder: (context, state) =>
            StackQuestionDetailScreen(questionID: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/requests',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('My Requests')),
          body: const RequestsTab(),
        ),
      ),
      GoRoute(
        path: '/marketplace',
        builder: (context, state) {
          final kind = state.uri.queryParameters['kind'];
          return MarketplaceScreen(initialKind: kind ?? 'isp');
        },
      ),
      GoRoute(
        path: '/mall/admin',
        builder: (context, state) => const MallAdminConsoleScreen(),
      ),
      GoRoute(
        path: '/mall',
        builder: (context, state) => const MallShellScreen(),
      ),
      GoRoute(
        path: '/mall/listing/:id',
        builder: (context, state) => MallProductDetailScreen.byId(
          listingId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/mall/product/:id',
        builder: (context, state) => MallProductDetailScreen.byId(
          listingId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/products/:id',
        builder: (context, state) => MallProductDetailScreen.byId(
          listingId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/listings/:id',
        builder: (context, state) => MallProductDetailScreen.byId(
          listingId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/mall/shop/:slug',
        builder: (context, state) => MallShopStorefrontScreen(
          shopSlug: state.pathParameters['slug']!,
          shopName: state.uri.queryParameters['name'] ?? '',
        ),
      ),
      GoRoute(
        path: '/shops/:slug',
        builder: (context, state) => MallShopStorefrontScreen(
          shopSlug: state.pathParameters['slug']!,
          shopName: state.uri.queryParameters['name'] ?? '',
        ),
      ),
      GoRoute(
        path: '/u/:slug',
        builder: (context, state) => PublicProfileResolverScreen(
          slug: state.pathParameters['slug']!,
        ),
      ),
      GoRoute(
        path: '/compare-plans',
        builder: (context, state) {
          return ComparePlansScreen(
            county: state.uri.queryParameters['county'],
            ispId: state.uri.queryParameters['isp_id'],
            seedPackageId: state.uri.queryParameters['package_id'],
          );
        },
      ),
      GoRoute(
        path: '/area-check',
        builder: (context, state) => const AreaCheckScreen(),
      ),
      GoRoute(
        path: '/providers/:id',
        builder: (context, state) {
          final extra = state.extra;
          return IspDetailScreen(
            ispId: state.pathParameters['id']!,
            initialCard: extra is IspCard ? extra : null,
          );
        },
      ),
      GoRoute(
        path: '/isps/:id',
        builder: (context, state) {
          final extra = state.extra;
          return IspDetailScreen(
            ispId: state.pathParameters['id']!,
            initialCard: extra is IspCard ? extra : null,
          );
        },
      ),
      GoRoute(
        path: '/technicians/:id',
        builder: (context, state) {
          final extra = state.extra;
          return TechnicianDetailScreen(
            technicianId: state.pathParameters['id']!,
            initialCard: extra is TechnicianDirectoryCard ? extra : null,
          );
        },
      ),
      GoRoute(
        path: '/tech/:id',
        builder: (context, state) {
          final extra = state.extra;
          return TechnicianDetailScreen(
            technicianId: state.pathParameters['id']!,
            initialCard: extra is TechnicianDirectoryCard ? extra : null,
          );
        },
      ),
      GoRoute(
        path: '/billing-systems',
        builder: (context, state) => const BillingSystemsScreen(),
      ),
      GoRoute(
        path: '/billing-systems/new',
        builder: (context, state) => const ManageBillingSystemScreen(),
      ),
      GoRoute(
        path: '/billing-systems/:id/edit',
        builder: (context, state) =>
            ManageBillingSystemScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/billing-systems/:id',
        builder: (context, state) =>
            BillingSystemScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/provider-portal',
        builder: (context, state) => const ProviderPortalScreen(),
      ),
      GoRoute(
        path: '/billing-claims',
        builder: (context, state) => const BillingClaimsScreen(),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) =>
            const _AdminAccessGate(child: AdminConsoleScreen()),
      ),
      GoRoute(
        path: '/admin/support-reports',
        builder: (context, state) =>
            const _AdminAccessGate(child: AdminSupportReportsScreen()),
      ),
      GoRoute(
        path: '/support/reports',
        builder: (context, state) =>
            const SupportReportScreen(initialType: 'bug'),
      ),
      GoRoute(
        path: '/support/report/:type',
        builder: (context, state) => SupportReportScreen(
          initialType:
              const {
                'bug',
                'fraud',
                'feature',
              }.contains(state.pathParameters['type'])
              ? state.pathParameters['type']!
              : 'bug',
          targetUserId: state.uri.queryParameters['target_user_id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/admin/billing',
        builder: (context, state) =>
            const _AdminAccessGate(child: AdminBillingScreen()),
      ),
      GoRoute(
        path: '/requests/new',
        builder: (context, state) {
          final rawIspId = state.uri.queryParameters['isp_id'];
          final safeIspId =
              rawIspId != null &&
                  RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(rawIspId)
              ? rawIspId
              : null;
          final rawTechnicianId = state.uri.queryParameters['tech_id'];
          final safeTechnicianId =
              rawTechnicianId != null &&
                  RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(rawTechnicianId)
              ? rawTechnicianId
              : null;
          return NewRequestScreen(
            targetIspId: safeIspId,
            targetTechnicianId: safeTechnicianId,
          );
        },
      ),
      GoRoute(
        path: '/installations/new',
        builder: (context, state) {
          final rawIspId = state.uri.queryParameters['isp_id'];
          final safeIspId =
              rawIspId != null &&
                  RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(rawIspId)
              ? rawIspId
              : null;
          return NewRequestScreen(targetIspId: safeIspId, installation: true);
        },
      ),
      GoRoute(
        path: '/requests/sent',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is! CreatedJobRequest) return const CustomerHomeScreen();
          return RequestSentScreen(request: extra);
        },
      ),
      GoRoute(
        path: '/my/installations',
        builder: (context, state) => const MyInstallationsScreen(),
      ),
      GoRoute(
        path: '/requests/:id',
        builder: (context, state) {
          final extra = state.extra;
          return RequestDetailScreen(
            requestId: state.pathParameters['id']!,
            initialRequest: extra is CustomerJobRequest ? extra : null,
          );
        },
      ),
      GoRoute(
        path: '/jobs/:id',
        builder: (context, state) {
          final extra = state.extra;
          final initial = extra is Map
              ? JobDetail.fromSummary(Map<String, dynamic>.from(extra))
              : null;
          return JobDetailScreen(
            jobId: state.pathParameters['id']!,
            initialJob: initial,
          );
        },
      ),
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => LoginScreen(
          prefilledIdentifier: state.extra is String
              ? state.extra as String
              : null,
        ),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) =>
            RegisterScreen(referralCode: state.uri.queryParameters['ref']),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) {
          final pending = state.extra;
          if (pending is! PendingOtp) return const ForgotPasswordScreen();
          return ResetPasswordScreen(pending: pending);
        },
      ),
      GoRoute(
        path: '/verify-phone',
        builder: (context, state) => VerifyPhoneScreen(
          initialPhone: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: '/sign-in/verify',
        builder: (context, state) {
          final pending = state.extra;
          if (pending is! PendingOtp) return const LoginScreen();
          return OtpVerificationScreen(pending: pending);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/content/:slug',
        builder: (context, state) => ContentPageScreen(
          slug: state.pathParameters['slug']!,
          initialTitle: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: '/app-updates',
        builder: (context, state) => const AppUpdatesScreen(),
      ),
      GoRoute(
        path: '/admin/content',
        builder: (context, state) => const _AdminAccessGate(
          protectScreen: false,
          child: AdminContentScreen(),
        ),
      ),
      GoRoute(
        path: '/secure-preview',
        builder: (context, state) => const SecurePreviewScreen(),
      ),
      GoRoute(
        path: '/technician',
        builder: (context, state) => TechnicianWorkspaceScreen(
          initialTab: state.uri.queryParameters['tab'] == 'profile' ? 2 : 0,
        ),
      ),
      GoRoute(
        path: '/isp',
        builder: (context, state) => const IspWorkspaceScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) =>
            ProfileScreen(onSettings: () => context.push('/settings')),
      ),
      GoRoute(
        path: '/profile/identity',
        builder: (context, state) => const IdentityUploadScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/chats',
        builder: (context, state) => const ChatListScreen(),
      ),
      GoRoute(
        path: '/jobs/:id/chat',
        builder: (context, state) {
          final requestedRole = state.uri.queryParameters['role'];
          final role =
              const {'customer', 'technician', 'isp'}.contains(requestedRole)
              ? requestedRole!
              : 'customer';
          return JobChatScreen(
            jobId: state.pathParameters['id']!,
            currentRole: role,
          );
        },
      ),
      GoRoute(
        path: '/quotation/:code',
        builder: (context, state) => PublicQuotationPdfScreen(
          publicCode: state.pathParameters['code'] ?? '',
        ),
      ),
      GoRoute(
        path: '/public/quotations/:code',
        builder: (context, state) => PublicQuotationPdfScreen(
          publicCode: state.pathParameters['code'] ?? '',
        ),
      ),
      GoRoute(
        path: '/quotations',
        builder: (context, state) => QuotationsScreen(
          requestId: state.uri.queryParameters['request_id'],
        ),
      ),
      GoRoute(
        path: '/quotations/new',
        builder: (context, state) => CreateQuotationScreen(
          initialRequestId: state.uri.queryParameters['request_id'],
          initialCustomerId: state.uri.queryParameters['customer_id'],
        ),
      ),
      GoRoute(
        path: '/quotations/:id',
        builder: (context, state) =>
            QuotationDetailScreen(quotationId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/quotations/:id/edit',
        builder: (context, state) => CreateQuotationScreen(
          quotationId: state.pathParameters['id']!,
          initialQuotation: state.extra is QuotationSummary
              ? state.extra as QuotationSummary
              : null,
        ),
      ),
      GoRoute(
        path: '/speed-test',
        builder: (context, state) => const SpeedTestScreen(),
      ),
      GoRoute(
        path: '/briefings',
        builder: (context, state) => IspBriefingsHistoryScreen(
          openComposer: state.uri.queryParameters['compose'] == '1',
        ),
      ),
      GoRoute(
        path: '/briefings/:id',
        builder: (context, state) =>
            IspBriefingDetailScreen(briefingId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/market-summary',
        builder: (context, state) => const MarketSummaryScreen(),
      ),
      GoRoute(
        path: '/saved',
        builder: (context, state) => const SavedAndFollowingScreen(),
      ),
      GoRoute(
        path: '/my/subscriptions',
        builder: (context, state) => const SubscriptionsScreen(),
      ),
      GoRoute(
        path: '/support/issues',
        builder: (context, state) => SupportIssuesScreen(
          initialTab: state.uri.queryParameters['tab'] == 'matches' ? 2 : 0,
        ),
      ),
      GoRoute(
        path: '/support/chat',
        builder: (context, state) => const SupportChatScreen(),
      ),
      GoRoute(
        path: '/admin/support/chat/:id',
        builder: (context, state) => _AdminAccessGate(
          child: SupportChatScreen(
            threadId: state.pathParameters['id'],
            isAdmin: true,
          ),
        ),
      ),
      GoRoute(
        path: '/isp/operations',
        builder: (context, state) => const IspOperationsScreen(),
      ),
      GoRoute(
        path: '/technician/operations',
        builder: (context, state) => const TechnicianOperationsScreen(),
      ),
      GoRoute(
        path: '/business-profile',
        builder: (context, state) => const BusinessTaxScreen(),
      ),
    ],
  );
  void rememberCurrentRoute() {
    try {
      final uri = router.routeInformationProvider.value.uri;
      final loc = uri.toString();
      if (loc.isNotEmpty) {
        SessionRouteMemory.remember(loc);
      }
    } catch (_) {}
  }

  router.routerDelegate.addListener(rememberCurrentRoute);
  ref.onDispose(() {
    router.routerDelegate.removeListener(rememberCurrentRoute);
    router.dispose();
    refresh.dispose();
  });
  final deepLinkSub = attachWarmStartDeepLinkListener(router);
  ref.onDispose(() {
    deepLinkSub?.cancel();
    refresh.dispose();
  });
  return router;
});

class _AdminAccessGate extends ConsumerWidget {
  const _AdminAccessGate({required this.child, this.protectScreen = true});
  final Widget child;
  final bool protectScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(sessionRoleProvider)
        .when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (_, _) => const _AdminDenied(),
          data: (role) {
            if (role != 'admin') return const _AdminDenied();
            final gated = AdminSecurityGate(child: child);
            return protectScreen ? SecureScreen(child: gated) : gated;
          },
        );
  }
}

class _AdminDenied extends StatelessWidget {
  const _AdminDenied();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline_rounded, size: 44),
            const SizedBox(height: 12),
            const Text('Administrator authentication required'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Return to app'),
            ),
          ],
        ),
      ),
    ),
  );
}
