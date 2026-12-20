class MarketSummary {
  const MarketSummary({
    required this.generatedAt,
    required this.from,
    required this.to,
    required this.period,
    required this.county,
    required this.serviceType,
    required this.overview,
    required this.services,
    required this.areas,
    required this.hardToFill,
    required this.ispLeaders,
    required this.technicianLeaders,
    required this.budgetBands,
    required this.speed,
    required this.funnel,
    required this.methodology,
  });

  final DateTime? generatedAt;
  final DateTime? from;
  final DateTime? to;
  final String period;
  final String county;
  final String serviceType;
  final MarketOverview overview;
  final List<MarketServiceDemand> services;
  final List<MarketAreaDemand> areas;
  final List<MarketHardToFill> hardToFill;
  final List<MarketLeader> ispLeaders;
  final List<MarketLeader> technicianLeaders;
  final List<MarketBudgetBand> budgetBands;
  final MarketSpeedSummary speed;
  final MarketFunnel funnel;
  final MarketMethodology methodology;

  factory MarketSummary.fromJson(Map<String, dynamic> json) {
    return MarketSummary(
      generatedAt: DateTime.tryParse('${json['generated_at'] ?? ''}'),
      from: DateTime.tryParse('${json['from'] ?? ''}'),
      to: DateTime.tryParse('${json['to'] ?? ''}'),
      period: '${json['period'] ?? '30d'}',
      county: '${json['county'] ?? ''}',
      serviceType: '${json['service_type'] ?? ''}',
      overview: MarketOverview.fromJson(_map(json['overview'])),
      services: _list(json['services'], MarketServiceDemand.fromJson),
      areas: _list(json['areas'], MarketAreaDemand.fromJson),
      hardToFill: _list(json['hard_to_fill'], MarketHardToFill.fromJson),
      ispLeaders: _list(json['isp_leaders'], MarketLeader.fromJson),
      technicianLeaders: _list(
        json['technician_leaders'],
        MarketLeader.fromJson,
      ),
      budgetBands: _list(json['budget_bands'], MarketBudgetBand.fromJson),
      speed: MarketSpeedSummary.fromJson(_map(json['speed'])),
      funnel: MarketFunnel.fromJson(_map(json['funnel'])),
      methodology: MarketMethodology.fromJson(_map(json['methodology'])),
    );
  }
}

class MarketOverview {
  const MarketOverview({
    required this.totalRequests,
    required this.openRequests,
    required this.completedRequests,
    required this.activeTechnicians,
    required this.activeIsps,
    this.activeCustomers = 0,
    required this.medianBudget,
    required this.medianAcceptedQuote,
    required this.currency,
  });

  final int totalRequests;
  final int openRequests;
  final int completedRequests;
  final int activeTechnicians;
  final int activeIsps;
  final int activeCustomers;
  final double medianBudget;
  final double medianAcceptedQuote;
  final String currency;

  factory MarketOverview.fromJson(Map<String, dynamic> json) => MarketOverview(
    totalRequests: _int(json['total_requests']),
    openRequests: _int(json['open_requests']),
    completedRequests: _int(json['completed_requests']),
    activeTechnicians: _int(json['active_technicians']),
    activeIsps: _int(json['active_isps']),
    activeCustomers: _int(json['active_customers']),
    medianBudget: _double(json['median_budget']),
    medianAcceptedQuote: _double(json['median_accepted_quote']),
    currency: '${json['currency'] ?? 'KES'}',
  );
}

class MarketServiceDemand {
  const MarketServiceDemand({
    required this.serviceType,
    required this.requests,
    required this.completed,
    required this.open,
    required this.previousRequests,
    required this.changePercent,
    required this.medianBudget,
    required this.medianQuote,
  });

  final String serviceType;
  final int requests;
  final int completed;
  final int open;
  final int previousRequests;
  final double changePercent;
  final double medianBudget;
  final double medianQuote;

  factory MarketServiceDemand.fromJson(Map<String, dynamic> json) =>
      MarketServiceDemand(
        serviceType: '${json['service_type'] ?? ''}',
        requests: _int(json['requests']),
        completed: _int(json['completed']),
        open: _int(json['open']),
        previousRequests: _int(json['previous_requests']),
        changePercent: _double(json['change_percent']),
        medianBudget: _double(json['median_budget']),
        medianQuote: _double(json['median_quote']),
      );
}

class MarketAreaDemand {
  const MarketAreaDemand({
    required this.county,
    required this.town,
    required this.requests,
    required this.completed,
    required this.topService,
    required this.medianBudget,
  });

  final String county;
  final String town;
  final int requests;
  final int completed;
  final String topService;
  final double medianBudget;

