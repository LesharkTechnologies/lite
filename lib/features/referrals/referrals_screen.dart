import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/soft_surface.dart';
import '../profile/providers.dart';

class ReferralSummaryData {
  const ReferralSummaryData({
    required this.code,
    required this.creditBalance,
    required this.qualifiedReferrals,
    required this.shareText,
    required this.items,
  });

  final String code;
  final double creditBalance;
  final int qualifiedReferrals;
  final String shareText;
  final List<Map<String, dynamic>> items;
}

final referralSummaryProvider = FutureProvider<ReferralSummaryData>((
  ref,
) async {
  final dio = ref.watch(safeDioProvider);
  try {
    final res = await dio.get<Object?>('/my/referrals');
    final raw = res.data;
    final data = raw is Map && raw['data'] is Map
        ? Map<String, dynamic>.from(raw['data'] as Map)
        : <String, dynamic>{};
    final code = '${data['referral_code'] ?? ''}'.trim();
    final balance = (data['credit_balance'] as num?)?.toDouble() ?? 0;
    final qualified = (data['qualified_referrals'] as num?)?.toInt() ?? 0;
    final shareText = '${data['share_text'] ?? ''}'.trim();
    final list = (data['referrals'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (code.isNotEmpty) {
      return ReferralSummaryData(
        code: code,
        creditBalance: balance,
        qualifiedReferrals: qualified,
        shareText: shareText.isNotEmpty
            ? shareText
            : 'Join ISPilo Kenya with my invite code $code and book verified fiber & Wi-Fi installations!',
        items: list,
      );
    }
  } catch (_) {}

  // Graceful fallback derived from current profile when offline / older API
  final profile = ref.read(currentProfileProvider).asData?.value;
  final seed = (profile?.username.trim().isNotEmpty == true
          ? profile!.username.trim()
          : (profile?.userId ?? 'ISPILO'))
      .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
      .toUpperCase();
  final fallbackCode =
      'ILO-${seed.length >= 6 ? seed.substring(0, 6) : seed.padRight(6, 'K')}';
  return ReferralSummaryData(
    code: fallbackCode,
    creditBalance: 0,
    qualifiedReferrals: 0,
    shareText:
        'Join ISPilo Kenya with my invite code $fallbackCode to compare verified ISPs & book technicians!',
    items: const [],
  );
});

/// In-App Referral & Invite Rewards screen for customers, technicians, and ISPs.
class ReferralsScreen extends ConsumerWidget {
  const ReferralsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = ref.strings;
    final summaryAsync = ref.watch(referralSummaryProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/profile'),
        title: Text(strings.referralsTitle),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: summaryAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: FilledButton.icon(
                onPressed: () => ref.invalidate(referralSummaryProvider),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ),
            data: (data) {
              final inviteUrl =
                  'https://ispilo.co.ke/register?ref=${Uri.encodeQueryComponent(data.code)}';
              final badgeGoal = 3;
              final progress = (data.qualifiedReferrals / badgeGoal).clamp(
                0.0,
                1.0,
              );
              final unlockedAmbassador = data.qualifiedReferrals >= badgeGoal;

              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(referralSummaryProvider);
                  await ref.read(referralSummaryProvider.future);
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.md,
                    AppSpacing.screen,
                    AppSpacing.xxl,
                  ),
                  children: [
                    // Hero Invite & Code Card
                    RaisedPanel(
                      color: scheme.surfaceContainerLow,
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  Icons.card_giftcard_rounded,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Invite friends, earn rewards',
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Earn credit & a Verified Ambassador badge when friends book an installation.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'YOUR PERSONAL INVITE CODE',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.7,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      SelectableText(
                                        data.code,
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 1.4,
                                              color: scheme.primary,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton.filledTonal(
                                  tooltip: 'Copy code',
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: data.code),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Invite code ${data.code} copied!',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.copy_rounded),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          FilledButton.icon(
                            onPressed: () => IspiloShareSheet.show(
                              context,
                              category: 'Invite Link',
                              title: 'Join ISPilo Kenya with code ${data.code}',
                              subtitle:
                                  'Compare verified fiber & Wi-Fi ISPs, book vetted technicians, and earn rewards.',
                              badge: data.code,
                              shareText: data.shareText,
                              url: inviteUrl,
                            ),
                            icon: const Icon(Icons.share_rounded, size: 19),
                            label: const Text(
                              'Share via WhatsApp, Telegram, X or Link',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Stats & Verified Ambassador Progress
                    Row(
                      children: [
                        Expanded(
                          child: RaisedPanel(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Reward Credit',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'KES ${data.creditBalance.toStringAsFixed(0)}',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: scheme.primary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: RaisedPanel(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Qualified Invites',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${data.qualifiedReferrals}',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    RaisedPanel(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                unlockedAmbassador
                                    ? Icons.verified_rounded
                                    : Icons.workspace_premium_outlined,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  unlockedAmbassador
                                      ? 'Verified ISPilo Ambassador Unlocked!'
                                      : 'Verified Ambassador Badge (${data.qualifiedReferrals}/$badgeGoal)',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // How It Works
                    Text(
                      'How it works',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const RaisedPanel(
                      padding: EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        children: [
                          _StepRow(
                            number: '1',
                            title: 'Share your invite link or code',
                            subtitle:
                                'Send it to friends, estates, or clients on WhatsApp, Telegram, or X.',
                          ),
                          SizedBox(height: 12),
                          _StepRow(
                            number: '2',
                            title: 'They register & book an installation',
                            subtitle:
                                'Your code links automatically when they open your invite link.',
                          ),
                          SizedBox(height: 12),
                          _StepRow(
                            number: '3',
                            title: 'Earn credit & Ambassador badge',
                            subtitle:
                                'Credits and verified badges unlock as soon as their booking qualifies.',
                          ),
                        ],
                      ),
                    ),

                    if (data.items.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Your referrals (${data.items.length})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      RaisedPanel(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (var i = 0; i < data.items.length; i++) ...[
                              ListTile(
                                leading: const Icon(
                                  Icons.person_add_alt_1_outlined,
                                ),
                                title: Text(
                                  '${data.items[i]['referred_name'] ?? data.items[i]['phone'] ?? 'Invited friend'}',
                                ),
                                subtitle: Text(
                                  'Status: ${data.items[i]['status'] ?? 'pending'}',
                                ),
                              ),
                              if (i != data.items.length - 1)
                                Divider(
                                  height: 1,
                                  color: scheme.outlineVariant,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.title,
    required this.subtitle,
  });

  final String number;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: scheme.primaryContainer,
          child: Text(
            number,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
