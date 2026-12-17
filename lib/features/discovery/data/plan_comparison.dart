import 'isp_details.dart';

class ComparablePlan {
  const ComparablePlan({
    required this.package,
    required this.providerName,
    required this.providerRating,
    required this.providerRatingCount,
  });

  final IspPackage package;
  final String providerName;
  final double providerRating;
  final int providerRatingCount;
}

class PlanComparison {
  static const int maxSelection = 3;

  static List<IspPackage> toggle(
    List<IspPackage> selected,
    IspPackage package,
  ) {
    final existing = selected.indexWhere((item) => item.id == package.id);
    if (existing >= 0) {
      return [...selected]..removeAt(existing);
    }
    if (selected.length >= maxSelection) return List.unmodifiable(selected);
    return List.unmodifiable([...selected, package]);
  }

  static bool isSelected(List<IspPackage> selected, String packageId) =>
      selected.any((item) => item.id == packageId);

  static String priceLabel(IspPackage package) {
    if (package.price <= 0) return 'Price on request';
    return 'KES ${package.price.toStringAsFixed(0)}';
  }

  static String billingLabel(IspPackage package) {
    final cycle = package.billingCycle.trim();
    if (cycle.isEmpty) return 'Not listed';
    return cycle.replaceAll('_', ' ');
  }

  static String installationFeeLabel(IspPackage package) {
    final fee = package.installationFee;
    if (fee == null) return 'Not listed';
    if (fee <= 0) return 'Free';
    return 'KES ${fee.toStringAsFixed(0)}';
  }

  static String speedLabel(IspPackage package) {
    if (package.speed.trim().isNotEmpty) return package.speed.trim();
    if (package.speedMbps > 0) {
      return '${_formatNumber(package.speedMbps)} Mbps';
    }
    return 'Not listed';
  }

  static String ratingLabel(ComparablePlan plan) {
    if (plan.providerRating <= 0) return 'New provider';
    final count = plan.providerRatingCount > 0
        ? ' (${plan.providerRatingCount})'
        : '';
    return '${plan.providerRating.toStringAsFixed(1)} / 5$count';
  }

  static String categoryLabel(IspPackage package) =>
      package.isBusinessPackage ? 'Business' : 'Home';

  static String capacityLabel(IspPackage package) =>
      package.capacityLabel.trim().isEmpty
      ? 'Not listed'
      : package.capacityLabel;

  static List<ComparablePlan> sortForDisplay(List<ComparablePlan> plans) {
    final sorted = [...plans]
      ..sort((a, b) {
        final priceCompare = a.package.price.compareTo(b.package.price);
        if (priceCompare != 0) return priceCompare;
        return b.package.speedMbps.compareTo(a.package.speedMbps);
      });
    return sorted;
  }

  static String _formatNumber(double value) {
    if (value >= 100 || value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(1);
  }
}
