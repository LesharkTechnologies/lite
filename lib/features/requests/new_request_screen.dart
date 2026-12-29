import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/app_providers.dart';
import '../../core/location/live_location_service.dart';
import '../../core/security/input_validators.dart';
import '../../features/auth/providers.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/county_picker_sheet.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import 'data/job_request_repository.dart';
import 'providers.dart';
import '../discovery/providers.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../../core/security/url_allowlist.dart';

class NewRequestScreen extends ConsumerWidget {
  const NewRequestScreen({
    super.key,
    this.targetIspId,
    this.targetTechnicianId,
    this.installation = false,
  });

  final String? targetIspId;
  final String? targetTechnicianId;
  final bool installation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(hasSessionProvider);
    return session.when(
      loading: () => const _RequestGateLoading(),
      error: (_, _) => _RequestAuthGate(
        targetIspId: targetIspId,
        targetTechnicianId: targetTechnicianId,
        installation: installation,
      ),
      data: (hasSession) => !hasSession
          ? _RequestAuthGate(
              targetIspId: targetIspId,
              targetTechnicianId: targetTechnicianId,
              installation: installation,
            )
          : ref
                .watch(sessionRoleProvider)
                .when(
                  loading: () => const _RequestGateLoading(),
                  error: (_, _) => const _RequestRoleGate(role: null),
                  data: (role) =>
                      (role == 'customer' ||
                          role == 'isp' ||
                          role == 'technician')
                      ? _RequestWizard(
                          targetIspId: targetIspId,
                          targetTechnicianId: targetTechnicianId,
                          installation: installation,
                        )
                      : _RequestRoleGate(role: role),
                ),
    );
  }
}

class _RequestRoleGate extends StatelessWidget {
  const _RequestRoleGate({required this.role});

  final String? role;

  @override
  Widget build(BuildContext context) {
    final knownRole = role != null && role!.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('New request'),
      ),
      body: SystemStateView(
        variant: SystemStateVariant.noAccess,
        statusLabel: knownRole
            ? 'Customer account required'
            : 'Account unavailable',
        title: knownRole
            ? 'Service requests start from a customer account'
            : 'We couldn’t verify this account',
        body: knownRole
            ? 'Your ${role!} account cannot create a customer service request. Switch to a customer account to continue.'
            : 'Return home and try again after your account finishes loading.',
        primaryLabel: role == 'technician'
            ? 'Open technician workspace'
            : role == 'isp'
            ? 'Open ISP workspace'
            : 'Back to home',
        onPrimary: () => context.go(
          role == 'technician'
              ? '/technician'
              : role == 'isp'
              ? '/isp'
              : '/',
        ),
      ),
    );
  }
}

class _RequestAuthGate extends ConsumerWidget {
  const _RequestAuthGate({
    this.targetIspId,
    this.targetTechnicianId,
    required this.installation,
  });

