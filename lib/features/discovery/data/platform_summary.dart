class PlatformSummary {
  const PlatformSummary({
    required this.totalIsps,
    required this.totalTechnicians,
    required this.totalJobs,
    this.totalCustomers = 0,
    this.loggedInVisitors = 0,
  });

  final int totalIsps;
  final int totalTechnicians;
  final int totalJobs;
  final int totalCustomers;
  final int loggedInVisitors;

  factory PlatformSummary.fromJson(Map<String, dynamic> json) {
    return PlatformSummary(
      totalIsps: (json['total_isps'] as num?)?.toInt() ?? 0,
      totalTechnicians: (json['total_technicians'] as num?)?.toInt() ?? 0,
      totalJobs: (json['total_jobs'] as num?)?.toInt() ?? 0,
      totalCustomers: (json['total_customers'] as num?)?.toInt() ?? 0,
      loggedInVisitors: (json['logged_in_visitors'] as num?)?.toInt() ??
          (json['visitors_logged_in'] as num?)?.toInt() ??
          0,
    );
  }

  static const empty = PlatformSummary(
    totalIsps: 0,
    totalTechnicians: 0,
    totalJobs: 0,
    totalCustomers: 0,
    loggedInVisitors: 0,
  );
}
