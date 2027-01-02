import 'package:dio/dio.dart';

class QuotationLineItem {
  const QuotationLineItem({
    required this.name,
    required this.description,
    required this.quantity,
    required this.unitName,
    required this.unitPrice,
    required this.amount,
    this.unitId = '',
  });

  final String name;
  final String description;
  final double quantity;
  final String unitName;
  final double unitPrice;
  final double amount;
  final String unitId;

  factory QuotationLineItem.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0;
    return QuotationLineItem(
      name: text('item').isEmpty ? 'Service item' : text('item'),
      description: text('description'),
      quantity: number('quantity'),
      unitName: text('unit_name').isNotEmpty
          ? text('unit_name')
          : text('unit_symbol'),
      unitPrice: number('unit_price'),
      amount: number('amount'),
      unitId: text('unit_id'),
    );
  }
}

class QuotationTopology {
  const QuotationTopology({
    this.title = '',
    this.nodes = const [],
    this.links = const [],
  });

  final String title;
  final List<QuotationTopologyNode> nodes;
  final List<QuotationTopologyLink> links;

  bool get isEmpty => nodes.isEmpty;

  Map<String, Object?> toJson() => {
    'title': title.trim(),
    'nodes': nodes.map((node) => node.toJson()).toList(growable: false),
    'links': links.map((link) => link.toJson()).toList(growable: false),
  };

