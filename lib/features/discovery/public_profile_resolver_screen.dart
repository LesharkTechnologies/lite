import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../widgets/app_back_button.dart';
import '../social/social_user_search_screen.dart';
import 'isp_detail_screen.dart';
import 'technician_detail_screen.dart';

/// Resolves a canonical `/u/:slug` public profile URL via `GET /profiles/:slug`
/// and renders the matching ISP, Technician, or Social user profile screen.
class PublicProfileResolverScreen extends ConsumerStatefulWidget {
  const PublicProfileResolverScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<PublicProfileResolverScreen> createState() =>
      _PublicProfileResolverScreenState();
}

class _PublicProfileResolverScreenState
    extends ConsumerState<PublicProfileResolverScreen> {
  late Future<Map<String, dynamic>?> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant PublicProfileResolverScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slug != widget.slug) {
      _future = _load();
    }
  }

  Future<Map<String, dynamic>?> _load() async {
    final cleanSlug = widget.slug.trim();
    if (cleanSlug.isEmpty) return null;
    final dio = ref.read(safeDioProvider);
    final res = await dio.get<Object?>(
      '/profiles/${Uri.encodeComponent(cleanSlug)}',
    );
    final root = res.data;
    if (root is Map && root['data'] is Map) {
      return Map<String, dynamic>.from(root['data'] as Map);
    }
    if (root is Map) {
      return Map<String, dynamic>.from(root);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            appBar: PreferredSize(
              preferredSize: Size.fromHeight(kToolbarHeight),
              child: SizedBox.shrink(),
            ),
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final data = snapshot.data;
        final id = (data?['id'] ?? '').toString().trim();
        if (snapshot.hasError || data == null || id.isEmpty) {
          return Scaffold(
            appBar: AppBar(
              leading: const AppBackButton(),
              title: const Text('Profile'),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.person_off_outlined, size: 48),
                    const SizedBox(height: 12),
                    const Text('This profile could not be found.'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.go('/marketplace'),
                      child: const Text('Browse marketplace'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final role = (data['role'] ?? '').toString().trim().toLowerCase();
        if (role == 'isp') {
          return IspDetailScreen(ispId: id);
        }
        if (role == 'technician') {
          return TechnicianDetailScreen(technicianId: id);
        }
        final name = (data['display_name'] ?? data['name'] ?? 'ISPilo user')
            .toString()
            .trim();
        final avatarUrl = (data['avatar_url'] ?? '').toString().trim();
        return SocialUserProfileScreen(
          userId: id,
          name: name.isEmpty ? 'ISPilo user' : name,
          role: role.isEmpty ? 'member' : role,
          avatarUrl: avatarUrl,
        );
      },
    );
  }
}
