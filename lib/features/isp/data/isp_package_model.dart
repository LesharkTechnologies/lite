class IspPackageModel {
  const IspPackageModel({
    required this.id,
    required this.name,
    required this.category,
    required this.speedValue,
    required this.speedUnit,
    required this.basePrice,
    required this.billingCycle,
    required this.capacityType,
    required this.capacityValue,
    required this.description,
    required this.tier,
    required this.isActive,
    this.overagePrice = 0,
    this.maxSubscriptions = 0,
  });

  final String id;
  final String name;
  final String category;
  final double speedValue;
  final String speedUnit;
  final double basePrice;
  final String billingCycle;
  final String capacityType;
  final double capacityValue;
  final String description;
  final String tier;
  final bool isActive;
  final double overagePrice;
  final int maxSubscriptions;

  bool get isBusinessPackage {
    final t = tier.toLowerCase();
    final n = name.toLowerCase();
    final c = category.toLowerCase();
    return t == 'business' ||
        t == 'enterprise' ||
        t == 'pro' ||
        c == 'business' ||
        n.contains('biz') ||
        n.contains('business') ||
        n.contains('enterprise') ||
        n.contains('commercial') ||
        n.contains('office') ||
        n.contains('dedicated') ||
        n.contains('leased');
  }

  bool get isHomePackage => !isBusinessPackage;

  String get formattedSpeed {
    if (speedValue <= 0) return 'Speed unlisted';
    final val = speedValue % 1 == 0
        ? speedValue.toInt().toString()
        : speedValue.toStringAsFixed(1);
    final unit = speedUnit.isNotEmpty ? speedUnit : 'Mbps';
    return '$val $unit';
  }

  String get formattedPrice {
    if (basePrice <= 0) return 'Free / Promo';
    final val = basePrice % 1 == 0
        ? basePrice.toInt().toString()
        : basePrice.toStringAsFixed(2);
    final cycle = billingCycle.isNotEmpty ? billingCycle.toLowerCase() : 'mo';
    final cycleSuffix = switch (cycle) {
      'monthly' => '/mo',
      'weekly' => '/wk',
      'daily' => '/day',
      'yearly' => '/yr',
      _ => '/$cycle',
    };
    return 'KES $val$cycleSuffix';
  }

  factory IspPackageModel.fromJson(Map<String, dynamic> json) {
    String str(String key, [String def = '']) =>
        json[key] is String ? (json[key] as String).trim() : def;
    double numVal(String key) {
      final v = json[key];
      if (v is num && v.isFinite) return v.toDouble();
      return double.tryParse(v?.toString() ?? '') ?? 0;
    }

    final rawSpeed = str('speed');
    double speedVal = numVal('speed_value');
    String unit = str('speed_unit');
    if (speedVal <= 0 && rawSpeed.isNotEmpty) {
      final match = RegExp(r'([0-9]+(?:\.[0-9]+)?)\s*([a-zA-Z]+)?')
          .firstMatch(rawSpeed);
      if (match != null) {
        speedVal = double.tryParse(match.group(1) ?? '') ?? 0;
        unit = match.group(2) ?? 'Mbps';
      }
    }
    if (unit.isEmpty) unit = 'Mbps';

    final effectivePrice = numVal('price');
    final basePrice = numVal('base_price');
    final finalPrice = effectivePrice > 0 ? effectivePrice : basePrice;

    return IspPackageModel(
      id: str('id'),
      name: str('name', 'Internet Package'),
      category: str('category', 'pppoe'),
      speedValue: speedVal,
      speedUnit: unit,
      basePrice: finalPrice,
      billingCycle: str('billing_cycle', 'monthly'),
      capacityType: str('capacity_type', 'unlimited'),
      capacityValue: numVal('capacity_value'),
      description: str('description'),
      tier: str('tier', 'basic'),
      isActive: json['is_active'] != false,
      overagePrice: numVal('overage_price'),
      maxSubscriptions: (json['max_subscriptions'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'category': category,
    'speed_value': speedValue,
    'speed_unit': speedUnit,
    'base_price': basePrice,
    'billing_cycle': billingCycle,
    'capacity_type': capacityType,
    'capacity_value': capacityValue,
    'description': description,
    'tier': tier,
    'is_active': isActive,
    'overage_price': overagePrice,
  };

  /// 5 Standard Home internet starter templates.
  static List<Map<String, dynamic>> get standardHomeTemplates => [
    {
      'name': 'Bronze Home 10',
      'category': 'pppoe',
      'speed_value': 10.0,
      'speed_unit': 'Mbps',
      'base_price': 1500.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'home',
      'description': 'Unlimited fiber connection, social media, web browsing & standard streaming. Free WiFi router.',
    },
    {
      'name': 'Silver Home 20',
      'category': 'pppoe',
      'speed_value': 20.0,
      'speed_unit': 'Mbps',
      'base_price': 2500.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'home',
      'description': 'Smooth HD video streaming on multiple smart TVs, Zoom/Teams calls & quick downloads.',
    },
    {
      'name': 'Gold Home 50',
      'category': 'pppoe',
      'speed_value': 50.0,
      'speed_unit': 'Mbps',
      'base_price': 4000.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'home',
      'description': 'Ultra 4K streaming, zero-lag console/PC gaming, CCTV remote monitoring & connected smart homes.',
    },
    {
      'name': 'Diamond Home 100',
      'category': 'pppoe',
      'speed_value': 100.0,
      'speed_unit': 'Mbps',
      'base_price': 6500.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'home',
      'description': 'Heavy creator workflows, instant large file uploads, 8K streaming across whole household.',
    },
    {
      'name': 'Ultra Home 200',
      'category': 'pppoe',
      'speed_value': 200.0,
      'speed_unit': 'Mbps',
      'base_price': 9500.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'home',
      'description': 'Gigabit symmetrical fiber, priority routing, mesh WiFi support & VIP technical support.',
    },
  ];

  /// 5 Standard Business internet starter templates.
  static List<Map<String, dynamic>> get standardBusinessTemplates => [
    {
      'name': 'Biz Starter 30',
      'category': 'pppoe',
      'speed_value': 30.0,
      'speed_unit': 'Mbps',
      'base_price': 5000.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'business',
      'description': 'Designed for retail shops, cafes & small offices up to 10 staff. Dedicated bandwidth with 99.5% SLA.',
    },
    {
      'name': 'Biz Pro 50',
      'category': 'pppoe',
      'speed_value': 50.0,
      'speed_unit': 'Mbps',
      'base_price': 8500.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'business',
      'description': 'Priority corporate routing, 1 static IPv4 address included, VoIP support & 4-hour MTTR response.',
    },
    {
      'name': 'Biz Prime 100',
      'category': 'pppoe',
      'speed_value': 100.0,
      'speed_unit': 'Mbps',
      'base_price': 14000.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'business',
      'description': 'High-performance cloud connectivity, 2 static IPs, hosted servers & ERP sync with 99.7% uptime SLA.',
    },
    {
      'name': 'Enterprise Core 200',
      'category': 'pppoe',
      'speed_value': 200.0,
      'speed_unit': 'Mbps',
      'base_price': 24000.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'business',
      'description': 'Symmetric dedicated fiber, multi-office VPN, 24/7 dedicated account manager & NOC monitoring.',
    },
    {
      'name': 'Dedicated Leased Line 500',
      'category': 'pppoe',
      'speed_value': 500.0,
      'speed_unit': 'Mbps',
      'base_price': 48000.0,
      'billing_cycle': 'monthly',
      'capacity_type': 'unlimited',
      'tier': 'business',
      'description': '1:1 uncontended leased line, sub-10ms national latency, burstable to 1 Gbps & 99.9% uptime SLA.',
    },
  ];
}
