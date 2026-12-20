import '../config/media_delivery_config.dart';
import '../security/url_allowlist.dart';

enum MediaAccess { protected, publicMedia, unrelated }

class ValidatedMediaUri {
  const ValidatedMediaUri({
    required this.original,
    required this.access,
    this.objectKey,
  });

  final Uri original;
  final MediaAccess access;
  final String? objectKey;
}

abstract final class MediaUrlPolicy {
  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static final RegExp _name = RegExp(r'^[0-9a-f]{32}\.([a-z0-9]+)$');
  static final RegExp _year = RegExp(r'^20\d{2}$');
  static final RegExp _month = RegExp(r'^(0[1-9]|1[0-2])$');

  static ValidatedMediaUri? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host.isEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final rawLower = raw.toLowerCase();
    if (rawLower.contains('%2f') ||
        rawLower.contains('%5c') ||
        rawLower.contains('%2e') ||
        uri.path.contains('\\') ||
        uri.pathSegments.any((part) => part == '.' || part == '..')) {
      return null;
    }

    final host = uri.host.toLowerCase();
    final mediaHost = MediaDeliveryConfig.validatedHost;
    if (!MediaDeliveryConfig.approvedHosts.contains(host) &&
        host != mediaHost) {
      final trusted = UrlAllowlist.parse(raw);
      return trusted == null
          ? null
          : ValidatedMediaUri(original: trusted, access: MediaAccess.unrelated);
    }

    final segments = uri.pathSegments;
    if (segments.length < 7 ||
        segments[0] != 'media' ||
        segments[1] != 'ispilolite') {
      return ValidatedMediaUri(original: uri, access: MediaAccess.unrelated);
    }
    final category = segments[2];
    final hasSubcategory = category == 'social' || category == 'mall';
    final expectedLength = hasSubcategory ? 8 : 7;
    if (segments.length != expectedLength) return null;

    final type = hasSubcategory ? segments[3] : category;
    final userIndex = hasSubcategory ? 4 : 3;
    final uuid = segments[userIndex].toLowerCase();
    final year = segments[userIndex + 1];
    final month = segments[userIndex + 2];
    final filename = segments[userIndex + 3].toLowerCase();
    final nameMatch = _name.firstMatch(filename);
    if (!_uuid.hasMatch(uuid) ||
        !_year.hasMatch(year) ||
        !_month.hasMatch(month) ||
        nameMatch == null) {
      return null;
    }
    final extension = nameMatch.group(1)!;
    final image = const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension);
    final video = const {'mp4', 'mov'}.contains(extension);
    final access = switch ((category, type)) {
      ('social', 'images') when image => MediaAccess.protected,
      ('social', 'videos') when video => MediaAccess.protected,
      ('mall', 'images') when image => MediaAccess.publicMedia,
      ('mall', 'derivatives')
          when const {'jpg', 'jpeg', 'png'}.contains(extension) =>
        MediaAccess.publicMedia,
      ('mall', 'videos') when video => MediaAccess.publicMedia,
      ('mall', 'logos') when image => MediaAccess.publicMedia,
      ('chat', 'chat') when image || video => MediaAccess.protected,
      ('installation-proofs', 'installation-proofs') when image =>
        MediaAccess.protected,
      ('job-requests', 'job-requests') when image => MediaAccess.protected,
      ('identity-documents', 'identity-documents') when image =>
        MediaAccess.protected,
      ('documents', 'documents') when image => MediaAccess.protected,
      ('stack-attachments', 'stack-attachments') when image =>
        MediaAccess.publicMedia,
      ('profiles', 'profiles') when image => MediaAccess.publicMedia,
      ('showcase-portfolio', 'showcase-portfolio') when image =>
        MediaAccess.publicMedia,
      ('promotions', 'promotions') when image => MediaAccess.publicMedia,
      ('isp-logos', 'isp-logos') when image => MediaAccess.publicMedia,
      ('billing-logos', 'billing-logos') when image => MediaAccess.publicMedia,
      ('reviews', 'reviews') when image => MediaAccess.publicMedia,
      _ => null,
    };
    if (access == null) return null;
    final objectKey = segments.sublist(1).join('/');
    return ValidatedMediaUri(
      original: uri,
      access: access,
      objectKey: objectKey,
    );
  }

  static Uri deliveryUri(String objectKey, {String? ticket}) => Uri(
    scheme: 'https',
    host: MediaDeliveryConfig.validatedHost,
    path: '/media/$objectKey',
    queryParameters: ticket == null ? null : {'mt': ticket},
  );
}
