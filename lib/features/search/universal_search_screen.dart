import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../mall/data/mall_models.dart';
import '../mall/mall_product_detail_screen.dart';
import '../mall/providers.dart';
import '../media/widgets/secure_media_image.dart';

const _kKenyanCounties = <String>[
  'Baringo',
  'Bomet',
  'Bungoma',
  'Busia',
  'Elgeyo-Marakwet',
  'Embu',
  'Garissa',
  'Homa Bay',
  'Isiolo',
  'Kajiado',
  'Kakamega',
  'Kericho',
  'Kiambu',
  'Kilifi',
  'Kirinyaga',
  'Kisii',
  'Kisumu',
  'Kitui',
  'Kwale',
  'Laikipia',
  'Lamu',
  'Machakos',
  'Makueni',
  'Mandera',
  'Marsabit',
  'Meru',
  'Migori',
  'Mombasa',
  'Murang\'a',
  'Nairobi',
  'Nakuru',
  'Nandi',
  'Narok',
  'Nyamira',
  'Nyandarua',
  'Nyeri',
  'Samburu',
  'Siaya',
  'Taita-Taveta',
  'Tana River',
  'Tharaka-Nithi',
  'Trans Nzoia',
  'Turkana',
  'Uasin Gishu',
  'Vihiga',
  'Wajir',
  'West Pokot',
];

const _kTrendingQueries = <String>[
  'Nairobi fiber',
  'MikroTik PPPoE',
  'Kiambu Wi-Fi',
  'CA Kenya',
  'Fiber splicing',
  'Mombasa ISP',
];

enum _SearchTab {
  all,
  isps,
  technicians,
  mall,
  stack,
  social,
  groups,
  jobs,
  briefings,
  counties,
}

class _SearchItem {
  const _SearchItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.route,
    this.badge,
    this.imageUrl,
    this.mallListing,
  });

  final _SearchTab kind;
  final String id;
  final String title;
  final String subtitle;
  final String route;
  final String? badge;
  final String? imageUrl;
  final MallListingSummary? mallListing;
}

/// Universal Smart Search across ISPs, packages, technicians, Stack Q&A,
/// Kenya ISP Briefings, and all 47 Kenyan counties from one search bar.
class UniversalSearchScreen extends ConsumerStatefulWidget {
  const UniversalSearchScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<UniversalSearchScreen> createState() =>
      _UniversalSearchScreenState();
}

