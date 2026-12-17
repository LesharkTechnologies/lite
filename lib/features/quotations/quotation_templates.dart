import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class QuotationTemplateItem {
  const QuotationTemplateItem({
    required this.name,
    this.description = '',
    this.quantity = 1,
    this.unitPrice = 0,
  });

  final String name;
  final String description;
  final double quantity;
  final double unitPrice;

  Map<String, dynamic> toJson() => {
    'name': name,
    'description': description,
    'quantity': quantity,
    'unit_price': unitPrice,
  };

  factory QuotationTemplateItem.fromJson(Map<String, dynamic> json) =>
      QuotationTemplateItem(
        name: '${json['name'] ?? ''}'.trim(),
        description: '${json['description'] ?? ''}'.trim(),
        quantity: (json['quantity'] as num?)?.toDouble() ?? 1,
        unitPrice: (json['unit_price'] as num?)?.toDouble() ?? 0,
      );
}

class QuotationTemplateKit {
  const QuotationTemplateKit({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.items,
    this.transport = 0,
    this.isBuiltIn = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<QuotationTemplateItem> items;
  final double transport;
  final bool isBuiltIn;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'transport': transport,
    'items': items.map((e) => e.toJson()).toList(),
  };

  factory QuotationTemplateKit.fromJson(Map<String, dynamic> json) =>
      QuotationTemplateKit(
        id: '${json['id'] ?? ''}',
        title: '${json['title'] ?? ''}',
        subtitle: '${json['subtitle'] ?? ''}',
        transport: (json['transport'] as num?)?.toDouble() ?? 0,
        items: (json['items'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (e) => QuotationTemplateItem.fromJson(
                Map<String, dynamic>.from(e),
              ),
            )
            .where((item) => item.name.isNotEmpty)
            .toList(),
      );
}

/// Persists reusable quotation kits and line items locally while providing
/// ready-made Kenyan fiber & wireless starter kits.
abstract final class QuotationTemplateStore {
  static const _kitsKey = 'quotation.custom_kits.v1';
  static const _savedItemsKey = 'quotation.saved_line_items.v1';

  static const List<QuotationTemplateKit> builtInKits = [
    QuotationTemplateKit(
      id: 'kit_home_fiber',
      title: 'Standard Home Fiber Kit',
      subtitle: 'Router + 100m Drop Cable + Splicing + Labor',
      transport: 500,
      isBuiltIn: true,
      items: [
        QuotationTemplateItem(
          name: 'Dual-Band Wi-Fi ONT Router',
          description: 'Supply and configuration of dual-band fiber router',
          quantity: 1,
          unitPrice: 3500,
        ),
        QuotationTemplateItem(
          name: 'FTTH Drop Cable (100m)',
          description: 'Outdoor armored fiber drop cable & clips',
          quantity: 1,
          unitPrice: 1800,
        ),
        QuotationTemplateItem(
          name: 'Fiber Splicing & Patch Cord',
          description: 'Fusion splicing, termination box & SC/APC patch cord',
          quantity: 1,
          unitPrice: 1200,
        ),
        QuotationTemplateItem(
          name: 'Installation & Speed Verification',
          description: 'Technician labor, Wi-Fi setup & speed test sign-off',
          quantity: 1,
          unitPrice: 1500,
        ),
      ],
    ),
    QuotationTemplateKit(
      id: 'kit_business_ap',
      title: 'Business Fiber + Wi-Fi AP Kit',
      subtitle: 'Enterprise Router + Ceiling AP + Cat6 Cabling + Setup',
      transport: 1000,
      isBuiltIn: true,
      items: [
        QuotationTemplateItem(
          name: 'Enterprise Gigabit Router',
          description: 'MikroTik / business-grade router with VLAN & QoS',
          quantity: 1,
          unitPrice: 8500,
        ),
        QuotationTemplateItem(
          name: 'Ceiling Wi-Fi Access Point',
          description: 'High-capacity dual-band PoE access point',
          quantity: 1,
          unitPrice: 9500,
        ),
        QuotationTemplateItem(
          name: 'Cat6 Structured Cabling',
          description: 'Pure copper Cat6 run with RJ45 terminations',
          quantity: 40,
          unitPrice: 120,
        ),
        QuotationTemplateItem(
          name: 'Installation & Network Commissioning',
          description: 'Mounting, cabling, security & multi-device testing',
          quantity: 1,
          unitPrice: 3500,
        ),
      ],
    ),
    QuotationTemplateKit(
      id: 'kit_wireless_ptp',
      title: 'Outdoor Wireless CPE Link Kit',
      subtitle: 'Outdoor CPE Dish + Mast Pole + Cat6 + Alignment',
      transport: 800,
      isBuiltIn: true,
      items: [
        QuotationTemplateItem(
          name: '5GHz Outdoor Wireless CPE',
          description: 'High-gain outdoor station with PoE injector',
          quantity: 1,
          unitPrice: 7500,
        ),
        QuotationTemplateItem(
          name: 'Mounting Pole & Bracket Kit',
          description: 'Galvanized mast, wall brackets & anchor bolts',
          quantity: 1,
          unitPrice: 1800,
        ),
        QuotationTemplateItem(
          name: 'Outdoor Shielded Cat6 Cable',
          description: 'UV-resistant outdoor Ethernet run',
          quantity: 25,
          unitPrice: 140,
        ),
        QuotationTemplateItem(
          name: 'Alignment & Indoor Router Setup',
          description: 'Tower alignment, signal tuning & indoor Wi-Fi setup',
          quantity: 1,
          unitPrice: 2000,
        ),
      ],
    ),
  ];

  static Future<List<QuotationTemplateKit>> loadKits() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kitsKey);
    final custom = <QuotationTemplateKit>[];
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          for (final item in list.whereType<Map>()) {
            final parsed = QuotationTemplateKit.fromJson(
              Map<String, dynamic>.from(item),
            );
            if (parsed.title.isNotEmpty && parsed.items.isNotEmpty) {
              custom.add(parsed);
            }
          }
        }
      } catch (_) {}
    }
    return [...custom, ...builtInKits];
  }

  static Future<void> saveCustomKit(QuotationTemplateKit kit) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = (await loadKits()).where((k) => !k.isBuiltIn).toList();
    existing.insert(0, kit);
    if (existing.length > 15) existing.removeRange(15, existing.length);
    await prefs.setString(
      _kitsKey,
      jsonEncode(existing.map((e) => e.toJson()).toList()),
    );
  }

  static Future<List<QuotationTemplateItem>> loadSavedItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_savedItemsKey);
    final result = <QuotationTemplateItem>[];
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          for (final item in list.whereType<Map>()) {
            final parsed = QuotationTemplateItem.fromJson(
              Map<String, dynamic>.from(item),
            );
            if (parsed.name.isNotEmpty) result.add(parsed);
          }
        }
      } catch (_) {}
    }
    if (result.isEmpty) {
      return const [
        QuotationTemplateItem(
          name: 'Dual-Band Wi-Fi Router',
          description: 'Customer premises Wi-Fi router',
          quantity: 1,
          unitPrice: 3500,
        ),
        QuotationTemplateItem(
          name: 'Fiber Drop Cable (100m)',
          description: 'FTTH outdoor drop cable',
          quantity: 1,
          unitPrice: 1800,
        ),
        QuotationTemplateItem(
          name: 'Fiber Splicing & Termination',
          description: 'Fusion splice + patch cord',
          quantity: 1,
          unitPrice: 1200,
        ),
        QuotationTemplateItem(
          name: 'Installation Labor',
          description: 'On-site installation & testing',
          quantity: 1,
          unitPrice: 1500,
        ),
      ];
    }
    return result;
  }

  static Future<void> saveLineItem(QuotationTemplateItem item) async {
    if (item.name.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final items = List<QuotationTemplateItem>.from(await loadSavedItems());
    items.removeWhere(
      (e) => e.name.toLowerCase() == item.name.trim().toLowerCase(),
    );
    items.insert(0, item);
    if (items.length > 25) items.removeRange(25, items.length);
    await prefs.setString(
      _savedItemsKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }
}
