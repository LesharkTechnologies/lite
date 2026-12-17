import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../preferences/app_preferences.dart';

/// Bilingual `en-KE` / `sw-KE` strings for everyday Kenyan users.
class AppStrings {
  const AppStrings(this.locale);

  final AppLocaleOption locale;

  bool get isSw => locale.isSwahili;

  // Auth
  String get signInTitle =>
      isSw ? 'Ingia kuendelea na Ispilo' : 'Sign in to continue Ispilo';
  String get loginButton => isSw ? 'Ingia' : 'Log in';
  String get signingIn => isSw ? 'Inaingia...' : 'Signing in...';
  String get forgotPassword =>
      isSw ? 'Umesahau nenosiri?' : 'Forgot password ?';
  String get keepBrowsingGuest =>
      isSw ? 'Endelea kama mgeni' : 'Keep browsing as a guest';
  String get dontHaveAccount =>
      isSw ? 'Huna akaunti? ' : "Don't have an account? ";
  String get createAccount => isSw ? 'Fungua akaunti' : 'Create account';
  String get createIspiloAccount =>
      isSw ? 'Fungua akaunti yako ya Ispilo' : 'Create your Ispilo account';
  String get joinSubtitle => isSw
      ? 'Jiunge kama mteja, fundi, au mtoa huduma wa intaneti (ISP).'
      : 'Join as a customer, technician, or ISP provider.';
  String get createAccountVerify => isSw
      ? 'Fungua Akaunti na Thibitisha Nambari'
      : 'Create Account & Verify Phone';
  String get creatingAccount =>
      isSw ? 'Inafungua akaunti...' : 'Creating account...';
  String get alreadyRegistered =>
      isSw ? 'Umeshajisajili?' : 'Already registered?';
  String get signIn => isSw ? 'Ingia' : 'Sign In';

  // Navigation & Profile & Settings
  String get settings => isSw ? 'Mipangilio' : 'Settings';
  String get yourProfile => isSw ? 'Wasifu wako' : 'Your profile';
  String get editProfile => isSw ? 'Hariri wasifu' : 'Edit profile';
  String get shareProfile => isSw ? 'Shiriki wasifu' : 'Share profile';
  String get language => isSw ? 'Lugha' : 'Language';
  String get appearance => isSw ? 'Mwonekano' : 'Appearance';
  String get account => isSw ? 'Akaunti' : 'Account';
  String get security => isSw ? 'Usalama' : 'Security';
  String get inviteAndEarn =>
      isSw ? 'Alika marafiki na upate zawadi' : 'Invite & earn rewards';
  String get inviteSubtitle => isSw
      ? 'Shiriki kiungo chako WhatsApp upate mkopo na beji ya uthibitisho.'
      : 'Share your link on WhatsApp to earn credit & verified badges.';
  String get universalSearch =>
      isSw ? 'Tafuta ISP, vifurushi, mafundi, Stack...' : 'Search ISPs, packages, techs, Stack...';
  String get searchTitle => isSw ? 'Utafutaji wa Ispilo' : 'Smart Search';
  String get recentSearches =>
      isSw ? 'Utafutaji wa hivi karibuni' : 'Recent searches';
  String get clear => isSw ? 'Futa' : 'Clear';
  String get referralsTitle =>
      isSw ? 'Alika na Upate Zawadi' : 'Invite & Earn Rewards';

  // Home, Navigation & Discovery
  String get navHome => isSw ? 'Mwanzo' : 'Home';
  String get navExplore => isSw ? 'Gundua' : 'Explore';
  String get navProfile => isSw ? 'Wasifu' : 'Profile';
  String get welcomeToIspilo => isSw ? 'Karibu Ispilo' : 'Welcome to Ispilo';
  String get servicesAndTools => isSw ? 'Huduma na zana' : 'Services & tools';
  String get workspaceAndTools => isSw ? 'Kazi na zana' : 'Workspace & tools';
  String get techWorkspaceSubtitle => isSw
      ? 'Kazi za nyanjani, mapato, nukuu na taarifa'
      : 'Field work, earnings, quotes, and briefings';
  String get ispWorkspaceSubtitle => isSw
      ? 'Kazi za wateja, vifurushi, nukuu na taarifa'
      : 'Customer jobs, packages, quotes, and briefings';
  String get customerSubtitle => isSw
      ? 'Pata intaneti ya kasi na mafundi walioidhinishwa'
      : 'Find fast internet & verified experts';
  String get openJobsTitle => isSw ? 'Kazi zilizo wazi' : 'Open jobs';
  String get ispBriefingsTitle =>
      isSw ? 'Taarifa za ISP Kenya' : 'Kenya ISP Briefings';
  String get internetProvidersTitle =>
      isSw ? 'Watoa huduma za intaneti' : 'Internet providers';
  String get fieldTechniciansTitle =>
      isSw ? 'Mafundi wa mtandao' : 'Field technicians';
  String get seeAll => isSw ? 'Ona zote' : 'See all';
}

extension AppStringsRef on WidgetRef {
  AppStrings get strings => AppStrings(watch(appLocaleProvider));
}

/// Compact one-tap `EN | SW` toggle pill for Auth and Settings headers.
class LanguageToggleButton extends ConsumerWidget {
  const LanguageToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(appLocaleProvider);
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: locale.isSwahili
          ? 'Switch language to English (en-KE)'
          : 'Badilisha lugha kuwa Kiswahili (sw-KE)',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => ref.read(appLocaleProvider.notifier).toggle(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.translate_rounded, size: 15, color: scheme.primary),
              const SizedBox(width: 5),
              Text(
                locale.shortLabel,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
