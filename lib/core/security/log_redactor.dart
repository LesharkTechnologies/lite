/// Removes secrets and PII before anything is written to a log or crash report.
///
/// Never log raw headers, request bodies, chat text, phone numbers, ID numbers,
/// OTPs, or tokens. This is the last line of defence, not permission to log PII.
abstract final class LogRedactor {
  static const _redacted = '[redacted]';

  static const Set<String> _sensitiveKeys = {
    'ticket',
    'media_ticket',
    'media_access_ticket',
    'mt',
    'x-media-access-ticket',
    'access_token',
    'refresh_token',
    'token',
    'authorization',
    'password',
    'password_hash',
    'otp',
    'code',
    'phone',
    'phone_number',
    'email',
    'id_number',
    'national_id',
    'id_photo_url',
    'id_photo_back_url',
    'cookie',
    'set-cookie',
    'x-api-key',
    'secret',
  };

  static final RegExp _mediaTicketQuery = RegExp(
    r'([?&]|%3[fF]|%26)mt(?:=|%3[dD])[^&#\s"<>]+',
    caseSensitive: false,
  );

  static final RegExp _opaqueTicket = RegExp(r'\b[0-9a-fA-F]{64}\b');

  static final RegExp _jwt = RegExp(
    r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b',
  );
  static final RegExp _bearer = RegExp(
    r'\bBearer\s+[A-Za-z0-9._~+/=-]+\b',
    caseSensitive: false,
  );
  static final RegExp _kenyanPhone = RegExp(r'\+254\d{9}\b');
  static final RegExp _localPhone = RegExp(r'\b0[17]\d{8}\b');
  static final RegExp _email = RegExp(
    r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _pathId = RegExp(
    r'^(?:[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}|\d{4,}|\+?254\d{9}|[A-Za-z0-9_-]{28,})$',
  );

  /// Redacts obvious secrets and PII in a free-form string.
  static String text(String input) {
    if (input.isEmpty) return input;
    return input
        .replaceAll(_bearer, 'Bearer $_redacted')
        .replaceAll(_jwt, _redacted)
        .replaceAll(_mediaTicketQuery, '[media-ticket-redacted]')
        .replaceAll(_opaqueTicket, _redacted)
        .replaceAll(_kenyanPhone, _redacted)
        .replaceAll(_localPhone, _redacted)
        .replaceAll(_email, _redacted);
  }

  /// Recursively redacts sensitive map keys and free-form values.
  static Object? value(Object? input) {
    if (input == null) return null;
    if (input is String) return text(input);
    if (input is num || input is bool) return input;
    if (input is Map) {
      final output = <String, Object?>{};
      input.forEach((key, value) {
        final name = key.toString();
        output[name] = _sensitiveKeys.contains(name.toLowerCase())
            ? _redacted
            : LogRedactor.value(value);
      });
      return output;
    }
    if (input is Iterable) {
      return input.map(LogRedactor.value).toList(growable: false);
    }
    return _redacted;
  }

  /// Returns headers safe for debug output.
  static Map<String, String> headers(Map<String, dynamic> headers) {
    return headers.map((key, value) {
      final name = key.toLowerCase();
      final safe =
          name == 'authorization' ||
              name == 'cookie' ||
              name == 'set-cookie' ||
              name == 'x-api-key' ||
              name == 'x-media-access-ticket' ||
              name == 'proxy-authorization'
          ? _redacted
          : text(value.toString());
      return MapEntry(key, safe);
    });
  }

  /// Log a route template only; query strings and object identifiers are omitted.
  static String path(Uri uri) {
    final segments = uri.path
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .map((segment) => _pathId.hasMatch(segment) ? ':id' : segment);
    return '/${segments.join('/')}';
  }
}
