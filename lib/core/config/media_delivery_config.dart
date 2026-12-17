abstract final class MediaDeliveryConfig {
  static const String host = String.fromEnvironment(
    'MEDIA_DELIVERY_HOST',
    defaultValue: 'lite.ispilo.co.ke',
  );

  static const Set<String> approvedHosts = {
    'lite.ispilo.co.ke',
    'ispilo-media.lesharktechnologies.workers.dev',
  };

  static String get validatedHost {
    final normalized = host.trim().toLowerCase();
    if (!approvedHosts.contains(normalized)) {
      throw StateError('MEDIA_DELIVERY_HOST is not an approved media origin');
    }
    return normalized;
  }
}