  factory QuotationTopology.fromJson(Map<String, dynamic> json) {
    final rawNodes = json['nodes'];
    final rawLinks = json['links'];
    return QuotationTopology(
      title: '${json['title'] ?? ''}'.trim(),
      nodes: rawNodes is List
          ? rawNodes
                .whereType<Map>()
                .map(
                  (item) => QuotationTopologyNode.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const [],
      links: rawLinks is List
          ? rawLinks
                .whereType<Map>()
                .map(
                  (item) => QuotationTopologyLink.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

class QuotationTopologyNode {
  const QuotationTopologyNode({
    required this.id,
    required this.type,
    required this.label,
    required this.x,
    required this.y,
  });

  final String id;
  final String type;
  final String label;
  final double x;
  final double y;

  QuotationTopologyNode copyWith({String? label, double? x, double? y}) =>
      QuotationTopologyNode(
        id: id,
        type: type,
        label: label ?? this.label,
        x: x ?? this.x,
        y: y ?? this.y,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'label': label.trim(),
    'x': x,
    'y': y,
  };

  factory QuotationTopologyNode.fromJson(Map<String, dynamic> json) =>
      QuotationTopologyNode(
        id: '${json['id'] ?? ''}',
        type: '${json['type'] ?? 'other'}',
        label: '${json['label'] ?? 'Device'}',
        x: (json['x'] as num?)?.toDouble() ?? 0.5,
        y: (json['y'] as num?)?.toDouble() ?? 0.5,
      );
}

class QuotationTopologyLink {
  const QuotationTopologyLink({
    required this.from,
    required this.to,
    required this.type,
  });

  final String from;
  final String to;
  final String type;

  Map<String, Object?> toJson() => {'from': from, 'to': to, 'type': type};

  factory QuotationTopologyLink.fromJson(Map<String, dynamic> json) =>
      QuotationTopologyLink(
        from: '${json['from'] ?? ''}',
        to: '${json['to'] ?? ''}',
        type: '${json['type'] ?? 'wireless'}',
      );
}

class QuotationSummary {
  const QuotationSummary({
    required this.id,
    required this.requestId,
    required this.number,
    required this.companyName,
    this.companyPhone = '',
    this.companyEmail = '',
    this.companyAddress = '',
    this.issuerId = '',
    this.issuerRole = '',
    this.issuerUsername = '',
    this.customerId = '',
    required this.customerName,
    this.customerPhone = '',
    this.customerEmail = '',
    this.customerLocation = '',
    required this.currency,
    required this.status,
    required this.total,
    required this.createdAt,
    required this.items,
    required this.subtotal,
    required this.transport,
    required this.tax,
    required this.terms,
    required this.notes,
    required this.publicCode,
    this.expiresAt,
    this.paymentMethod = 'NONE',
    this.paymentDetails = const {},
    this.topology = const QuotationTopology(),
    this.downloadUrl,
    this.documentId,
  });

  final String id;
  final String requestId;
  final String number;
  final String companyName;
  final String companyPhone;
  final String companyEmail;
  final String companyAddress;
  final String issuerId;
  final String issuerRole;
  final String issuerUsername;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String customerEmail;
  final String customerLocation;
  final String currency;
  final String status;
  final double total;
  final DateTime? createdAt;
  final List<QuotationLineItem> items;
  final double subtotal;
  final double transport;
  final double tax;
  final List<String> terms;
  final String notes;
  final String publicCode;
  final DateTime? expiresAt;
  final String paymentMethod;
  final Map<String, String> paymentDetails;
  final QuotationTopology topology;
  final String? downloadUrl;
  final String? documentId;

  bool get isRespondable =>
      const {'finalized', 'sent', 'viewed'}.contains(status.toLowerCase());

  bool get isAccepted => status.toLowerCase() == 'accepted';

  bool get isExpired =>
      status.toLowerCase() == 'expired' ||
      (expiresAt != null && !expiresAt!.isAfter(DateTime.now()));

  bool canEdit(String? currentUserId) {
    if (currentUserId == null || currentUserId.isEmpty) return false;
    if (issuerId != currentUserId) return false;
    if (const {
      'accepted',
      'rejected',
      'expired',
    }.contains(status.toLowerCase())) {
      return false;
    }
    return !isExpired;
  }

  static String maskPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    var d = digits;
    if (d.startsWith('0') && d.length == 10) {
      d = '254${d.substring(1)}';
    }
    if (d.length >= 10) {
      const prefixLen = 7;
      const suffixLen = 3;
      if (d.length >= prefixLen + suffixLen) {
        return '${d.substring(0, prefixLen)}XXXX${d.substring(d.length - suffixLen)}';
      }
    }
    if (d.length >= 6) {
      return '${d.substring(0, 3)}XXXX${d.substring(d.length - 2)}';
    }
    return d.isNotEmpty
        ? '${d.substring(0, d.length ~/ 2)}XXXX'
        : '';
  }

  String get displayCustomerPhone {
    if (isAccepted) {
      return customerPhone.isNotEmpty ? customerPhone : 'N/A';
    }
    final masked = maskPhone(customerPhone);
    return masked.isNotEmpty
        ? masked
        : 'Contact shared after request acceptance';
  }

  String get displayCompanyPhone {
    if (isAccepted) {
      return companyPhone.isNotEmpty ? companyPhone : 'N/A';
    }
    final masked = maskPhone(companyPhone);
    return masked.isNotEmpty
        ? masked
        : 'Contact shared after request acceptance';
  }

  String get shareUrl {
    if (publicCode.isNotEmpty) {
      return 'https://ispilo.co.ke/quotation/$publicCode';
    }
    return '';
  }

  factory QuotationSummary.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0;
    final rawItems = json['items'];
    final rawTerms = json['terms'];
    final created = json['created_at'];
    final expires = json['expires_at'];
    final rawPaymentDetails = json['payment_details'];
    final rawTopology = json['topology'];

    final doc = json['document'];
    final docMap = doc is Map ? Map<String, dynamic>.from(doc) : null;
    final dlUrl = docMap != null && docMap['download_url'] is String
        ? (docMap['download_url'] as String).trim()
        : (json['download_url'] is String
              ? (json['download_url'] as String).trim()
              : null);
    final docId = docMap != null && docMap['id'] is String
        ? (docMap['id'] as String).trim()
        : null;

    return QuotationSummary(
      id: text('id'),
      requestId: text('request_id'),
      number: text('quotation_number'),
      companyName: text('company_name').isEmpty
          ? 'Provider quotation'
          : text('company_name'),
      companyPhone: text('company_phone'),
      companyEmail: text('company_email'),
      companyAddress: text('company_address'),
      issuerId: text('issuer_id'),
      issuerRole: text('issuer_role'),
      issuerUsername: text('issuer_username'),
      customerId: text('customer_id'),
      customerName: text('customer_name').isEmpty
          ? 'Customer'
          : text('customer_name'),
      customerPhone: text('customer_phone'),
      customerEmail: text('customer_email'),
      customerLocation: text('customer_location'),
      currency: text('currency').isEmpty ? 'KES' : text('currency'),
      status: text('status').toLowerCase(),
      total: number('total_amount'),
      createdAt: created is String ? DateTime.tryParse(created) : null,
      items: rawItems is List
          ? rawItems
                .whereType<Map>()
                .map(
                  (item) => QuotationLineItem.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const [],
      subtotal: number('subtotal'),
      transport: number('transport_amount'),
      tax: number('tax_amount'),
      terms: rawTerms is List
          ? rawTerms.whereType<String>().toList(growable: false)
          : const [],
      notes: text('notes'),
      publicCode: text('public_code'),
      expiresAt: expires is String ? DateTime.tryParse(expires) : null,
      paymentMethod: text('payment_method').isEmpty
          ? 'NONE'
          : text('payment_method').toUpperCase(),
      paymentDetails: rawPaymentDetails is Map
          ? rawPaymentDetails.map((key, value) => MapEntry('$key', '$value'))
          : const {},
      topology: rawTopology is Map
          ? QuotationTopology.fromJson(Map<String, dynamic>.from(rawTopology))
          : const QuotationTopology(),
      downloadUrl: dlUrl?.isNotEmpty == true ? dlUrl : null,
      documentId: docId?.isNotEmpty == true ? docId : null,
    );
  }
}

class QuotationsUnavailable implements Exception {
  const QuotationsUnavailable([String? message])
    : message = message ?? 'Could not reach quotations right now.';

  final String message;

  @override
  String toString() => message;
}

class QuotationUnit {
  const QuotationUnit({
    required this.id,
    required this.name,
    required this.symbol,
    required this.singularName,
    required this.pluralName,
  });

  final String id;
  final String name;
  final String symbol;
  final String singularName;
  final String pluralName;

  factory QuotationUnit.fromJson(Map<String, dynamic> json) => QuotationUnit(
    id: json['id'] is String ? (json['id'] as String).trim() : '',
    name: json['name'] is String ? (json['name'] as String).trim() : '',
    symbol: json['symbol'] is String ? (json['symbol'] as String).trim() : '',
    singularName: json['singular_name'] is String
        ? (json['singular_name'] as String).trim()
        : '',
    pluralName: json['plural_name'] is String
        ? (json['plural_name'] as String).trim()
        : '',
  );
}

class QuotationTarget {
  const QuotationTarget({
    required this.requestId,
    required this.customerId,
    this.customerName = '',
    this.customerUsername = '',
    required this.serviceType,
    required this.county,
    required this.town,
    this.latitude,
    this.longitude,
    required this.status,
    required this.requesterRole,
  });

  final String requestId;
  final String customerId;
  final String customerName;
  final String customerUsername;
  final String serviceType;
  final String county;
  final String town;
  final double? latitude;
  final double? longitude;
  final String status;
  final String requesterRole;

  String get label {
    final location = [
      town,
      county,
    ].where((value) => value.isNotEmpty).join(', ');
    final customer = displayCustomer;
    final service = location.isEmpty ? serviceType : '$serviceType · $location';
    return '$customer · $service · Job #$shortRequestId';
  }

  String get shortRequestId => requestId.length <= 12
      ? requestId
      : '${requestId.substring(0, 8)}…${requestId.substring(requestId.length - 4)}';

  String get displayCustomer {
    if (customerUsername.isNotEmpty) {
      return customerUsername.startsWith('@')
          ? customerUsername
          : '@$customerUsername';
    }
    if (customerName.isNotEmpty) return customerName;
    final shortCustomer = customerId.length <= 12
        ? customerId
        : '${customerId.substring(0, 8)}…${customerId.substring(customerId.length - 4)}';
    return 'Account #$shortCustomer';
  }

  factory QuotationTarget.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    final rawCustomer = json['customer'] ?? json['requester'] ?? json['user'];
    final customer = rawCustomer is Map
        ? Map<String, dynamic>.from(rawCustomer)
        : const <String, dynamic>{};
    String customerText(String key) =>
        customer[key] is String ? (customer[key] as String).trim() : '';
    return QuotationTarget(
      requestId: text('id'),
      customerId: text('customer_id'),
      customerName: [
        text('customer_name'),
        text('requester_name'),
        text('client_name'),
        text('user_name'),
        customerText('display_name'),
        customerText('name'),
      ].firstWhere((value) => value.isNotEmpty, orElse: () => ''),
      customerUsername: [
        text('customer_username'),
        text('requester_username'),
        text('username'),
        customerText('username'),
      ].firstWhere((value) => value.isNotEmpty, orElse: () => ''),
      serviceType: text('service_type').isEmpty
          ? 'Customer request'
          : text('service_type'),
      county: text('county'),
      town: text('town'),
      latitude: json['latitude'] is num
          ? (json['latitude'] as num).toDouble()
          : double.tryParse(json['latitude']?.toString() ?? ''),
      longitude: json['longitude'] is num
          ? (json['longitude'] as num).toDouble()
          : double.tryParse(json['longitude']?.toString() ?? ''),
      status: text('status').toLowerCase(),
      requesterRole: text('requester_role').toLowerCase(),
    );
  }
}

class QuotationDraftItem {
  const QuotationDraftItem({
    required this.name,
    required this.unitId,
    required this.quantity,
    required this.unitPrice,
    this.description = '',
  });

  final String name;
  final String description;
  final String unitId;
  final double quantity;
  final double unitPrice;

  Map<String, Object?> toJson() => {
    'item': name.trim(),
    'description': description.trim(),
    'unit_id': unitId,
    'quantity': quantity,
    'unit_price': unitPrice,
  };
}

class QuotationRepository {
  QuotationRepository(this._dio);

  final Dio _dio;

  Future<List<QuotationSummary>> list({String? status}) async {
    try {
      final response = await _dio.get<Object?>(
        '/quotations',
        queryParameters: {
          'limit': 50,
          if (status != null && status.trim().isNotEmpty) 'status': status,
        },
      );
      final data = _data(response.data);
      if (data is! List) throw const QuotationsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) =>
                QuotationSummary.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<QuotationSummary> get(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/quotations/${Uri.encodeComponent(id)}',
      );
      final data = _data(response.data);
      if (data is! Map) throw const QuotationsUnavailable();
      return QuotationSummary.fromJson(Map<String, dynamic>.from(data));
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<QuotationSummary> getPublicByCode(String code) async {
    final clean = code.trim().replaceAll('?', '');
    if (clean.isEmpty) throw const QuotationsUnavailable();
    try {
      final response = await _dio.get<Object?>(
        '/public/quotations/${Uri.encodeComponent(clean)}',
      );
      final raw = response.data;
      final inner = raw is Map && raw['data'] is Map ? raw['data'] as Map : raw;
      if (inner is! Map || inner.isEmpty) throw const QuotationsUnavailable();
      return QuotationSummary.fromJson(Map<String, dynamic>.from(inner));
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<List<int>> downloadPublicPdfByCode(String code) async {
    final clean = code.trim().replaceAll('?', '');
    if (clean.isEmpty) throw const QuotationsUnavailable();
    try {
      final response = await _dio.get<List<int>>(
        '/public/quotations/${Uri.encodeComponent(clean)}/pdf',
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const QuotationsUnavailable();
      }
      return bytes;
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<List<int>> downloadPdf(QuotationSummary quotation) async {
    try {
      String endpoint;
      if (quotation.downloadUrl != null && quotation.downloadUrl!.isNotEmpty) {
        endpoint = quotation.downloadUrl!;
        if (endpoint.startsWith('/api/v1')) {
          endpoint = endpoint.substring(7);
        }
      } else if (quotation.documentId != null &&
          quotation.documentId!.isNotEmpty) {
        endpoint =
            '/documents/${Uri.encodeComponent(quotation.documentId!)}/download';
      } else if (quotation.publicCode.isNotEmpty) {
        endpoint =
            '/public/quotations/${Uri.encodeComponent(quotation.publicCode)}/pdf';
      } else {
        throw const QuotationsUnavailable();
      }
      final response = await _dio.get<List<int>>(
        endpoint,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const QuotationsUnavailable();
      }
      return bytes;
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<void> respond(String id, String status) async {
    try {
      await _dio.post<Object?>(
        '/quotations/${Uri.encodeComponent(id)}/respond',
        data: {'status': status},
      );
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<List<QuotationUnit>> listUnits({String query = ''}) async {
    try {
      final response = await _dio.get<Object?>(
        '/quotation-units',
        queryParameters: {
          'limit': 50,
          if (query.trim().isNotEmpty) 'q': query.trim(),
        },
      );
      final data = _data(response.data);
      if (data is! List) throw const QuotationsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) => QuotationUnit.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.id.isNotEmpty && item.name.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<QuotationUnit> createUnit({
    required String name,
    required String singularName,
    required String pluralName,
    required String symbol,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/quotation-units',
        data: {
          'name': name.trim(),
          'singular_name': singularName.trim(),
          'plural_name': pluralName.trim(),
          'symbol': symbol.trim(),
        },
      );
      final data = _data(response.data);
      if (data is! Map) throw const QuotationsUnavailable();
      return QuotationUnit.fromJson(Map<String, dynamic>.from(data));
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<List<QuotationTarget>> listTargets(String role) async {
    final endpoint = role == 'technician'
        ? '/my/technician-jobs'
        : '/my/isp-jobs';
    try {
      final response = await _dio.get<Object?>(endpoint);
      Object? data = _data(response.data);
      if (data is Map) data = data['requests'];
      if (data is! List) throw const QuotationsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) => QuotationTarget.fromJson(Map<String, dynamic>.from(item)),
          )
          .where(
            (item) =>
                item.requestId.isNotEmpty &&
                item.customerId.isNotEmpty &&
                item.requesterRole == 'customer',
          )
          .toList(growable: false);
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<QuotationSummary> create({
    required String customerId,
    required String requestId,
    required String idempotencyKey,
    required List<QuotationDraftItem> items,
    String customerName = '',
    String customerPhone = '',
    String customerEmail = '',
    String customerLocation = '',
    String companyLogoUrl = '',
    double transportAmount = 0,
    String currency = 'KES',
    List<String> terms = const [],
    String notes = '',
    String paymentMethod = 'NONE',
    Map<String, String> paymentDetails = const {},
    DateTime? expiresAt,
    QuotationTopology topology = const QuotationTopology(),
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/quotations',
        data: {
          'customer_id': customerId,
          'request_id': requestId,
          if (customerName.trim().isNotEmpty)
            'customer_name': customerName.trim(),
          if (customerPhone.trim().isNotEmpty)
            'customer_phone': customerPhone.trim(),
          if (customerEmail.trim().isNotEmpty)
            'customer_email': customerEmail.trim(),
          if (customerLocation.trim().isNotEmpty)
            'customer_location': customerLocation.trim(),
          if (companyLogoUrl.trim().isNotEmpty)
            'company_logo_url': companyLogoUrl.trim(),
          'currency': currency,
          'items': items.map((item) => item.toJson()).toList(growable: false),
          'transport_amount': transportAmount,
          'payment_method': paymentMethod,
          if (paymentDetails.isNotEmpty) 'payment_details': paymentDetails,
          'terms': terms,
          'notes': notes.trim(),
          if (expiresAt != null)
            'expires_at': expiresAt.toUtc().toIso8601String(),
          if (!topology.isEmpty) 'topology': topology.toJson(),
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final data = _data(response.data);
      final quotation = data is Map ? data['quotation'] : null;
      if (quotation is! Map) throw const QuotationsUnavailable();
      return QuotationSummary.fromJson(Map<String, dynamic>.from(quotation));
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<QuotationSummary> update({
    required String id,
    required String customerId,
    required String requestId,
    required List<QuotationDraftItem> items,
    String customerName = '',
    String customerPhone = '',
    String customerEmail = '',
    String customerLocation = '',
    String companyLogoUrl = '',
    double transportAmount = 0,
    String currency = 'KES',
    List<String> terms = const [],
    String notes = '',
    String paymentMethod = 'NONE',
    Map<String, String> paymentDetails = const {},
    DateTime? expiresAt,
    QuotationTopology topology = const QuotationTopology(),
  }) async {
    try {
      final response = await _dio.put<Object?>(
        '/quotations/${Uri.encodeComponent(id)}',
        data: {
          'customer_id': customerId,
          'request_id': requestId,
          if (customerName.trim().isNotEmpty)
            'customer_name': customerName.trim(),
          if (customerPhone.trim().isNotEmpty)
            'customer_phone': customerPhone.trim(),
          if (customerEmail.trim().isNotEmpty)
            'customer_email': customerEmail.trim(),
          if (customerLocation.trim().isNotEmpty)
            'customer_location': customerLocation.trim(),
          if (companyLogoUrl.trim().isNotEmpty)
            'company_logo_url': companyLogoUrl.trim(),
          'currency': currency,
          'items': items.map((item) => item.toJson()).toList(growable: false),
          'transport_amount': transportAmount,
          'payment_method': paymentMethod,
          if (paymentDetails.isNotEmpty) 'payment_details': paymentDetails,
          'terms': terms,
          'notes': notes.trim(),
          if (expiresAt != null)
            'expires_at': expiresAt.toUtc().toIso8601String(),
          'topology': topology.toJson(),
        },
      );
      final data = _data(response.data);
      final quotation = data is Map ? data['quotation'] : null;
      if (quotation is! Map) throw const QuotationsUnavailable();
      return QuotationSummary.fromJson(Map<String, dynamic>.from(quotation));
    } on DioException {
      throw const QuotationsUnavailable();
    }
  }

  Future<WatermarkUnlockStatus> getWatermarkUnlockStatus(
    String quotationId,
  ) async {
    try {
      final response = await _dio.get<Object?>(
        '/quotations/${Uri.encodeComponent(quotationId)}/watermark-unlock',
      );
      final data = _data(response.data);
      if (data is! Map) throw const QuotationsUnavailable();
      return WatermarkUnlockStatus.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      final msg = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw QuotationsUnavailable(
        msg != null && msg.trim().isNotEmpty ? msg.trim() : null,
      );
    }
  }

  Future<WatermarkUnlockStatus> payWatermarkUnlock(
    String quotationId, {
    required String phone,
    String plan = 'single',
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/quotations/${Uri.encodeComponent(quotationId)}/watermark-unlock',
        data: {'phone': phone.trim(), 'plan': plan},
      );
      final data = _data(response.data);
      if (data is! Map) throw const QuotationsUnavailable();
      return WatermarkUnlockStatus.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      final msg = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw QuotationsUnavailable(
        msg != null && msg.trim().isNotEmpty ? msg.trim() : null,
      );
    }
  }

  Future<WatermarkUnlockStatus> redeemWatermarkCredit(
    String quotationId,
  ) => payWatermarkUnlock(quotationId, phone: '', plan: 'use_credit');

  Future<List<int>> downloadCleanPdf(QuotationSummary quotation) async {
    try {
      final response = await _dio.get<List<int>>(
        '/quotations/${Uri.encodeComponent(quotation.id)}/pdf-clean',
        options: Options(responseType: ResponseType.bytes),
      );
      return response.data ?? const <int>[];
    } on DioException catch (error) {
      final msg = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw QuotationsUnavailable(
        msg != null && msg.trim().isNotEmpty ? msg.trim() : null,
      );
    }
  }

  Object? _data(Object? raw) => raw is Map ? raw['data'] : null;
}

class WatermarkUnlockStatus {
  const WatermarkUnlockStatus({
    required this.unlocked,
    required this.status,
    required this.amountKes,
    this.plan = 'single',
    this.downloadCount = 0,
    this.creditsRemaining = 0,
    this.singlePriceKes = 30,
    this.packPriceKes = 50,
    this.packCredits = 2,
    this.phone = '',
    this.promptMessage = '',
  });

  final bool unlocked;
  final String status;
  final int amountKes;
  final String plan;
  final int downloadCount;
  final int creditsRemaining;
  final int singlePriceKes;
  final int packPriceKes;
  final int packCredits;
  final String phone;
  final String promptMessage;

  factory WatermarkUnlockStatus.fromJson(Map<String, dynamic> json) {
    return WatermarkUnlockStatus(
      unlocked: json['unlocked'] == true,
      status: (json['status'] ?? 'none').toString(),
      amountKes: (json['amount_kes'] as num?)?.toInt() ?? 30,
      plan: (json['plan'] ?? 'single').toString(),
      downloadCount: (json['download_count'] as num?)?.toInt() ?? 0,
      creditsRemaining: (json['credits_remaining'] as num?)?.toInt() ?? 0,
      singlePriceKes: (json['single_price_kes'] as num?)?.toInt() ?? 30,
      packPriceKes: (json['pack_price_kes'] as num?)?.toInt() ?? 50,
      packCredits: (json['pack_credits'] as num?)?.toInt() ?? 2,
      phone: (json['phone'] ?? '').toString(),
      promptMessage: (json['prompt_message'] ?? '').toString(),
    );
  }
}
