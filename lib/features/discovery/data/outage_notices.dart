import '../../briefings/data/briefing_repository.dart';

class OutageNotice {
  const OutageNotice({
    required this.briefing,
    required this.title,
    required this.summary,
    required this.isLocal,
  });

  final IspBriefing briefing;
  final String title;
  final String summary;
  final bool isLocal;
}

class OutageNoticeFeed {
  const OutageNoticeFeed({required this.local, required this.other});

  final List<OutageNotice> local;
  final List<OutageNotice> other;

  bool get isEmpty => local.isEmpty && other.isEmpty;
  int get count => local.length + other.length;

  static OutageNoticeFeed fromBriefings(
    List<IspBriefing> briefings, {
    required List<String> areaTokens,
    DateTime? now,
    int maxItems = 6,
    Duration maxAge = const Duration(days: 60),
  }) {
    final clock = now ?? DateTime.now();
    final tokens = areaTokens
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.length >= 3)
        .toSet();
    final local = <OutageNotice>[];
    final other = <OutageNotice>[];

    for (final briefing in briefings) {
      final text =
          '${briefing.title} ${briefing.subject} '
                  '${briefing.firstParagraph} ${briefing.body}'
              .toLowerCase();
      if (!_outageKeywords.any(text.contains)) continue;
      final date = briefing.displayDate;
      if (date != null && clock.difference(date) > maxAge) continue;
      final isLocal =
          tokens.isNotEmpty && tokens.any((token) => text.contains(token));
      final notice = OutageNotice(
        briefing: briefing,
        title: briefing.title.trim().isEmpty
            ? 'Network notice'
            : briefing.title.trim(),
        summary: _summary(briefing),
        isLocal: isLocal,
      );
      (isLocal ? local : other).add(notice);
    }

    int newestFirst(OutageNotice a, OutageNotice b) {
      final aDate =
          a.briefing.displayDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate =
          b.briefing.displayDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    }

    local.sort(newestFirst);
    other.sort(newestFirst);
    return OutageNoticeFeed(
      local: List.unmodifiable(local.take(maxItems)),
      other: List.unmodifiable(other.take(maxItems)),
    );
  }

  static String _summary(IspBriefing briefing) {
    final text = briefing.firstParagraph.trim().isNotEmpty
        ? briefing.firstParagraph.trim()
        : briefing.body.trim();
    if (text.length <= 180) return text;
    return '${text.substring(0, 177).trimRight()}…';
  }

  static const List<String> _outageKeywords = [
    'outage',
    'out of service',
    'network down',
    'downtime',
    'fibre cut',
    'fiber cut',
    'fibre fault',
    'fiber fault',
    'kplc',
    'power outage',
    'maintenance',
    'disruption',
  ];
}
