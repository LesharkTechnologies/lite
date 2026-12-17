import 'package:uuid/uuid.dart';

import 'url_allowlist.dart';

enum DeepLinkType { job, isp, technician, quotation, pairing }

class DeepLinkTarget {
  const DeepLinkTarget({
    required this.type,
    this.id,
    this.query = const <String, String>{},
  });

  final DeepLinkType type;
  final String? id;
  final Map<String, String> query;
}

/// Parses only the routes the app supports. The caller must still fetch the
/// object from the API and re-authorize it; the link itself is never proof.
abstract final class DeepLinkGuard {
  static DeepLinkTarget? parse(Uri uri) {
    if (uri.scheme == 'https') {
      if (!UrlAllowlist.isAllowed(uri.toString())) return null;
    } else if (uri.scheme != 'ispilo') {
      return null;
    }
    if (uri.userInfo.isNotEmpty) return null;

    final segments = <String>[
      if (uri.host.isNotEmpty && uri.scheme == 'ispilo') uri.host,
      ...uri.pathSegments.where((segment) => segment.isNotEmpty),
    ];
    if (segments.isEmpty) return null;

    final head = segments.first.toLowerCase();
    final id = segments.length > 1 ? segments[1] : null;

    switch (head) {
      case 'jobs':
        return _withId(DeepLinkType.job, id, uri);
      case 'isps':
      case 'isp':
      case 'providers':
        return _withId(DeepLinkType.isp, id, uri);
      case 'technicians':
      case 'tech':
        return _withId(DeepLinkType.technician, id, uri);
      case 'quotations':
        return _withId(DeepLinkType.quotation, id, uri);
      case 'pairing':
        return DeepLinkTarget(
          type: DeepLinkType.pairing,
          query: uri.queryParameters,
        );
      default:
        return null;
    }
  }

  static DeepLinkTarget? _withId(DeepLinkType type, String? rawId, Uri uri) {
    if (rawId == null || rawId.trim().isEmpty) return null;
    final cleanId = rawId.trim();
    if (type == DeepLinkType.job && !isUuid(cleanId)) return null;
    if (!isUuid(cleanId) && !RegExp(r'^[a-zA-Z0-9_\-]+$').hasMatch(cleanId)) {
      return null;
    }
    return DeepLinkTarget(type: type, id: cleanId, query: uri.queryParameters);
  }

  static bool isUuid(String value) {
    try {
      Uuid.parse(value);
      return true;
    } on FormatException {
      return false;
    }
  }
}

/// A pairing QR/link is untrusted input. The server verifies the signature,
/// expiry, participants, job, amount, and currency before anything is shown as
/// confirmed.
class PairingLink {
  const PairingLink({required this.jobId, required this.code, this.amount});

  final String jobId;
  final String code;
  final double? amount;

  static PairingLink? from(Uri uri) {
    final target = DeepLinkGuard.parse(uri);
    if (target == null || target.type != DeepLinkType.pairing) return null;

    final jobId = target.query['job'] ?? target.query['job_id'];
    final code = target.query['code'];
    if (jobId == null || !DeepLinkGuard.isUuid(jobId)) return null;
    if (code == null || code.trim().isEmpty || code.length > 128) return null;

    final rawAmount = target.query['amount'];
    final amount = rawAmount == null ? null : double.tryParse(rawAmount);
    if (rawAmount != null &&
        (amount == null || !amount.isFinite || amount <= 0)) {
      return null;
    }

    return PairingLink(jobId: jobId, code: code, amount: amount);
  }
}
