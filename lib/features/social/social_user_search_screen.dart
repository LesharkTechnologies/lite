import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../media/widgets/secure_media_image.dart';
import '../../widgets/soft_surface.dart';
import '../auth/providers.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import 'data/social_repository.dart';
import 'providers.dart';

class SocialUserSearchScreen extends ConsumerStatefulWidget {
  const SocialUserSearchScreen({super.key});
  @override
  ConsumerState<SocialUserSearchScreen> createState() =>
      _SocialUserSearchScreenState();
}

class _SocialUserSearchScreenState
    extends ConsumerState<SocialUserSearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<SocialDirectoryUser> _items = const [];
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _search(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (value.trim().length < 2) {
        if (mounted) setState(() => _items = const []);
        return;
      }
      setState(() => _loading = true);
      try {
        final items = await ref
            .read(socialRepositoryProvider)
            .searchUsers(value.trim());
        if (mounted) setState(() => _items = items);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not search people right now. Try again.'),
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  String _profilePath(SocialDirectoryUser user) {
    if (user.role == 'technician' && user.technicianId.isNotEmpty) {
      return '/technicians/${user.technicianId}';
    }
    if (user.role == 'isp') return '/isps/${user.id}';
    return '/social/user/${user.id}?name=${Uri.encodeQueryComponent(user.displayHandle)}&role=${Uri.encodeQueryComponent(user.role)}&avatar=${Uri.encodeQueryComponent(user.avatarUrl)}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(fallback: '/social'),
      title: const Text('Find people'),
    ),
    body: ResponsivePageFrame(
      maxWidth: 760,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: SearchBar(
              controller: _controller,
              hintText: 'Search by @username, company name, or phone number',
              leading: const Icon(Icons.search),
              onChanged: _search,
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: _items.isEmpty
                ? const Center(
                    child: Text('Search for an ISP, technician, or customer.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.xs),
                    itemBuilder: (_, index) {
                      final user = _items[index];
                      final uri = UrlAllowlist.parse(user.avatarUrl);
                      final profile = _profilePath(user);
                      final scheme = Theme.of(context).colorScheme;
                      final cleanInitial = user.displayHandle
                          .replaceFirst('@', '')
                          .trim();
                      final subtitleParts = <String>[
                        if (user.role.isNotEmpty) user.role,
                      ];
                      return Container(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            child: uri == null
                                ? Text(
                                    cleanInitial.isEmpty
                                        ? '?'
                                        : cleanInitial[0].toUpperCase(),
                                  )
                                : SecureMediaAvatar(
                                    url: uri.toString(),
                                    radius: 20,
                                    fallback: Text(
                                      cleanInitial.isEmpty
                                          ? '?'
                                          : cleanInitial[0].toUpperCase(),
                                    ),
                                  ),
                          ),
                          title: Text(
                            user.displayTitle,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            user.isSelf
                                ? 'Message yourself · Save personal notes'
                                : (subtitleParts.isEmpty
                                      ? 'ISPilo member'
                                      : subtitleParts.join(' · ')),
                          ),
                          trailing: Wrap(
                            spacing: 0,
                            children: [
                              IconButton(
                                tooltip: user.isSelf
                                    ? 'Message yourself'
                                    : 'Message',
                                onPressed: () => context.push(
                                  '/social/chat/${user.id}?name=${Uri.encodeQueryComponent(user.displayTitle)}&avatar=${Uri.encodeQueryComponent(user.avatarUrl)}',
                                ),
                                icon: const Icon(Icons.chat_bubble_outline),
                              ),
                              if (!user.isSelf &&
                                  (user.role == 'isp' ||
                                      user.role == 'technician'))
                                IconButton(
                                  tooltip:
                                      'View profile / request installation',
                                  onPressed: () => context.push(profile),
                                  icon: const Icon(Icons.assignment_outlined),
                                ),
                              if (!user.isSelf)
                                IconButton(
                                  tooltip: 'View profile',
                                  onPressed: () => context.push(profile),
                                  icon: const Icon(Icons.person_outline),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}

class SocialUserProfileScreen extends ConsumerWidget {
  const SocialUserProfileScreen({
    super.key,
    required this.userId,
    this.name = 'ISPilo user',
    this.role = 'member',
    this.avatarUrl = '',
  });
  final String userId;
  final String name;
  final String role;
  final String avatarUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final chatRoute =
        '/social/chat/${Uri.encodeComponent(userId)}?name=${Uri.encodeQueryComponent(name)}';
    return Scaffold(
      appBar: AppBar(title: const Text('ISPilo profile')),
      body: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            CircleAvatar(
              radius: 38,
              child: avatarUrl.isEmpty
                  ? Text(name.isEmpty ? '?' : name[0].toUpperCase())
                  : SecureMediaAvatar(
                      url: avatarUrl,
                      radius: 38,
                      fallback: Text(
                        name.isEmpty ? '?' : name[0].toUpperCase(),
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(name, style: Theme.of(context).textTheme.titleLarge),
            Text(role),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'This person is reachable through protected ISPilo chat. Phone numbers are not displayed.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (signedIn)
              FilledButton.icon(
                onPressed: () => context.push(chatRoute),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Start chat'),
              )
            else
              Column(
                children: [
                  Text(
                    'Read-only profile preview. Sign in to start a private chat.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: () => requireSignedIn(
                      context,
                      ref,
                      next: chatRoute,
                      reason:
                          'Sign in to start a private chat with $name and continue to the conversation.',
                    ),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Sign in to chat'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