class _UniversalSearchScreenState extends ConsumerState<UniversalSearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;
  _SearchTab _tab = _SearchTab.all;
  bool _loading = false;
  List<String> _recent = const [];
  List<String> _suggestions = const [];
  List<_SearchItem> _results = const [];

  @override
  void initState() {
    super.initState();
    _recent = ref.read(appPreferencesProvider).recentSearches;
    final initial = widget.initialQuery?.trim() ?? '';
    if (initial.isNotEmpty) {
      _controller.text = initial;
      unawaited(_runSearch(initial, saveHistory: true));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _loading = false;
        _suggestions = const [];
        _results = const [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 260), () {
      _runSearch(q, saveHistory: false);
    });
  }

  Future<void> _runSearch(String rawQuery, {required bool saveHistory}) async {
    final q = rawQuery.trim();
    if (q.isEmpty) return;
    if (saveHistory) {
      await ref.read(appPreferencesProvider).addRecentSearch(q);
      if (mounted) {
        setState(() {
          _recent = ref.read(appPreferencesProvider).recentSearches;
        });
      }
    }

    if (mounted) setState(() => _loading = true);
    final dio = ref.read(safeDioProvider);
    final lower = q.toLowerCase();

    // 1. Instant local county matches
    final countyMatches = _kKenyanCounties
        .where((c) => c.toLowerCase().contains(lower))
        .take(6)
        .map(
          (c) => _SearchItem(
            kind: _SearchTab.counties,
            id: c,
            title: '$c County',
            subtitle: 'Browse verified ISPs, packages & technicians in $c',
            badge: 'County',
            route: '/marketplace?county=${Uri.encodeQueryComponent(c)}',
          ),
        )
        .toList();

    // 2. Parallel domain searches. Each backend endpoint applies its own
    // publication, moderation, block, and role visibility rules.
    final mallEnabled = ref.read(mallEnabledProvider);
    final futures = await Future.wait<Object?>([
      _safeGet(dio, '/search/isps', {'q': q, 'limit': 8}),
      _safeGet(dio, '/search/technicians', {'q': q, 'limit': 8}),
      _safeGet(dio, '/stack/questions', {'q': q, 'limit': 8}),
      _safeGet(dio, '/social/posts/search', {'q': q, 'limit': 8}),
      _safeGet(dio, '/available-jobs', {'q': q, 'limit': 8}),
      _safeGet(dio, '/briefings', {'q': q, 'limit': 6}),
      _safeGet(dio, '/search/suggest', {'q': q, 'limit': 6}),
      _safeGet(dio, '/search/locations', {'q': q, 'limit': 6}),
      mallEnabled ? _safeMallSearch(q) : Future<Object?>.value(null),
      _safeGet(dio, '/rooms/discover', {'q': q, 'limit': 10}),
    ]);

    final items = <_SearchItem>[];
    final suggestions = <String>[];

    // Parse ISPs (+ packages if returned)
    for (final map in _extractList(futures[0])) {
      final id = '${map['id'] ?? map['user_id'] ?? ''}'.trim();
      final name = '${map['company_name'] ?? map['name'] ?? ''}'.trim();
      if (id.isEmpty || name.isEmpty) continue;
      final county = '${map['county'] ?? map['town'] ?? ''}'.trim();
      final pkgSummary =
          '${map['packages_summary'] ?? map['description'] ?? ''}'.trim();
      items.add(
        _SearchItem(
          kind: _SearchTab.isps,
          id: id,
          title: name,
          subtitle: [
            if (county.isNotEmpty) county,
            if (pkgSummary.isNotEmpty) pkgSummary,
          ].join(' · '),
          badge: 'ISP',
          route: '/isps/${Uri.encodeComponent(id)}',
        ),
      );
    }

    // Parse Technicians
    for (final map in _extractList(futures[1])) {
      final id = '${map['id'] ?? map['technician_id'] ?? map['user_id'] ?? ''}'
          .trim();
      final name = '${map['name'] ?? map['display_name'] ?? ''}'.trim();
      if (id.isEmpty || name.isEmpty) continue;
      final area = '${map['county'] ?? map['town'] ?? ''}'.trim();
      final bio = '${map['bio'] ?? ''}'.trim();
      items.add(
        _SearchItem(
          kind: _SearchTab.technicians,
          id: id,
          title: name,
          subtitle: [
            if (area.isNotEmpty) area,
            if (bio.isNotEmpty) bio,
          ].join(' · '),
          badge: 'Technician',
          route: '/technicians/${Uri.encodeComponent(id)}',
        ),
      );
    }

    // Parse Stack Q&A
    for (final map in _extractList(futures[2])) {
      final id = '${map['id'] ?? ''}'.trim();
      final title = '${map['title'] ?? ''}'.trim();
      if (id.isEmpty || title.isEmpty) continue;
      final answers = map['answer_count'] ?? 0;
      items.add(
        _SearchItem(
          kind: _SearchTab.stack,
          id: id,
          title: title,
          subtitle: '$answers answers · ISPilo Stack Q&A',
          badge: 'Stack',
          route: '/stack/questions/${Uri.encodeComponent(id)}',
        ),
      );
    }

    // Parse Social posts. The API has already removed blocked, hidden, deleted,
    // and unauthorised content for the current user.
    for (final map in _extractList(futures[3])) {
      final id = '${map['id'] ?? ''}'.trim();
      final body = '${map['body'] ?? ''}'.trim();
      if (id.isEmpty || body.isEmpty) continue;
      final author = '${map['author_name'] ?? 'ISPilo member'}'.trim();
      items.add(
        _SearchItem(
          kind: _SearchTab.social,
          id: id,
          title: body,
          subtitle: author.isEmpty
              ? 'ISPilo Social'
              : '$author · ISPilo Social',
          badge: 'Social',
          route: '/social/posts/${Uri.encodeComponent(id)}',
        ),
      );
    }

    // Parse public Chat Rooms (private rooms are excluded by SQL in backend).
    for (final map in _extractList(futures[9])) {
      final id = '${map['id'] ?? ''}'.trim();
      final name = '${map['name'] ?? ''}'.trim();
      if (id.isEmpty || name.isEmpty) continue;
      final category = '${map['category'] ?? 'General Discussion'}'.trim();
      final memberCount = (map['member_count'] as num?)?.toInt() ?? 0;
      final myStatus = '${map['my_status'] ?? ''}'.trim();
      items.add(
        _SearchItem(
          kind: _SearchTab.groups,
          id: id,
          title: name,
          subtitle: '$category · $memberCount members · Public group',
          badge: myStatus == 'active' ? 'Open' : 'Join',
          imageUrl: '${map['image_url'] ?? ''}'.trim(),
          route: '/rooms?q=${Uri.encodeQueryComponent(name)}',
        ),
      );
    }

    // Parse open broadcast jobs. This endpoint is role-authorized, so customers
    // and guests simply receive no job results rather than leaked request data.
    for (final map in _extractList(futures[4])) {
      final id = '${map['id'] ?? ''}'.trim();
      final service = '${map['service_type'] ?? map['request_type'] ?? ''}'
          .trim();
      if (id.isEmpty || service.isEmpty) continue;
      final area = [
        '${map['town'] ?? ''}'.trim(),
        '${map['county'] ?? ''}'.trim(),
      ].where((part) => part.isNotEmpty).join(', ');
      final description = '${map['description'] ?? ''}'.trim();
      items.add(
        _SearchItem(
          kind: _SearchTab.jobs,
          id: id,
          title: service,
          subtitle: [
            if (area.isNotEmpty) area,
            if (description.isNotEmpty) description,
          ].join(' · '),
          badge: 'Open job',
          route: '/jobs/${Uri.encodeComponent(id)}',
        ),
      );
    }

    // Parse Briefings
    for (final map in _extractList(futures[5])) {
      final id = '${map['id'] ?? ''}'.trim();
      final title = '${map['title'] ?? ''}'.trim();
      if (id.isEmpty || title.isEmpty) continue;
      final summary = '${map['summary'] ?? map['subject'] ?? ''}'.trim();
      items.add(
        _SearchItem(
          kind: _SearchTab.briefings,
          id: id,
          title: title,
          subtitle: summary.isNotEmpty ? summary : 'Kenya ISP Briefing',
          badge: 'Briefing',
          route: '/briefings/${Uri.encodeComponent(id)}',
        ),
      );
    }

    // Parse Suggestions
    for (final map in _extractList(futures[6])) {
      final text = '${map['text'] ?? map['label'] ?? map['name'] ?? ''}'.trim();
      if (text.isNotEmpty && !suggestions.contains(text)) {
        suggestions.add(text);
      }
    }

    // Parse remote ES/Postgres location hits (towns, estates, wards, counties)
    final seenLocations = <String>{
      for (final c in countyMatches) c.title.toLowerCase(),
    };
    for (final map in _extractList(futures[7])) {
      final name = '${map['name'] ?? map['town'] ?? map['county'] ?? ''}'.trim();
      final county = '${map['county'] ?? map['county_name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final label = county.isNotEmpty && county.toLowerCase() != name.toLowerCase()
          ? '$name, $county'
          : name;
      if (!seenLocations.add(label.toLowerCase())) continue;
      final queryCounty = county.isNotEmpty ? county : name;
      items.add(
        _SearchItem(
          kind: _SearchTab.counties,
          id: '${map['id'] ?? label}',
          title: label,
          subtitle: 'Browse ISPs, packages & technicians in $label',
          badge: 'Location',
          route: '/marketplace?county=${Uri.encodeQueryComponent(queryCounty)}',
        ),
      );
    }

    // Parse Mall product listings (Elasticsearch fast path + Postgres fallback)
    final mallResult = futures[8];
    if (mallResult is MallSearchResult) {
      for (final listing in mallResult.listings.take(8)) {
        items.add(
          _SearchItem(
            kind: _SearchTab.mall,
            id: listing.id,
            title: listing.title,
            subtitle: [
              listing.formattedPrice,
              if (listing.shopName.isNotEmpty) listing.shopName,
              if (listing.countyName.isNotEmpty) listing.countyName,
            ].join(' · '),
            badge: 'Mall',
            imageUrl: listing.primaryImageUrl,
            mallListing: listing,
            route: '/mall',
          ),
        );
      }
    }

    items.addAll(countyMatches);

    if (!mounted || _controller.text.trim() != q) return;
    setState(() {
      _loading = false;
      _results = items;
      _suggestions = suggestions;
    });
  }

  Future<Object?> _safeMallSearch(String q) async {
    try {
      return await ref.read(mallRepositoryProvider).searchListings(query: q);
    } catch (_) {
      return null;
    }
  }

  Future<Object?> _safeGet(
    dynamic dio,
    String path,
    Map<String, dynamic> query,
  ) async {
    try {
      final res = await dio.get<Object?>(path, queryParameters: query);
      return res.data;
    } catch (_) {
      return null;
    }
  }

  List<Map<String, dynamic>> _extractList(Object? raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (raw is Map) {
      final data = raw['data'];
      if (data is List) {
        return data
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      if (data is Map) {
        for (final key in const [
          'items',
          'results',
          'questions',
          'briefings',
          'posts',
          'jobs',
          'suggestions',
          'isps',
          'technicians',
        ]) {
          final inner = data[key];
          if (inner is List) {
            return inner
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      }
    }
    return const [];
  }

  IconData _iconFor(_SearchTab tab) => switch (tab) {
    _SearchTab.isps => Icons.router_outlined,
    _SearchTab.technicians => Icons.handyman_outlined,
    _SearchTab.mall => Icons.storefront_outlined,
    _SearchTab.stack => Icons.forum_outlined,
    _SearchTab.social => Icons.dynamic_feed_outlined,
    _SearchTab.groups => Icons.groups_outlined,
    _SearchTab.jobs => Icons.work_outline_rounded,
    _SearchTab.briefings => Icons.newspaper_rounded,
    _SearchTab.counties => Icons.location_on_outlined,
    _SearchTab.all => Icons.search_rounded,
  };

  String _sectionLabel(_SearchTab tab) => switch (tab) {
    _SearchTab.isps => 'ISPs',
    _SearchTab.technicians => 'Technicians',
    _SearchTab.mall => 'Mall Products',
    _SearchTab.stack => 'Stack Q&A',
    _SearchTab.social => 'Social Posts',
    _SearchTab.groups => 'Groups & Chat Rooms',
    _SearchTab.jobs => 'Open Jobs',
    _SearchTab.briefings => 'Briefings',
    _SearchTab.counties => 'Locations & Counties',
    _SearchTab.all => 'All',
  };

  Widget _buildResultTile(_SearchItem item, String query) {
    final scheme = Theme.of(context).colorScheme;
    final img = item.imageUrl?.trim() ?? '';
    return RaisedPanel(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: img.isNotEmpty
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: SecureMediaImage(url: img, fit: BoxFit.cover),
                ),
              )
            : CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(
                  _iconFor(item.kind),
                  size: 20,
                  color: scheme.onPrimaryContainer,
                ),
              ),
        title: Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: item.subtitle.isNotEmpty
            ? Text(
                item.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: item.badge != null
            ? Chip(
                label: Text(
                  item.badge!,
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
              )
            : const Icon(Icons.chevron_right_rounded),
        onTap: () {
          unawaited(
            ref.read(appPreferencesProvider).addRecentSearch(query),
          );
          if (item.mallListing != null) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    MallProductDetailScreen(initialListing: item.mallListing!),
              ),
            );
            return;
          }
          context.push(item.route);
        },
      ),
    );
  }

  Widget _buildGroupedResults(String query) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const sectionOrder = <_SearchTab>[
      _SearchTab.isps,
      _SearchTab.technicians,
      _SearchTab.mall,
      _SearchTab.stack,
      _SearchTab.social,
      _SearchTab.groups,
      _SearchTab.jobs,
      _SearchTab.briefings,
      _SearchTab.counties,
    ];
    final children = <Widget>[];
    for (final section in sectionOrder) {
      final group = _results.where((e) => e.kind == section).toList();
      if (group.isEmpty) continue;
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: AppSpacing.lg));
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Row(
            children: [
              Icon(_iconFor(section), size: 17, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_sectionLabel(section)} (${group.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (group.length > 4)
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => setState(() => _tab = section),
                  child: const Text('See all'),
                ),
            ],
          ),
        ),
      );
      for (final item in group.take(4)) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _buildResultTile(item, query),
          ),
        );
      }
    }
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screen),
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = ref.strings;
    final query = _controller.text.trim();
    final filtered = _tab == _SearchTab.all
        ? _results
        : _results.where((item) => item.kind == _tab).toList();

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/'),
        title: Text(strings.searchTitle),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  AppSpacing.sm,
                ),
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  textInputAction: TextInputAction.search,
                  onChanged: _onChanged,
                  onSubmitted: (v) => _runSearch(v, saveHistory: true),
                  decoration: InputDecoration(
                    hintText: strings.universalSearch,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.isNotEmpty
                        ? IconButton(
                            tooltip: strings.clear,
                            onPressed: () {
                              _controller.clear();
                              _onChanged('');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
              ),
              if (query.isNotEmpty) ...[
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screen,
                    ),
                    children: [
                      for (final tab in _SearchTab.values) ...[
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            selected: _tab == tab,
                            label: Text(switch (tab) {
                              _SearchTab.all => 'All (${_results.length})',
                              _SearchTab.isps =>
                                'ISPs (${_results.where((e) => e.kind == _SearchTab.isps).length})',
                              _SearchTab.technicians =>
                                'Techs (${_results.where((e) => e.kind == _SearchTab.technicians).length})',
                              _SearchTab.mall =>
                                'Mall (${_results.where((e) => e.kind == _SearchTab.mall).length})',
                              _SearchTab.stack =>
                                'Stack (${_results.where((e) => e.kind == _SearchTab.stack).length})',
                              _SearchTab.social =>
                                'Social (${_results.where((e) => e.kind == _SearchTab.social).length})',
                              _SearchTab.groups =>
                                'Groups (${_results.where((e) => e.kind == _SearchTab.groups).length})',
                              _SearchTab.jobs =>
                                'Jobs (${_results.where((e) => e.kind == _SearchTab.jobs).length})',
                              _SearchTab.briefings =>
                                'Briefings (${_results.where((e) => e.kind == _SearchTab.briefings).length})',
                              _SearchTab.counties =>
                                'Counties (${_results.where((e) => e.kind == _SearchTab.counties).length})',
                            }),
                            onSelected: (_) => setState(() => _tab = tab),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_suggestions.isNotEmpty)
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screen,
                      ),
                      itemCount: _suggestions.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => ActionChip(
                        avatar: const Icon(Icons.north_west_rounded, size: 15),
                        label: Text(_suggestions[i]),
                        onPressed: () {
                          _controller.text = _suggestions[i];
                          _runSearch(_suggestions[i], saveHistory: true);
                        },
                      ),
                    ),
                  ),
              ],
              Expanded(
                child: query.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(AppSpacing.screen),
                        children: [
                          if (_recent.isNotEmpty) ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  strings.recentSearches,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await ref
                                        .read(appPreferencesProvider)
                                        .clearRecentSearches();
                                    if (mounted) {
                                      setState(() => _recent = const []);
                                    }
                                  },
                                  child: Text(strings.clear),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _recent
                                  .map(
                                    (q) => ActionChip(
                                      avatar: const Icon(
                                        Icons.history_rounded,
                                        size: 16,
                                      ),
                                      label: Text(q),
                                      onPressed: () {
                                        _controller.text = q;
                                        _runSearch(q, saveHistory: true);
                                      },
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                          ],
                          Text(
                            'Popular searches across Kenya',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _kTrendingQueries
                                .map(
                                  (q) => ActionChip(
                                    avatar: Icon(
                                      Icons.trending_up_rounded,
                                      size: 16,
                                      color: scheme.primary,
                                    ),
                                    label: Text(q),
                                    onPressed: () {
                                      _controller.text = q;
                                      _runSearch(q, saveHistory: true);
                                    },
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      )
                    : _loading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.search_off_rounded,
                                size: 42,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'No matches for "$query"',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Try searching a county (e.g. Nairobi, Kiambu), an ISP name, MikroTik, or fiber.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _tab == _SearchTab.all
                    ? _buildGroupedResults(query)
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.screen),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (_, index) =>
                            _buildResultTile(filtered[index], query),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