  final String? targetIspId;
  final String? targetTechnicianId;
  final bool installation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('New request'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.shadow.withValues(alpha: 0.10),
                        blurRadius: 22,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.edit_location_alt_outlined,
                    color: scheme.onPrimaryContainer,
                    size: 34,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'A request starts with you.',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Sign in to save the details, compare provider replies, and keep track of what happens next.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  width: double.infinity,
                  height: AppSizes.primaryButton,
                  child: FilledButton.icon(
                    onPressed: () {
                      ref
                          .read(authContinuationProvider.notifier)
                          .requestAfterSignIn(
                            ispId: targetIspId,
                            technicianId: targetTechnicianId,
                            installation: installation,
                          );
                      context.push('/sign-in');
                    },
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Sign in to continue'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  onPressed: () => continueBrowsingAsGuest(
                    context,
                    ref,
                    next: targetTechnicianId != null
                        ? '/technicians/${Uri.encodeQueryComponent(targetTechnicianId!)}'
                        : targetIspId != null
                        ? '/isps/${Uri.encodeQueryComponent(targetIspId!)}'
                        : '/',
                  ),
                  child: const Text('Keep browsing as a guest'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestWizard extends ConsumerStatefulWidget {
  const _RequestWizard({
    this.targetIspId,
    this.targetTechnicianId,
    required this.installation,
  });

  final String? targetIspId;
  final String? targetTechnicianId;
  final bool installation;

  @override
  ConsumerState<_RequestWizard> createState() => _RequestWizardState();
}

class _RequestWizardState extends ConsumerState<_RequestWizard> {
  final _formKey = GlobalKey<FormState>();
  final _county = TextEditingController();
  final _town = TextEditingController();
  final _village = TextEditingController();
  final _building = TextEditingController();
  final _landmark = TextEditingController();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  bool _sharePreciseLocation = false;
  final _notes = TextEditingController();
  final _budget = TextEditingController();

  static const Map<String, Map<String, dynamic>> catalog = {
    'internet_installation': {
      'label': 'Internet installation',
      'subtypes': [
        'Home internet',
        'Business internet',
        'Apartment / building internet',
        'Dedicated internet',
        'Temporary internet',
      ],
      'fields': {
        'preferred_speed_mbps': 'speed',
        'connection_type': ['Fiber', 'Wireless', 'Starlink', 'Not sure'],
        'number_of_users': 'number',
        'installation_details': 'text',
      },
    },
    'wifi_setup': {
      'label': 'Wi-Fi setup',
      'subtypes': [
        'New router setup',
        'Wi-Fi password / security setup',
        'Mesh Wi-Fi setup',
        'Guest Wi-Fi / Hotspot setup',
        'Wi-Fi coverage optimization',
        'Access point setup',
      ],
      'fields': {
        'router_brand': 'text',
        'number_of_devices': 'number',
        'setup_details': 'text',
      },
    },
    'network_extension': {
      'label': 'Network extension',
      'subtypes': [
        'Extend Wi-Fi coverage',
        'Building-to-building link',
        'Outdoor access point',
        'Ethernet cabling',
        'Fiber extension',
        'Mesh network extension',
      ],
      'fields': {
        'distance': 'decimal',
        'distance_unit': ['Meters', 'Kilometers'],
        'connection_method': [
          'Wi-Fi',
          'Ethernet',
          'Fiber',
          'Wireless point-to-point',
          'Not sure',
        ],
        'site_details': 'text',
      },
    },
    'internet_repair': {
      'label': 'Internet repair',
      'subtypes': [
        'No internet connection',
        'Slow internet',
        'Intermittent disconnections',
        'Weak Wi-Fi signal',
        'Router / ONU fault',
        'Fiber cable damage',
        'Other fault',
      ],
      'fields': {
        'existing_provider': 'text',
        'issue_started': 'text',
        'fault_description': 'text',
      },
    },
    'cctv_installation': {
      'label': 'CCTV installation',
      'subtypes': [
        'New CCTV installation',
        'Additional camera installation',
        'CCTV repair',
        'Remote viewing setup',
        'DVR / NVR configuration',
        'Camera relocation',
      ],
      'fields': {
        'number_of_cameras': 'number',
        'camera_type': ['IP', 'Analog', 'Not sure'],
        'installation_environment': ['Indoor', 'Outdoor', 'Both'],
        'installation_details': 'text',
      },
    },
    'fiber_splicing': {
      'label': 'Fiber splicing',
      'subtypes': [
        'Fiber cable joining',
        'Fiber termination',
        'Fiber fault repair',
        'Fiber testing (OTDR)',
        'Fiber patch panel setup',
        'Fiber cable extension',
      ],
      'fields': {
        'fiber_type': ['Single-mode', 'Multi-mode', 'Not sure'],
        'number_of_cores': 'number',
        'work_description': 'text',
      },
    },
    'site_survey': {
      'label': 'Site survey',
      'subtypes': [
        'Internet coverage survey',
        'Fiber route survey',
        'Point-to-point link survey',
        'Wi-Fi coverage survey',
        'CCTV site assessment',
      ],
      'fields': {
        'property_type': [
          'Home',
          'Business',
          'Apartment',
          'Commercial building',
          'Outdoor site',
          'Other',
        ],
        'survey_purpose': 'text',
        'site_description': 'text',
      },
    },
    'router_configuration': {
      'label': 'Router configuration',
      'subtypes': [
        'PPPoE configuration',
        'Hotspot configuration',
        'Router security / Firewall',
        'Load balancing / Failover',
        'Port forwarding / VPN',
        'VLAN / Network setup',
        'Firmware update',
      ],
      'fields': {
        'router_brand': 'text',
        'configuration_required': 'text',
        'existing_network_details': 'text',
      },
    },
    'other_connectivity_help': {
      'label': 'Other connectivity help',
      'subtypes': [
        'Network troubleshooting',
        'Device connectivity',
        'Network consultation',
        'Other technical support',
      ],
      'fields': {'problem_description': 'text', 'equipment_involved': 'text'},
    },
  };

  static String slug(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');

  int _step = 0;
  String _service = 'internet_installation';
  String? _subtype;
  String? _speed;
  final Map<String, dynamic> _dynamicValues = {};
  final Map<String, TextEditingController> _dynamicControllers = {};

  late String _mode;
  late String _targetScope;
  String? _selectedCountyIspId;
  bool _busy = false;
  String? _error;
  String? _idempotencyKey;
  final List<String> _photoUrls = [];
  bool _uploadingPhotos = false;
  DateTime? _blockedUntil;
  Timer? _limitTimer;

  static const _steps = <String>['What', 'Where', 'Responses'];

  String get _displayError {
    if (_error == null || _blockedUntil == null) return _error ?? '';
    final remaining = _blockedUntil!.difference(DateTime.now());
    if (remaining.isNegative || remaining.inSeconds <= 0) {
      return _error!;
    }
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final seconds = remaining.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return '${_error!} Time remaining: ${hours}h ${minutes}m ${seconds}s.';
  }

  @override
  void initState() {
    super.initState();
    if (widget.targetIspId != null || widget.targetTechnicianId != null) {
      _targetScope = 'direct';
      _mode = 'direct';
    } else {
      _targetScope = 'all';
      _mode = 'broadcast';
    }
    final county = ref.read(selectedCountyProvider);
    if (county != null) _county.text = county;
  }

  @override
  void dispose() {
    _limitTimer?.cancel();
    _county.dispose();
    _town.dispose();
    _village.dispose();
    _building.dispose();
    _landmark.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _notes.dispose();
    _budget.dispose();
    for (final c in _dynamicControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _resetDynamicFields() {
    for (final c in _dynamicControllers.values) {
      c.dispose();
    }
    _dynamicControllers.clear();
    _dynamicValues.clear();
    _speed = null;
  }

  void _next() {
    if (_step == 0) {
      if (_subtype == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a service subtype')),
        );
        return;
      }
      final item = catalog[_service]!;
      final fields = item['fields'] as Map<String, dynamic>;
      if (fields.containsKey('preferred_speed_mbps') && _speed != null) {
        final v = _speed == 'Custom'
            ? double.tryParse(
                _dynamicControllers['preferred_speed_mbps']?.text ?? '',
              )
            : double.tryParse(_speed!);
        if (v == null || v <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Enter a positive internet speed')),
          );
          return;
        }
      }
      for (final entry in fields.entries) {
        if (entry.key == 'preferred_speed_mbps') continue;
        if (_dynamicValues.containsKey(entry.key)) {
          final raw = _dynamicValues[entry.key];
          if (entry.value == 'number' || entry.value == 'decimal') {
            final v = num.tryParse(raw.toString());
            if (v == null ||
                v <= 0 ||
                (entry.value == 'number' && v != v.roundToDouble())) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Enter a valid positive ${entry.key.replaceAll('_', ' ')}',
                  ),
                ),
              );
              return;
            }
          }
        }
      }
    }

    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _error = null;
      _step = (_step + 1).clamp(0, _steps.length - 1).toInt();
    });
  }

  void _back() {
    if (_step == 0) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
      return;
    }
    setState(() {
      _error = null;
      _step--;
    });
  }

  int? get _resolvedSpeedMbps {
    final item = catalog[_service]!;
    final fields = item['fields'] as Map<String, dynamic>;
    if (!fields.containsKey('preferred_speed_mbps') || _speed == null) {
      return null;
    }
    if (_speed == 'Custom') {
      final text =
          _dynamicControllers['preferred_speed_mbps']?.text.trim() ?? '';
      return double.tryParse(text)?.round();
    }
    return int.tryParse(_speed!);
  }

  String? get _subtypeLabel {
    if (_subtype == null) return null;
    final item = catalog[_service];
    if (item == null) return _subtype;
    final subtypes = (item['subtypes'] as List).cast<String>();
    return subtypes.firstWhere(
      (s) => slug(s) == _subtype,
      orElse: () => _subtype!,
    );
  }

  String _buildStructuredDescription() {
    final item = catalog[_service]!;
    final subtypes = (item['subtypes'] as List).cast<String>();
    final subtypeName = subtypes.firstWhere(
      (s) => slug(s) == _subtype,
      orElse: () => _subtype ?? '',
    );

    final parts = <String>[];
    if (subtypeName.isNotEmpty) {
      parts.add('Subtype: $subtypeName');
    }

    final fields = item['fields'] as Map<String, dynamic>;
    final details = <String>[];
    for (final entry in fields.entries) {
      final key = entry.key;
      final def = entry.value;
      final label = key.replaceAll('_', ' ');
      final titleLabel = label.isEmpty
          ? label
          : '${label[0].toUpperCase()}${label.substring(1)}';

      if (key == 'preferred_speed_mbps') {
        if (_speed != null) {
          final sp = _speed == 'Custom'
              ? _dynamicControllers[key]?.text.trim()
              : _speed;
          if (sp != null && sp.isNotEmpty) {
            details.add('Preferred speed: $sp Mbps');
          }
        }
      } else if (_dynamicValues.containsKey(key)) {
        final raw = _dynamicValues[key];
        if (raw != null && raw.toString().trim().isNotEmpty) {
          String displayVal = raw.toString();
          if (def is List) {
            final match = def.firstWhere(
              (o) => slug(o.toString()) == raw.toString(),
              orElse: () => raw.toString(),
            );
            displayVal = match.toString();
          }
          details.add('$titleLabel: $displayVal');
        }
      }
    }

    if (details.isNotEmpty) {
      parts.add('Details:\n${details.map((d) => '• $d').join('\n')}');
    }

    final buildingText = _building.text.trim();
    if (buildingText.isNotEmpty) {
      parts.add('Building / House: $buildingText');
    }

    final landmarkText = _landmark.text.trim();
    if (landmarkText.isNotEmpty) {
      parts.add('Nearby Landmark / Near: $landmarkText');
    }

    if (_targetScope == 'county_isps') {
      if (_selectedCountyIspId != null) {
        parts.add(
          'Targeted recipient: Direct to selected ISP in ${_county.text.trim()}',
        );
      } else {
        parts.add(
          'Targeted audience: All licensed ISPs operating in ${_county.text.trim()}',
        );
      }
    }

    final notesText = _notes.text.trim();
    if (notesText.isNotEmpty) {
      parts.add('Notes: $notesText');
    }

    return parts.join('\n\n').trim();
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final serviceLabel = catalog[_service]!['label'] as String;
      final structuredDescription = _buildStructuredDescription();
      final speedMbps = _resolvedSpeedMbps;
      final budgetText = _budget.text.trim().replaceAll(',', '');
      final repository = ref.read(jobRequestRepositoryProvider);
      final idempotencyKey = _idempotencyKey ??= const Uuid().v4();
      final effectiveTargetIspId = _mode == 'direct'
          ? (widget.targetIspId ?? _selectedCountyIspId)
          : null;
      final lat = _sharePreciseLocation
          ? double.tryParse(_latitude.text.trim())
          : null;
      final lng = _sharePreciseLocation
          ? double.tryParse(_longitude.text.trim())
          : null;
      if (widget.targetTechnicianId != null && _mode == 'direct') {
        await repository.createTechnicianRequest(
          technicianId: widget.targetTechnicianId!,
          county: _county.text,
          town: _town.text,
          building: _building.text.trim().isEmpty
              ? null
              : _building.text.trim(),
          landmark: _landmark.text.trim().isEmpty
              ? null
              : _landmark.text.trim(),
          latitude: lat,
          longitude: lng,
          serviceType: serviceLabel,
          idempotencyKey: idempotencyKey,
          description: structuredDescription,
          budget: budgetText.isEmpty ? null : double.parse(budgetText),
          photoUrls: _photoUrls,
        );
      } else if (widget.installation) {
        await repository.createInstallation(
          county: _county.text,
          town: _town.text,
          village: _village.text,
          building: _building.text.trim().isEmpty
              ? null
              : _building.text.trim(),
          landmark: _landmark.text.trim().isEmpty
              ? null
              : _landmark.text.trim(),
          latitude: lat,
          longitude: lng,
          serviceType: serviceLabel,
          idempotencyKey: idempotencyKey,
          targetIspId: effectiveTargetIspId,
          description: structuredDescription,
          budget: budgetText.isEmpty ? null : double.parse(budgetText),
          speedMbps: speedMbps,
          photoUrls: _photoUrls,
        );
      } else {
        await repository.create(
          county: _county.text,
          town: _town.text,
          village: _village.text,
          building: _building.text.trim().isEmpty
              ? null
              : _building.text.trim(),
          landmark: _landmark.text.trim().isEmpty
              ? null
              : _landmark.text.trim(),
          latitude: lat,
          longitude: lng,
          serviceType: serviceLabel,
          mode: _mode,
          idempotencyKey: idempotencyKey,
          targetIspId: effectiveTargetIspId,
          description: structuredDescription,
          budget: budgetText.isEmpty ? null : double.parse(budgetText),
          speedMbps: speedMbps,
          photoUrls: _photoUrls,
        );
      }
      if (!mounted) return;
      _idempotencyKey = null;
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(myInstallationsProvider);
      context.go('/');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your request have been submited successfully'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on JobRequestFailure catch (failure) {
      if (mounted) {
        _blockedUntil = failure.blockedUntil;
        _limitTimer?.cancel();
        if (_blockedUntil != null) {
          _limitTimer = Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() {});
          });
        }
        setState(() => _error = failure.safeMessage);
      }
    } on FormatException {
      if (mounted) setState(() => _error = 'Check the budget amount.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _resetIdempotencyKey() {
    _idempotencyKey = null;
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _addRequestPhotos() async {
    if (_uploadingPhotos || _photoUrls.length >= 6) return;
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (picked.isEmpty || !mounted) return;
    setState(() {
      _uploadingPhotos = true;
      _error = null;
    });
    try {
      for (final file in picked.take(6 - _photoUrls.length)) {
        final url = await ref
            .read(mediaRepositoryProvider)
            .upload(file, MediaKind.jobRequest);
        if (!mounted) return;
        setState(() => _photoUrls.add(url));
      }
      _resetIdempotencyKey();
    } on MediaUploadFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _uploadingPhotos = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.installation ? 'Request installation' : 'New request',
        ),
        leading: IconButton(
          tooltip: _step == 0 ? 'Back' : 'Previous step',
          onPressed: _busy ? null : _back,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                wide ? AppSpacing.xxl : AppSpacing.screen,
                AppSpacing.md,
                wide ? AppSpacing.xxl : AppSpacing.screen,
                AppSpacing.xxl,
              ),
              children: [
                _ProgressHeader(step: _step, steps: _steps),
                const SizedBox(height: AppSpacing.md),
                const _RequestConfirmationPassBanner(),
                const SizedBox(height: AppSpacing.xl),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: switch (_step) {
                    0 => _WhatStep(
                      key: const ValueKey('what'),
                      catalog: catalog,
                      service: _service,
                      subtype: _subtype,
                      speed: _speed,
                      values: _dynamicValues,
                      controllers: _dynamicControllers,
                      notes: _notes,
                      budget: _budget,
                      photoUrls: _photoUrls,
                      uploadingPhotos: _uploadingPhotos,
                      onAddPhotos: _addRequestPhotos,
                      onRemovePhoto: (url) {
                        setState(() => _photoUrls.remove(url));
                        _resetIdempotencyKey();
                      },
                      onServiceChanged: (value) {
                        if (value != _service) {
                          setState(() {
                            _service = value;
                            _subtype = null;
                            _resetDynamicFields();
                            _resetIdempotencyKey();
                          });
                        }
                      },
                      onSubtypeChanged: (value) {
                        if (value != _subtype) {
                          setState(() {
                            _subtype = value;
                            _resetDynamicFields();
                            _resetIdempotencyKey();
                          });
                        }
                      },
                      onSpeedChanged: (value) => setState(() {
                        _speed = value;
                        _dynamicValues.remove('preferred_speed_mbps');
                        _resetIdempotencyKey();
                      }),
                      onFieldValueChanged: (key, value) {
                        setState(() {
                          if (value == null ||
                              (value is String && value.trim().isEmpty)) {
                            _dynamicValues.remove(key);
                          } else {
                            _dynamicValues[key] = value;
                          }
                          _resetIdempotencyKey();
                        });
                      },
                      onDraftChanged: _resetIdempotencyKey,
                    ),
                    1 => _WhereStep(
                      key: const ValueKey('where'),
                      county: _county,
                      town: _town,
                      village: _village,
                      building: _building,
                      landmark: _landmark,
                      latitude: _latitude,
                      longitude: _longitude,
                      sharePreciseLocation: _sharePreciseLocation,
                      onSharePreciseChanged: (val) => setState(() {
                        _sharePreciseLocation = val;
                        _resetIdempotencyKey();
                      }),
                      onChanged: _resetIdempotencyKey,
                    ),
                    _ => _ResponseStep(
                      key: const ValueKey('responses'),
                      mode: _mode,
                      targetScope: _targetScope,
                      selectedCountyIspId: _selectedCountyIspId,
                      hasTarget:
                          widget.targetIspId != null ||
                          widget.targetTechnicianId != null,
                      directTargetIsTechnician:
                          widget.targetTechnicianId != null,
                      serviceType: catalog[_service]!['label'] as String,
                      subtype: _subtypeLabel,
                      county: _county.text,
                      town: _town.text,
                      speed: _resolvedSpeedMbps,
                      budget: _budget.text,
                      description: _buildStructuredDescription(),
                      onScopeChanged: (scope, ispId) => setState(() {
                        _targetScope = scope;
                        _selectedCountyIspId = ispId;
                        if (scope == 'county_isps' && ispId != null) {
                          _mode = 'direct';
                        } else if (scope == 'direct') {
                          _mode = 'direct';
                        } else {
                          _mode = 'broadcast';
                        }
                        _idempotencyKey = null;
                      }),
                      onModeChanged: (mode) => setState(() {
                        _mode = mode;
                        _idempotencyKey = null;
                      }),
                    ),
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _RequestErrorNotice(message: _displayError),
                ],
                if (!wide) const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.sm,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 712),
            child: SizedBox(
              height: AppSizes.primaryButton,
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy
                    ? null
                    : _step == _steps.length - 1
                    ? _send
                    : _next,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 19,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _step == _steps.length - 1
                            ? Icons.send_rounded
                            : Icons.arrow_forward_rounded,
                      ),
                label: Text(
                  _busy
                      ? 'Submitting request…'
                      : _step == _steps.length - 1
                      ? 'Submit request'
                      : 'Continue',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestConfirmationPassBanner extends ConsumerStatefulWidget {
  const _RequestConfirmationPassBanner();

  @override
  ConsumerState<_RequestConfirmationPassBanner> createState() =>
      _RequestConfirmationPassBannerState();
}

class _RequestConfirmationPassBannerState
    extends ConsumerState<_RequestConfirmationPassBanner> {
  final _phoneCtrl = TextEditingController();
  bool _paying = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _payWeeklyPass() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 9) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter your M-Pesa phone number (e.g. 0712345678).'),
        ),
      );
      return;
    }
    setState(() => _paying = true);
    try {
      final msg = await ref
          .read(jobRequestRepositoryProvider)
          .payWeeklyRequestPass(phone);
      ref.invalidate(customerRequestPassProvider);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send M-Pesa prompt: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final passAsync = ref.watch(customerRequestPassProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return passAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (status) {
        final badgeText = status.passActive
            ? 'CONFIRMED PASS ACTIVE · ${status.passRemaining}/${status.weeklyMaxRequests} LEFT THIS WEEK'
            : status.freeRemaining > 0
            ? 'VERIFIED REQUESTS · ${status.freeRemaining}/${status.freeLimit} FREE LEFT'
            : 'CONFIRM ACTUAL REQUEST · KES ${status.weeklyFeeKes}/WEEK';

        final bg = status.requiresPass
            ? scheme.tertiaryContainer
            : scheme.primaryContainer.withValues(alpha: 0.55);
        final fg = status.requiresPass
            ? scheme.onTertiaryContainer
            : scheme.onPrimaryContainer;

        return Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: fg.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.verified_user_outlined, size: 18, color: fg),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      badgeText,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                status.friendlyMessage,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: fg,
                  height: 1.35,
                ),
              ),
              if (status.requiresPass) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: scheme.surface,
                          hintText: 'M-Pesa Phone (e.g. 0712345678)',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      onPressed: _paying ? null : _payWeeklyPass,
                      child: Text(
                        _paying ? 'Sending…' : 'Pay KES ${status.weeklyFeeKes}',
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.step, required this.steps});

  final int step;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var index = 0; index < steps.length; index++) ...[
              if (index > 0)
                Expanded(
                  child: Container(
                    height: 2,
                    color: index <= step
                        ? scheme.primary
                        : scheme.outlineVariant,
                  ),
                ),
              _StepDot(
                label: steps[index],
                number: index + 1,
                active: index == step,
                complete: index < step,
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(switch (step) {
          0 => 'What do you need?',
          1 => 'Where do you need it?',
          _ => 'How should providers respond?',
        }, style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          switch (step) {
            0 => 'Choose a service. Speed, budget, and notes are optional.',
            1 => 'A county and town help providers check availability.',
            _ => 'You can compare replies before choosing anyone.',
          },
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.label,
    required this.number,
    required this.active,
    required this.complete,
  });

  final String label;
  final int number;
  final bool active;
  final bool complete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = active || complete ? scheme.primary : scheme.outlineVariant;
    return Column(
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? scheme.primaryContainer : scheme.surface,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: active ? 2 : 1),
          ),
          child: complete
              ? Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: scheme.onPrimaryContainer,
                )
              : Text(
                  '$number',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: active
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _WhatStep extends StatelessWidget {
  const _WhatStep({
    super.key,
    required this.catalog,
    required this.service,
    required this.subtype,
    required this.speed,
    required this.values,
    required this.controllers,
    required this.notes,
    required this.budget,
    required this.photoUrls,
    required this.uploadingPhotos,
    required this.onAddPhotos,
    required this.onRemovePhoto,
    required this.onServiceChanged,
    required this.onSubtypeChanged,
    required this.onSpeedChanged,
    required this.onFieldValueChanged,
    required this.onDraftChanged,
  });

  final Map<String, Map<String, dynamic>> catalog;
  final String service;
  final String? subtype;
  final String? speed;
  final Map<String, dynamic> values;
  final Map<String, TextEditingController> controllers;
  final TextEditingController notes;
  final TextEditingController budget;
  final List<String> photoUrls;
  final bool uploadingPhotos;
  final VoidCallback onAddPhotos;
  final ValueChanged<String> onRemovePhoto;
  final ValueChanged<String> onServiceChanged;
  final ValueChanged<String?> onSubtypeChanged;
  final ValueChanged<String?> onSpeedChanged;
  final void Function(String key, dynamic value) onFieldValueChanged;
  final VoidCallback onDraftChanged;

  Widget _buildField(BuildContext context, String key, dynamic definition) {
    final theme = Theme.of(context);
    final label = key.replaceAll('_', ' ');
    final titleLabel = label.isEmpty
        ? label
        : '${label[0].toUpperCase()}${label.substring(1)}';

    if (key == 'preferred_speed_mbps') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Preferred speed (optional)', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final choice in ['10', '20', '50', '100', '200', 'Custom'])
                ChoiceChip(
                  label: Text(choice == 'Custom' ? 'Custom' : '$choice Mbps'),
                  selected: choice == speed,
                  onSelected: (selected) {
                    onSpeedChanged(selected ? choice : null);
                  },
                ),
            ],
          ),
          if (speed == 'Custom')
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: _buildInputField(
                key: key,
                label: 'Custom speed in Mbps',
                kind: 'decimal',
              ),
            ),
        ],
      );
    }

    if (definition is List) {
      final rawValue = values[key] as String?;
      final validValues = definition
          .map((o) => _RequestWizardState.slug(o.toString()))
          .toSet();
      final selectedValue = validValues.contains(rawValue) ? rawValue : null;

      return DropdownButtonFormField<String>(
        key: ValueKey('$service-$key-$subtype'),
        initialValue: selectedValue,
        decoration: InputDecoration(
          labelText: '$titleLabel (optional)',
          border: const OutlineInputBorder(),
        ),
        items: [
          const DropdownMenuItem<String>(
            value: null,
            child: Text('Select an option (optional)'),
          ),
          for (final option in definition)
            DropdownMenuItem<String>(
              value: _RequestWizardState.slug(option.toString()),
              child: Text(option.toString()),
            ),
        ],
        onChanged: (v) {
          onFieldValueChanged(key, v);
          onDraftChanged();
        },
      );
    }

    return _buildInputField(
      key: key,
      label: '$titleLabel (optional)',
      kind: definition.toString(),
    );
  }

  Widget _buildInputField({
    required String key,
    required String label,
    required String kind,
  }) {
    final controller = controllers.putIfAbsent(
      key,
      () => TextEditingController(),
    );
    return TextFormField(
      controller: controller,
      keyboardType: kind == 'number'
          ? TextInputType.number
          : kind == 'decimal'
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: [
        if (kind == 'number') FilteringTextInputFormatter.digitsOnly,
        if (kind == 'decimal')
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      ],
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) {
        if (v.trim().isEmpty) {
          onFieldValueChanged(key, null);
        } else {
          onFieldValueChanged(key, v.trim());
        }
        onDraftChanged();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final item = catalog[service]!;
    final subtypes = (item['subtypes'] as List).cast<String>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Service type', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in catalog.entries)
              ChoiceChip(
                label: Text(entry.value['label'] as String),
                selected: entry.key == service,
                onSelected: (_) => onServiceChanged(entry.key),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'What type of ${(item['label'] as String).toLowerCase()}?',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in subtypes)
              ChoiceChip(
                label: Text(s),
                selected: _RequestWizardState.slug(s) == subtype,
                onSelected: (_) =>
                    onSubtypeChanged(_RequestWizardState.slug(s)),
              ),
          ],
        ),
        if (subtype != null) ...[
          const SizedBox(height: AppSpacing.xl),
          Text('Service details', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          for (final entry in (item['fields'] as Map<String, dynamic>).entries)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _buildField(context, entry.key, entry.value),
            ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Anything providers should know? (optional)',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: notes,
          onChanged: (_) => onDraftChanged(),
          minLines: 2,
          maxLines: 4,
          maxLength: 1000,
          validator: (value) => AppValidators.description(value, max: 1000),
          decoration: const InputDecoration(
            hintText: 'Describe the installation site or problem',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.notes_rounded),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(child: Text('Photos', style: theme.textTheme.titleSmall)),
            Text('${photoUrls.length}/6', style: theme.textTheme.labelMedium),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Optional photos help providers understand the site or fault.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (photoUrls.isNotEmpty)
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: photoUrls.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final url = photoUrls[index];
                final trusted = UrlAllowlist.parse(url);
                return Stack(
                  children: [
                    Container(
                      width: 92,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: trusted == null
                          ? const Icon(Icons.image_not_supported_outlined)
                          : SecureMediaImage(
                              url: trusted.toString(),
                              width: 92,
                              height: 92,
                              fit: BoxFit.cover,
                              error: const Icon(Icons.broken_image_outlined),
                            ),
                    ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: IconButton.filled(
                        tooltip: 'Remove photo',
                        onPressed: () => onRemovePhoto(url),
                        icon: const Icon(Icons.close_rounded, size: 16),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(30, 30),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: uploadingPhotos || photoUrls.length >= 6
              ? null
              : onAddPhotos,
          icon: uploadingPhotos
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_photo_alternate_outlined),
          label: Text(uploadingPhotos ? 'Uploading photos…' : 'Add photos'),
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: budget,
          onChanged: (_) => onDraftChanged(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          validator: (value) {
            if (value == null || value.trim().isEmpty) return null;
            return AppValidators.money(value, max: 1000000);
          },
          decoration: const InputDecoration(
            labelText: 'Monthly budget (optional)',
            prefixText: 'KES  ',
            prefixIcon: Icon(Icons.payments_outlined),
            helperText: 'A guide for providers, not a commitment.',
          ),
        ),
      ],
    );
  }
}

class _WhereStep extends StatefulWidget {
  const _WhereStep({
    super.key,
    required this.county,
    required this.town,
    required this.village,
    required this.building,
    required this.landmark,
    required this.latitude,
    required this.longitude,
    required this.sharePreciseLocation,
    required this.onSharePreciseChanged,
    required this.onChanged,
  });

  final TextEditingController county;
  final TextEditingController town;
  final TextEditingController village;
  final TextEditingController building;
  final TextEditingController landmark;
  final TextEditingController latitude;
  final TextEditingController longitude;
  final bool sharePreciseLocation;
  final ValueChanged<bool> onSharePreciseChanged;
  final VoidCallback onChanged;

  @override
  State<_WhereStep> createState() => _WhereStepState();
}

class _WhereStepState extends State<_WhereStep> {
  bool _locating = false;
  double? _accuracyMeters;
  String? _locationError;
  bool _canOpenAppSettings = false;
  bool _canOpenLocationSettings = false;

  Future<void> _shareLiveLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationError = null;
      _canOpenAppSettings = false;
      _canOpenLocationSettings = false;
    });
    try {
      final result = await LiveLocationService.captureCurrentLocation();
      if (!mounted) return;
      widget.latitude.text = result.latitude.toStringAsFixed(6);
      widget.longitude.text = result.longitude.toStringAsFixed(6);
      widget.onSharePreciseChanged(true);
      widget.onChanged();
      setState(() {
        _accuracyMeters = result.accuracyMeters;
        _locating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Live location captured and attached to your request.'),
        ),
      );
    } on LiveLocationFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _locationError = e.message;
        _canOpenAppSettings = e.openAppSettings;
        _canOpenLocationSettings = e.openLocationSettings;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _locationError = 'Could not read your location. Please try again.';
      });
    }
  }

  void _clearLiveLocation() {
    widget.latitude.clear();
    widget.longitude.clear();
    widget.onSharePreciseChanged(false);
    widget.onChanged();
    setState(() {
      _accuracyMeters = null;
      _locationError = null;
      _canOpenAppSettings = false;
      _canOpenLocationSettings = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);
    final hasCaptured =
        widget.sharePreciseLocation &&
        widget.latitude.text.trim().isNotEmpty &&
        widget.longitude.text.trim().isNotEmpty;

    return Column(
      children: [
        CountyFormField(controller: widget.county, onChanged: widget.onChanged),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: widget.town,
          onChanged: (_) => widget.onChanged(),
          textCapitalization: TextCapitalization.words,
          validator: (value) => AppValidators.requiredText(value, max: 100),
          decoration: const InputDecoration(
            labelText: 'Town or area',
            hintText: 'e.g. Machakos Town, Westlands',
            prefixIcon: Icon(Icons.place_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: widget.village,
          onChanged: (_) => widget.onChanged(),
          textCapitalization: TextCapitalization.words,
          validator: (value) => AppValidators.description(value, max: 120),
          decoration: const InputDecoration(
            labelText: 'Estate or neighborhood',
            hintText: 'e.g. Kathembani Estate, Kilimani',
            prefixIcon: Icon(Icons.home_work_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: widget.building,
          onChanged: (_) => widget.onChanged(),
          textCapitalization: TextCapitalization.words,
          validator: (value) => AppValidators.description(value, max: 120),
          decoration: const InputDecoration(
            labelText: 'Building or house name (optional)',
            hintText: 'e.g. Latter House, Plaza Block B, House #12',
            prefixIcon: Icon(Icons.apartment_rounded),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: widget.landmark,
          onChanged: (_) => widget.onChanged(),
          textCapitalization: TextCapitalization.words,
          validator: (value) => AppValidators.description(value, max: 120),
          decoration: const InputDecoration(
            labelText: 'Nearby landmark / Near (optional)',
            hintText: 'e.g. Near Kathembani Primary, Opposite Total Stage',
            prefixIcon: Icon(Icons.near_me_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        RaisedPanel(
          color: hasCaptured
              ? status.successContainer.withValues(alpha: 0.45)
              : scheme.surfaceContainerLow,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: hasCaptured
                          ? status.successContainer
                          : scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      hasCaptured
                          ? Icons.where_to_vote_rounded
                          : Icons.my_location_rounded,
                      size: 20,
                      color: hasCaptured
                          ? status.success
                          : scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasCaptured
                              ? 'Live location shared'
                              : 'Share your live location',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          hasCaptured
                              ? 'Actual GPS pin attached${_accuracyMeters != null ? ' (±${_accuracyMeters!.round()}m)' : ''}'
                              : 'Tap Share so your device sends your actual location automatically.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_locationError != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _locationError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_canOpenAppSettings || _canOpenLocationSettings) ...[
                  const SizedBox(height: AppSpacing.xs),
                  TextButton.icon(
                    onPressed: _canOpenLocationSettings
                        ? LiveLocationService.openLocationSettings
                        : LiveLocationService.openAppSettings,
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: Text(
                      _canOpenLocationSettings
                          ? 'Open Device Location Settings'
                          : 'Open App Settings',
                    ),
                  ),
                ],
              ],
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _locating ? null : _shareLiveLocation,
                    icon: _locating
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            hasCaptured
                                ? Icons.refresh_rounded
                                : Icons.share_location_rounded,
                            size: 18,
                          ),
                    label: Text(
                      _locating
                          ? 'Getting live location…'
                          : hasCaptured
                          ? 'Update live location'
                          : 'Share live location',
                    ),
                  ),
                  if (hasCaptured)
                    TextButton.icon(
                      onPressed: _locating ? null : _clearLiveLocation,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Remove'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const _RequestHint(
          icon: Icons.lock_outline_rounded,
          text: 'Your live location and premises details help the technician or ISP locate you accurately.',
        ),
      ],
    );
  }
}

class _ResponseStep extends ConsumerWidget {
  const _ResponseStep({
    super.key,
    required this.mode,
    required this.targetScope,
    required this.selectedCountyIspId,
    required this.hasTarget,
    required this.directTargetIsTechnician,
    required this.serviceType,
    required this.subtype,
    required this.county,
    required this.town,
    required this.speed,
    required this.budget,
    required this.description,
    required this.onScopeChanged,
    required this.onModeChanged,
  });

  final String mode;
  final String targetScope;
  final String? selectedCountyIspId;
  final bool hasTarget;
  final bool directTargetIsTechnician;
  final String serviceType;
  final String? subtype;
  final String county;
  final String town;
  final int? speed;
  final String budget;
  final String description;
  final void Function(String scope, String? selectedIspId) onScopeChanged;
  final ValueChanged<String> onModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final ispsAsync = county.trim().isNotEmpty
        ? ref.watch(allIspsProvider(county.trim()))
        : null;
    final budgetValue = double.tryParse(budget.trim().replaceAll(',', ''));
    final budgetLabel = budgetValue == null
        ? null
        : NumberFormat.currency(
            locale: 'en',
            symbol: 'KES ',
            decimalDigits: budgetValue.roundToDouble() == budgetValue ? 0 : 2,
          ).format(budgetValue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. All users can apply
        _ResponseOption(
          icon: Icons.public_rounded,
          title: 'All users & technicians can apply',
          detail: 'Open this job across Kenya so any qualified provider or technician can view and submit offers.',
          selected: targetScope == 'all' && !hasTarget,
          onTap: () {
            onScopeChanged('all', null);
            onModeChanged('broadcast');
          },
        ),

        const SizedBox(height: AppSpacing.md),

        // 2. ISPs around specific county only
        _ResponseOption(
          icon: Icons.wifi_tethering_rounded,
          title: 'ISPs around ${county.isNotEmpty ? county : "my county"} only',
          detail:
              'Restrict and target this request to internet service providers operating in ${county.isNotEmpty ? county : "your county"}.',
          selected: targetScope == 'county_isps' && !hasTarget,
          onTap: () {
            onScopeChanged('county_isps', selectedCountyIspId);
          },
        ),

        // Expanded County ISPs Selector
        if (targetScope == 'county_isps' && !hasTarget) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            margin: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Choose recipient ISPs in ${county.isNotEmpty ? county : "this county"}:',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    ChoiceChip(
                      label: Text(
                        'All ISPs in ${county.isNotEmpty ? county : "county"}',
                      ),
                      selected: selectedCountyIspId == null,
                      onSelected: (_) => onScopeChanged('county_isps', null),
                    ),
                    if (ispsAsync != null)
                      ...ispsAsync.maybeWhen(
                        data: (snapshot) => [
                          for (final isp in snapshot.cards)
                            ChoiceChip(
                              avatar: const Icon(
                                Icons.business_outlined,
                                size: 14,
                              ),
                              label: Text(isp.name),
                              selected: selectedCountyIspId == isp.id,
                              onSelected: (_) =>
                                  onScopeChanged('county_isps', isp.id),
                            ),
                        ],
                        orElse: () => const <Widget>[],
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  selectedCountyIspId == null
                      ? 'All active ISPs in $county will be notified of this request.'
                      : 'This job will be sent directly to the selected ISP.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],

        // 3. Direct target (if initiated directly)
        if (hasTarget) ...[
          const SizedBox(height: AppSpacing.md),
          _ResponseOption(
            icon: Icons.business_outlined,
            title: directTargetIsTechnician
                ? 'Ask this technician directly'
                : 'Ask this provider directly',
            detail: directTargetIsTechnician
                ? 'Send your service request directly to this technician.'
                : 'Send the request directly to the provider you chose.',
            selected: mode == 'direct' && targetScope == 'direct',
            onTap: () {
              onScopeChanged('direct', null);
              onModeChanged('direct');
            },
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your request', style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.md),
              _SummaryLine(icon: Icons.build_outlined, label: serviceType),
              if (subtype != null && subtype!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                _SummaryLine(
                  icon: Icons.category_outlined,
                  label: 'Subtype: $subtype',
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              _SummaryLine(icon: Icons.place_outlined, label: '$town, $county'),
              if (speed != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _SummaryLine(
                  icon: Icons.speed_rounded,
                  label: 'Preferred speed: $speed Mbps',
                ),
              ],
              if (budgetLabel != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _SummaryLine(
                  icon: Icons.payments_outlined,
                  label: 'Budget guide: $budgetLabel',
                ),
              ],
              if (description.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  description.trim(),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.workspace_premium_rounded,
                color: Colors.green.shade700,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '1-Month Free Trial Active: Send requests with zero deposit required. Payment gateways launch in v2.0.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.green.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ResponseOption extends StatelessWidget {
  const _ResponseOption({
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: SoftSurface.cardDecoration(
            context,
            radius: AppRadius.lg,
            color: Colors.transparent,
            borderColor: selected ? scheme.primary : scheme.outlineVariant,
            borderWidth: selected ? 1.5 : 1,
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: selected ? scheme.surface : scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  icon,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: scheme.primary, size: 18),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}

class _RequestHint extends StatelessWidget {
  const _RequestHint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppStatusColors.of(context).info),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _RequestErrorNotice extends StatelessWidget {
  const _RequestErrorNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: scheme.onErrorContainer),
      ),
    );
  }
}

class _RequestGateLoading extends StatelessWidget {
  const _RequestGateLoading();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New request')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: const Padding(
          padding: EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SkeletonBox(width: 76, height: 76, radius: AppRadius.xl),
              SizedBox(height: AppSpacing.xl),
              FractionallySizedBox(
                widthFactor: 0.68,
                child: SkeletonBox(height: 24),
              ),
              SizedBox(height: AppSpacing.sm),
              FractionallySizedBox(
                widthFactor: 0.9,
                child: SkeletonBox(height: 16),
              ),
              SizedBox(height: AppSpacing.xl),
              FractionallySizedBox(
                widthFactor: 1,
                child: SkeletonBox(
                  height: AppSizes.primaryButton,
                  radius: AppRadius.md,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class RequestSentScreen extends StatelessWidget {
  const RequestSentScreen({super.key, required this.request});

  final CreatedJobRequest request;

  @override
  Widget build(BuildContext context) {
    final shortId = request.id.length > 8
        ? request.id.substring(0, 8).toUpperCase()
        : request.id.toUpperCase();
    return Scaffold(
      body: SystemStateView(
        variant: SystemStateVariant.launch,
        statusLabel: 'Request sent',
        title: 'Your request is on its way',
        body: 'Providers can now review the details. You’ll compare replies before choosing anyone.',
        primaryLabel: 'View in Requests',
        onPrimary: () => context.go('/?tab=requests'),
        secondaryLabel: 'Back to Home',
        onSecondary: () => context.go('/'),
        footer: 'Request reference · $shortId',
        icon: Icons.mark_email_read_outlined,
      ),
    );
  }
}