  factory MarketAreaDemand.fromJson(Map<String, dynamic> json) =>
      MarketAreaDemand(
        county: '${json['county'] ?? ''}',
        town: '${json['town'] ?? ''}',
        requests: _int(json['requests']),
        completed: _int(json['completed']),
        topService: '${json['top_service'] ?? ''}',
        medianBudget: _double(json['median_budget']),
      );
}

class MarketHardToFill {
  const MarketHardToFill({
    required this.serviceType,
    required this.openRequests,
    required this.noApplicationJobs,
    required this.noApplicationRate,
    required this.averageApplications,
  });

  final String serviceType;
  final int openRequests;
  final int noApplicationJobs;
  final double noApplicationRate;
  final double averageApplications;

  factory MarketHardToFill.fromJson(Map<String, dynamic> json) =>
      MarketHardToFill(
        serviceType: '${json['service_type'] ?? ''}',
        openRequests: _int(json['open_requests']),
        noApplicationJobs: _int(json['no_application_jobs']),
        noApplicationRate: _double(json['no_application_rate']),
        averageApplications: _double(json['average_applications']),
      );
}

class MarketLeader {
  const MarketLeader({
    required this.id,
    required this.name,
    required this.completedJobs,
    required this.rating,
    required this.reviewCount,
    required this.county,
  });

  final String id;
  final String name;
  final int completedJobs;
  final double rating;
  final int reviewCount;
  final String county;

  factory MarketLeader.fromJson(Map<String, dynamic> json) => MarketLeader(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    completedJobs: _int(json['completed_jobs']),
    rating: _double(json['rating']),
    reviewCount: _int(json['review_count']),
    county: '${json['county'] ?? ''}',
  );
}

class MarketBudgetBand {
  const MarketBudgetBand({
    required this.label,
    required this.requestCount,
    required this.quotationCount,
  });

  final String label;
  final int requestCount;
  final int quotationCount;

  factory MarketBudgetBand.fromJson(Map<String, dynamic> json) =>
      MarketBudgetBand(
        label: '${json['label'] ?? ''}',
        requestCount: _int(json['request_count']),
        quotationCount: _int(json['quotation_count']),
      );
}

class MarketSpeedSummary {
  const MarketSpeedSummary({
    required this.published,
    required this.sampleCount,
    required this.medianDownload,
    required this.medianUpload,
    required this.medianLatency,
  });

  final bool published;
  final int sampleCount;
  final double medianDownload;
  final double medianUpload;
  final double medianLatency;

  factory MarketSpeedSummary.fromJson(Map<String, dynamic> json) =>
      MarketSpeedSummary(
        published: json['published'] == true,
        sampleCount: _int(json['sample_count']),
        medianDownload: _double(json['median_download_mbps']),
        medianUpload: _double(json['median_upload_mbps']),
        medianLatency: _double(json['median_latency_ms']),
      );
}

class MarketFunnel {
  const MarketFunnel({
    required this.requests,
    required this.receivedResponse,
    required this.assigned,
    required this.completed,
    required this.noResponse,
    required this.medianResponseHours,
  });

  final int requests;
  final int receivedResponse;
  final int assigned;
  final int completed;
  final int noResponse;
  final double medianResponseHours;

  factory MarketFunnel.fromJson(Map<String, dynamic> json) => MarketFunnel(
    requests: _int(json['requests']),
    receivedResponse: _int(json['received_response']),
    assigned: _int(json['assigned']),
    completed: _int(json['completed']),
    noResponse: _int(json['no_response']),
    medianResponseHours: _double(json['median_response_hours']),
  );
}

class MarketMethodology {
  const MarketMethodology({
    required this.requestCount,
    required this.acceptedQuotationCount,
    required this.speedTestCount,
    required this.leaderboardMinimum,
    required this.speedMinimumSamples,
    required this.note,
  });

  final int requestCount;
  final int acceptedQuotationCount;
  final int speedTestCount;
  final int leaderboardMinimum;
  final int speedMinimumSamples;
  final String note;

  factory MarketMethodology.fromJson(Map<String, dynamic> json) =>
      MarketMethodology(
        requestCount: _int(json['request_count']),
        acceptedQuotationCount: _int(json['accepted_quotation_count']),
        speedTestCount: _int(json['speed_test_count']),
        leaderboardMinimum: _int(json['leaderboard_minimum_completed_jobs']),
        speedMinimumSamples: _int(json['speed_minimum_samples']),
        note: '${json['note'] ?? ''}',
      );
}

Map<String, dynamic> _map(Object? value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parser) {
  if (value is! List) return const [];
  return value.whereType<Map>().map((item) => parser(_map(item))).toList();
}

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

double _double(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0;
}
