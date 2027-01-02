import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/security/input_validators.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/system_state_view.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../auth/providers.dart';
import '../profile/providers.dart';
import '../media/widgets/secure_media_image.dart';
import 'data/quotation_repository.dart';
import 'providers.dart';
import 'quotation_templates.dart';
import 'topology_editor.dart';

class CreateQuotationScreen extends ConsumerStatefulWidget {
  const CreateQuotationScreen({
    super.key,
    this.initialRequestId,
    this.initialCustomerId,
    this.quotationId,
    this.initialQuotation,
    this.mallSellerName,
    this.mallCustomerName,
    this.mallReceiptNumber,
    this.mallDeliveryFee,
    this.mallItems,
  });

  final String? initialRequestId;
  final String? initialCustomerId;
  final String? quotationId;
  final QuotationSummary? initialQuotation;

  /// Optional Mall product-sale quotation handoff fields. When provided,
  /// reuses the Quotation composer with Seller Name replacing technician/ISP
  /// while preserving existing installation quotation workflows untouched.
  final String? mallSellerName;
  final String? mallCustomerName;
  final String? mallReceiptNumber;
  final double? mallDeliveryFee;
  final List<QuotationLineItem>? mallItems;

  @override
  ConsumerState<CreateQuotationScreen> createState() =>
      _CreateQuotationScreenState();
}

class _CreateQuotationScreenState extends ConsumerState<CreateQuotationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _transport = TextEditingController();
  final _terms = TextEditingController();
  final _notes = TextEditingController();
  final _paymentPrimary = TextEditingController();
  final _paymentSecondary = TextEditingController();
  final _jobId = TextEditingController();
  final List<_QuotationLineDraft> _items = [_QuotationLineDraft()];

  String? _requestId;
  String? _customerId;
  bool _manualClientMode = false;
  String _manualClientName = '';
  String _manualClientPhone = '';
  String _manualClientEmail = '';
  String _manualClientLocation = '';
  bool _busy = false;
  String? _error;
  String? _idempotencyKey;
  String _paymentMethod = 'NONE';
  int _validityDays = 14;
  QuotationTopology _topology = const QuotationTopology();
  bool _preloaded = false;
  QuotationSummary? _loadedQuotation;

  bool get _isEditing =>
      widget.quotationId != null && widget.quotationId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _requestId = widget.initialRequestId;
    _customerId = widget.initialCustomerId;
    _jobId.text = widget.initialRequestId != null
        ? _shortJobPrefix(widget.initialRequestId!)
        : '';
    if (widget.initialQuotation != null) {
      _preloadFromQuotation(widget.initialQuotation!);
    } else if (widget.mallItems != null && widget.mallItems!.isNotEmpty) {
      _preloadFromMallTable();
    }
  }

  void _preloadFromMallTable() {
    if (widget.mallDeliveryFee != null && widget.mallDeliveryFee! > 0) {
      _transport.text = _formatNumber(widget.mallDeliveryFee!);
    }
    if (widget.mallSellerName != null && widget.mallSellerName!.isNotEmpty) {
      _notes.text = 'ISPilo Mall Product Quotation · Seller: ${widget.mallSellerName}';
    }
    for (final draft in _items) {
      draft.dispose();
    }
    _items.clear();
    for (final item in widget.mallItems!) {
      final draft = _QuotationLineDraft();
      draft.name.text = item.name;
      draft.description.text = item.description;
      draft.quantity.text = item.quantity > 0 ? _formatNumber(item.quantity) : '1';
      draft.unitPrice.text = _formatNumber(item.unitPrice);
      _items.add(draft);
    }
  }

  static String _shortJobPrefix(String raw) {
    final compact = raw.replaceAll('-', '').trim().toUpperCase();
    if (compact.length <= 10) return compact;
    return compact.substring(0, 10);
  }

  void _preloadFromQuotation(QuotationSummary quotation) {
    if (_preloaded) return;
    _preloaded = true;
    _loadedQuotation = quotation;
    _requestId = quotation.requestId;
    _customerId = quotation.customerId;
    _jobId.text = quotation.requestId;
    if (quotation.requestId.trim().isEmpty &&
        quotation.customerName.trim().isNotEmpty &&
        !quotation.customerName.startsWith('You (')) {
      _manualClientMode = true;
      _manualClientName = quotation.customerName.trim();
      _manualClientPhone = quotation.customerPhone.trim();
      _manualClientEmail = quotation.customerEmail.trim();
    }
    _notes.text = quotation.notes;
    _transport.text = quotation.transport > 0
        ? _formatNumber(quotation.transport)
        : '';
    _terms.text = quotation.terms.join('\n');
    const supportedMethods = {
      'NONE',
      'TILL',
      'PAYBILL',
      'BANK',
      'CASH',
      'OTHER',
    };
    _paymentMethod = supportedMethods.contains(quotation.paymentMethod)
        ? quotation.paymentMethod
        : 'NONE';
    _paymentPrimary.text = switch (_paymentMethod) {
      'TILL' => quotation.paymentDetails['till_number'] ?? '',
      'PAYBILL' => quotation.paymentDetails['paybill_number'] ?? '',
      'BANK' => quotation.paymentDetails['bank_name'] ?? '',
      'OTHER' => quotation.paymentDetails['instructions'] ?? '',
      _ => '',
    };
    _paymentSecondary.text = switch (_paymentMethod) {
      'PAYBILL' || 'BANK' => quotation.paymentDetails['account_number'] ?? '',
      _ => '',
    };
    _validityDays = _nearestValidityDays(quotation.expiresAt);
    _topology = quotation.topology;
    for (final draft in _items) {
      draft.dispose();
    }
    _items.clear();
    if (quotation.items.isEmpty) {
      _items.add(_QuotationLineDraft());
    } else {
      for (final item in quotation.items) {
        final draft = _QuotationLineDraft();
        draft.name.text = item.name;
        draft.description.text = item.description;
        draft.quantity.text = item.quantity > 0
            ? _formatNumber(item.quantity)
            : '1';
        draft.unitPrice.text = _formatNumber(item.unitPrice);
        draft.unitId = item.unitId.isNotEmpty ? item.unitId : null;
        _items.add(draft);
      }
    }
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toString();
  }

  static int _nearestValidityDays(DateTime? expiresAt) {
    if (expiresAt == null) return 14;
    final remaining = expiresAt.difference(DateTime.now()).inDays;
    const options = [7, 14, 30, 60];
    var best = 14;
    var bestDiff = 1 << 30;
    for (final option in options) {
      final diff = (remaining - option).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = option;
      }
    }
    return best;
  }

  @override
  void dispose() {
    _transport.dispose();
    _terms.dispose();
    _notes.dispose();
    _paymentPrimary.dispose();
    _paymentSecondary.dispose();
    _jobId.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _applyTemplateKit() async {
    final kits = await QuotationTemplateStore.loadKits();
    if (!mounted) return;
    final picked = await showModalBottomSheet<QuotationTemplateKit>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetCtx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            'Apply Quotation Kit',
            style: Theme.of(sheetCtx).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Load a ready-made or saved kit of equipment & labor in one tap.',
            style: Theme.of(sheetCtx).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          for (final kit in kits)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(
                    kit.isBuiltIn
                        ? Icons.auto_awesome_outlined
                        : Icons.bookmark_rounded,
                  ),
                ),
                title: Text(
                  kit.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${kit.items.length} items · ${kit.subtitle}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(sheetCtx).pop(kit),
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      for (final d in _items) {
        d.dispose();
      }
      _items.clear();
      for (final item in picked.items) {
        final draft = _QuotationLineDraft();
        draft.name.text = item.name;
        draft.description.text = item.description;
        draft.quantity.text = _formatNumber(item.quantity);
        draft.unitPrice.text = _formatNumber(item.unitPrice);
        _items.add(draft);
      }
      if (picked.transport > 0 && _transport.text.trim().isEmpty) {
        _transport.text = _formatNumber(picked.transport);
      }
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Loaded "${picked.title}" kit.')));
  }

  Future<bool> _openManualClientDialog() async {
    final nameCtrl = TextEditingController(text: _manualClientName);
    final phoneCtrl = TextEditingController(text: _manualClientPhone);
    final emailCtrl = TextEditingController(text: _manualClientEmail);
    final locationCtrl = TextEditingController(text: _manualClientLocation);
    String? dialogError;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Client details'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Client full name / business',
                      hintText: 'e.g. Jane Wanjiku / Acme Ltd',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Client phone number',
                      hintText: 'e.g. 0712345678',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Client email (optional)',
                      hintText: 'client@example.com',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: locationCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Location / town (optional)',
                      hintText: 'e.g. Westlands, Nairobi',
                      prefixIcon: Icon(Icons.location_on_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      dialogError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty &&
                    phoneCtrl.text.trim().isEmpty) {
                  setDialogState(
                    () => dialogError =
                        'Enter the client name or phone number.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Save client'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _manualClientMode = true;
        _manualClientName = nameCtrl.text.trim();
        _manualClientPhone = phoneCtrl.text.trim();
        _manualClientEmail = emailCtrl.text.trim();
        _manualClientLocation = locationCtrl.text.trim();
        _error = null;
      });
    }
    nameCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    locationCtrl.dispose();
    return saved == true;
  }

  Future<void> _saveCurrentAsKit() async {
    final validItems = <QuotationTemplateItem>[];
    for (final draft in _items) {
      final name = draft.name.text.trim();
      if (name.isEmpty) continue;
      validItems.add(
        QuotationTemplateItem(
          name: name,
          description: draft.description.text.trim(),
          quantity: double.tryParse(draft.quantity.text.trim()) ?? 1,
          unitPrice: double.tryParse(draft.unitPrice.text.trim()) ?? 0,
        ),
      );
    }
    if (validItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one item before saving a kit.'),
        ),
      );
      return;
    }
    final titleCtrl = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Save as Quotation Kit'),
        content: TextField(
          controller: titleCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Kit name',
            hintText: 'e.g. Ruaka 30Mbps Fiber Package',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, titleCtrl.text.trim()),
            child: const Text('Save kit'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    if (title == null || title.isEmpty) return;

    await QuotationTemplateStore.saveCustomKit(
      QuotationTemplateKit(
        id: 'kit_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        subtitle: validItems.map((e) => e.name).take(3).join(' + '),
        items: validItems,
        transport: double.tryParse(_transport.text.trim()) ?? 0,
      ),
    );
    for (final item in validItems) {
      await QuotationTemplateStore.saveLineItem(item);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved "$title" to your quotation kits!')),
    );
  }

  Future<void> _pickSavedLineItem() async {
    final saved = await QuotationTemplateStore.loadSavedItems();
    if (!mounted) return;
    final picked = await showModalBottomSheet<QuotationTemplateItem>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetCtx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            'Insert Saved Line Item',
            style: Theme.of(sheetCtx).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          for (final item in saved)
            ListTile(
              leading: const Icon(Icons.add_circle_outline_rounded),
              title: Text(
                item.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'KES ${_formatNumber(item.unitPrice)} · ${item.description}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.of(sheetCtx).pop(item),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final reuseFirstEmpty =
          _items.length == 1 && _items.first.name.text.trim().isEmpty;
      final draft = reuseFirstEmpty ? _items.first : _QuotationLineDraft();
      draft.name.text = picked.name;
      draft.description.text = picked.description;
      draft.quantity.text = _formatNumber(picked.quantity);
      draft.unitPrice.text = _formatNumber(picked.unitPrice);
      if (!reuseFirstEmpty) _items.add(draft);
    });
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(sessionRoleProvider);
    final currentUserId = ref
        .watch(currentProfileProvider)
        .asData
        ?.value
        .userId;
    return role.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => const _CreateQuotationDenied(),
      data: (role) {
        if (role != 'isp' && role != 'technician' && role != 'customer') {
          return const _CreateQuotationDenied();
        }
        final units = ref.watch(quotationUnitsProvider);
        if (_isEditing) {
          final existingAsync = widget.initialQuotation != null
              ? AsyncValue.data(widget.initialQuotation!)
              : ref.watch(quotationProvider(widget.quotationId!));
          return Scaffold(
            appBar: AppBar(
              leading: AppBackButton(
                fallback:
                    '/quotations/${Uri.encodeComponent(widget.quotationId!)}',
              ),
              title: const Text('Edit quotation'),
            ),
            body: ResponsivePageFrame(
              child: existingAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => _LoadFailure(
                  title: 'We can’t load this quotation',
                  onRetry: () =>
                      ref.invalidate(quotationProvider(widget.quotationId!)),
                ),
                data: (existing) {
                  _preloadFromQuotation(existing);
                  if (!existing.canEdit(currentUserId)) {
                    return SystemStateView(
                      variant: SystemStateVariant.noAccess,
                      statusLabel: 'Editing unavailable',
                      title: 'This quotation can no longer be edited',
                      body: existing.issuerId != currentUserId
                          ? 'Only the quotation creator can edit this quotation.'
                          : 'Accepted, rejected, and expired quotations cannot be modified.',
                      primaryLabel: 'Back to quotation',
                      onPrimary: () => context.go(
                        '/quotations/${Uri.encodeComponent(existing.id)}',
                      ),
                    );
                  }
                  return units.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, _) => _LoadFailure(
                      title: 'We can’t load quotation units',
                      onRetry: () => ref.invalidate(quotationUnitsProvider),
                    ),
                    data: (units) => _buildForm(role!, const [], units),
                  );
                },
              ),
            ),
          );
        }

        final targets = role == 'customer'
            ? const AsyncValue<List<QuotationTarget>>.data(<QuotationTarget>[])
            : ref.watch(quotationTargetsProvider(role!));
        return Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(fallback: '/quotations'),
            title: const Text('Create quotation'),
          ),
          body: ResponsivePageFrame(
            child: units.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => _LoadFailure(
                title: 'We can’t load quotation units',
                onRetry: () => ref.invalidate(quotationUnitsProvider),
              ),
              data: (units) => _buildForm(
                role!,
                targets.asData?.value ?? const <QuotationTarget>[],
                units,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildForm(
    String role,
    List<QuotationTarget> targets,
    List<QuotationUnit> units,
  ) {
    final selectedTarget = targets.cast<QuotationTarget?>().firstWhere(
      (target) => target?.requestId == _requestId,
      orElse: () => null,
    );
    if (selectedTarget != null) {
      // The API-provided target is authoritative; never trust a customer ID
      // supplied only through navigation parameters.
      _customerId = selectedTarget.customerId;
    }
    final jobQuery = _cleanJobQuery(_jobId.text);
    final suggestions = jobQuery.isEmpty
        ? const <QuotationTarget>[]
        : targets
              .where(
                (target) =>
                    target.requestId.toLowerCase().contains(jobQuery) ||
                    target.customerName.toLowerCase().contains(jobQuery) ||
                    target.customerUsername.toLowerCase().contains(jobQuery),
              )
              .take(5)
              .toList(growable: false);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final profile = ref.watch(currentProfileProvider).asData?.value;
    final hasUsername = profile != null && profile.username.trim().isNotEmpty;
    final selfHandle = profile != null && profile.displayHandle.trim().isNotEmpty
        ? profile.displayHandle.trim()
        : 'Me';
    final issuerDisplayName =
        (role == 'isp' &&
            profile != null &&
            profile.displayName.trim().isNotEmpty)
        ? profile.displayName.trim()
        : (hasUsername
              ? '@${profile.username.trim().replaceFirst('@', '')}'
              : (profile?.name.trim() ?? ''));
    final issuerLogoUrl = profile?.avatarUrl.trim() ?? '';
    return Form(
      key: _formKey,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          wide ? AppSpacing.screenTablet : AppSpacing.screen,
          AppSpacing.lg,
          wide ? AppSpacing.screenTablet : AppSpacing.screen,
          AppSpacing.xxl,
        ),
        children: [
          if (issuerDisplayName.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: scheme.primaryContainer,
                    child: issuerLogoUrl.isEmpty
                        ? Text(
                            issuerDisplayName[0].toUpperCase(),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : SecureMediaAvatar(
                            url: issuerLogoUrl,
                            radius: 20,
                            fallback: Text(issuerDisplayName[0].toUpperCase()),
                          ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Issuing as',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          issuerDisplayName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (hasUsername)
                          Text(
                            '@${profile.username.trim()}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          if (_isEditing) ...[
            Text('Quotation', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_loadedQuotation?.number.isNotEmpty == true)
                    Text(
                      _loadedQuotation!.number,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  Text(
                    'Prepared for ${_loadedQuotation?.customerName ?? 'Customer'}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            if (widget.mallSellerName != null &&
                widget.mallSellerName!.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer.withValues(alpha: .45),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: scheme.secondary.withValues(alpha: .35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Seller: ${widget.mallSellerName}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (widget.mallCustomerName != null &&
                        widget.mallCustomerName!.isNotEmpty)
                      Text(
                        'Customer: ${widget.mallCustomerName}',
                        style: theme.textTheme.bodySmall,
                      ),
                    if (widget.mallReceiptNumber != null &&
                        widget.mallReceiptNumber!.isNotEmpty)
                      Text(
                        'Ref: #${_shortJobPrefix(widget.mallReceiptNumber!)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Text('Recipient & job', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            if (targets.isNotEmpty) ...[
              TextFormField(
                controller: _jobId,
                enabled: !_busy,
                textInputAction: TextInputAction.search,
                inputFormatters: [LengthLimitingTextInputFormatter(160)],
                decoration: InputDecoration(
                  labelText: 'Search by @username or Job ref (optional)',
                  hintText: 'Leave blank to create a quotation for yourself',
                  helperText:
                      'Pick a customer request or keep Personal / self quotation below.',
                  prefixIcon: const Icon(Icons.person_search_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'Paste Job ref',
                    onPressed: _busy ? null : () => _pasteJobId(targets),
                    icon: const Icon(Icons.content_paste_rounded),
                  ),
                ),
                onChanged: (value) => _applyJobQuery(value, targets),
              ),
              if (suggestions.isNotEmpty && selectedTarget == null) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      for (final target in suggestions)
                        ListTile(
                          leading: const Icon(Icons.person_search_outlined),
                          title: Text(target.displayCustomer),
                          subtitle: Text(
                            '${target.serviceType} · Job #${target.shortRequestId}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: _busy ? null : () => _selectTarget(target),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
            ],
            DropdownButtonFormField<String>(
              key: ValueKey(
                'quotation-target-${selectedTarget?.requestId ?? (_manualClientMode ? '__manual__' : '__self__')}-${targets.length}',
              ),
              initialValue: selectedTarget?.requestId ??
                  (_manualClientMode ? '__manual__' : '__self__'),
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Quotation recipient',
                prefixIcon: Icon(Icons.assignment_ind_outlined),
              ),
              items: [
                DropdownMenuItem(
                  value: '__self__',
                  child: Text(
                    'Personal / self quotation · You ($selfHandle)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: '__manual__',
                  child: Text(
                    _manualClientName.isNotEmpty
                        ? 'Manual client · $_manualClientName'
                        : 'Manual client (enter client details)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final target in targets)
                  DropdownMenuItem(
                    value: target.requestId,
                    child: Text(
                      target.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) async {
                      if (value == null || value == '__self__') {
                        setState(() {
                          _requestId = null;
                          _customerId = null;
                          _manualClientMode = false;
                          _jobId.clear();
                          _error = null;
                        });
                        return;
                      }
                      if (value == '__manual__') {
                        setState(() {
                          _requestId = null;
                          _customerId = null;
                          _manualClientMode = true;
                          _jobId.clear();
                          _error = null;
                        });
                        await _openManualClientDialog();
                        return;
                      }
                      setState(() => _manualClientMode = false);
                      final target = targets.firstWhere(
                        (item) => item.requestId == value,
                      );
                      _selectTarget(target);
                    },
            ),
            if (selectedTarget == null && _manualClientMode) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(Icons.person_outline_rounded, color: scheme.primary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _manualClientName.isNotEmpty
                                ? _manualClientName
                                : 'Manual client details needed',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            [
                              if (_manualClientPhone.isNotEmpty)
                                _manualClientPhone,
                              if (_manualClientEmail.isNotEmpty)
                                _manualClientEmail,
                              if (_manualClientLocation.isNotEmpty)
                                _manualClientLocation,
                            ].join(' · ').isNotEmpty
                                ? [
                                    if (_manualClientPhone.isNotEmpty)
                                      _manualClientPhone,
                                    if (_manualClientEmail.isNotEmpty)
                                      _manualClientEmail,
                                    if (_manualClientLocation.isNotEmpty)
                                      _manualClientLocation,
                                  ].join(' · ')
                                : 'Tap Edit to add phone number and client info.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _openManualClientDialog,
                      child: const Text('Edit'),
                    ),
                  ],
                ),
              ),
            ],
            if (selectedTarget == null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.bookmark_added_outlined,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Prepared for You ($selfHandle)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Personal quotation draft — save items, generate a branded PDF, or share the quotation link anytime without needing an active request.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (selectedTarget != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: .45),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: .3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                      child: Text(
                        selectedTarget.displayCustomer.isEmpty
                            ? '?'
                            : selectedTarget.displayCustomer[0].toUpperCase(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selectedTarget.displayCustomer,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          SelectableText(
                            'Ref: #${_shortJobPrefix(selectedTarget.requestId)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              selectedTarget.serviceType,
                              selectedTarget.town,
                              selectedTarget.county,
                            ].where((value) => value.isNotEmpty).join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.xl),
          Text('Project details', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _notes,
            enabled: !_busy,
            minLines: 3,
            maxLines: 7,
            maxLength: 1500,
            validator: (value) => AppValidators.description(value, max: 1500),
            decoration: const InputDecoration(
              labelText: 'Project description (optional)',
              hintText: 'Summarize the supply, installation, configuration, testing, and expected result.',
              alignLabelWithHint: true,
              prefixIcon: Icon(Icons.description_outlined),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<int>(
            initialValue: _validityDays,
            decoration: const InputDecoration(
              labelText: 'Quotation validity',
              prefixIcon: Icon(Icons.event_available_outlined),
            ),
            items: const [
              DropdownMenuItem(value: 7, child: Text('Valid for 7 days')),
              DropdownMenuItem(value: 14, child: Text('Valid for 14 days')),
              DropdownMenuItem(value: 30, child: Text('Valid for 30 days')),
              DropdownMenuItem(value: 60, child: Text('Valid for 60 days')),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _validityDays = value ?? 14),
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Itemized estimate',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: _busy ? null : _applyTemplateKit,
                icon: const Icon(Icons.layers_outlined, size: 18),
                label: const Text('Apply kit'),
              ),
              TextButton.icon(
                onPressed: _busy ? null : _saveCurrentAsKit,
                icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                label: const Text('Save kit'),
              ),
              TextButton.icon(
                onPressed: _busy ? null : _createCustomUnit,
                icon: const Icon(Icons.straighten_outlined, size: 18),
                label: const Text('New unit'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final (index, item) in _items.indexed) ...[
            _QuotationItemEditor(
              index: index,
              draft: item,
              units: units,
              canRemove: _items.length > 1,
              enabled: !_busy,
              onRemove: () => _removeItem(index),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => setState(() => _items.add(_QuotationLineDraft())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add item'),
              ),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _pickSavedLineItem,
                icon: const Icon(Icons.inventory_2_outlined, size: 18),
                label: const Text('Saved items'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Network topology',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                'Optional PDF page',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Add and name routers, radios, access points, buildings, and clients. Drag them into position and connect them.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          QuotationTopologyEditor(
            key: ValueKey(
              'topology-${widget.quotationId ?? 'new'}-$_preloaded',
            ),
            value: _topology,
            enabled: !_busy,
            onChanged: (value) => _topology = value,
          ),
          const SizedBox(height: AppSpacing.xl),
          TextFormField(
            controller: _transport,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            validator: (value) {
              if (value == null || value.trim().isEmpty) return null;
              return AppValidators.money(value, max: 1000000);
            },
            decoration: const InputDecoration(
              labelText: 'Transport amount (optional)',
              prefixText: 'KES  ',
              prefixIcon: Icon(Icons.local_shipping_outlined),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Payment information', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<String>(
            initialValue: _paymentMethod,
            decoration: const InputDecoration(
              labelText: 'Payment method',
              prefixIcon: Icon(Icons.payments_outlined),
            ),
            items: const [
              DropdownMenuItem(value: 'NONE', child: Text('Not specified')),
              DropdownMenuItem(value: 'TILL', child: Text('M-Pesa Till')),
              DropdownMenuItem(value: 'PAYBILL', child: Text('M-Pesa PayBill')),
              DropdownMenuItem(value: 'BANK', child: Text('Bank transfer')),
              DropdownMenuItem(value: 'CASH', child: Text('Cash')),
              DropdownMenuItem(value: 'OTHER', child: Text('Other')),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _paymentMethod = value ?? 'NONE';
                    _paymentPrimary.clear();
                    _paymentSecondary.clear();
                  }),
          ),
          if (_paymentMethod != 'NONE' && _paymentMethod != 'CASH') ...[
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _paymentPrimary,
              enabled: !_busy,
              maxLength: 120,
              validator: (value) =>
                  _paymentMethod == 'NONE' || _paymentMethod == 'CASH'
                  ? null
                  : AppValidators.requiredText(value, max: 120),
              decoration: InputDecoration(
                labelText: switch (_paymentMethod) {
                  'TILL' => 'Till number',
                  'PAYBILL' => 'PayBill number',
                  'BANK' => 'Bank name',
                  _ => 'Payment instructions',
                },
              ),
            ),
            if (_paymentMethod == 'PAYBILL' || _paymentMethod == 'BANK') ...[
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _paymentSecondary,
                enabled: !_busy,
                maxLength: 120,
                validator: (value) =>
                    AppValidators.requiredText(value, max: 120),
                decoration: InputDecoration(
                  labelText: _paymentMethod == 'PAYBILL'
                      ? 'Account number'
                      : 'Bank account number',
                ),
              ),
            ],
          ],
          const SizedBox(height: AppSpacing.xl),
          Text('Terms & conditions', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _terms,
            enabled: !_busy,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Terms (one per line)',
              alignLabelWithHint: true,
              prefixIcon: Icon(Icons.rule_outlined),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          SizedBox(
            height: AppSizes.primaryButton,
            child: FilledButton.icon(
              onPressed: _busy ? null : _submit,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                _isEditing
                    ? (_busy ? 'Saving changes…' : 'Save quotation')
                    : (_busy ? 'Creating quotation…' : 'Finalize quotation'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _cleanJobQuery(String raw) {
    return raw
        .trim()
        .replaceFirst(RegExp(r'^job\s*id\s*:\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^#'), '')
        .trim()
        .toLowerCase();
  }

  void _applyJobQuery(String raw, List<QuotationTarget> targets) {
    final query = _cleanJobQuery(raw);
    QuotationTarget? exact;
    for (final target in targets) {
      final compactId = target.requestId.replaceAll('-', '').toLowerCase();
      final compactQuery = query.replaceAll('-', '');
      if (target.requestId.toLowerCase() == query ||
          (compactQuery.length >= 8 && compactId.startsWith(compactQuery))) {
        exact = target;
        break;
      }
    }
    if (exact != null) {
      _selectTarget(exact, updateController: false);
      return;
    }
    setState(() {
      if (_requestId?.toLowerCase() != query) {
        _requestId = null;
        _customerId = null;
      }
      _error = null;
    });
  }

  Future<void> _pasteJobId(List<QuotationTarget> targets) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final value = data?.text?.trim() ?? '';
    if (value.isEmpty || !mounted) return;
    _jobId.text = value;
    _jobId.selection = TextSelection.collapsed(offset: value.length);
    _applyJobQuery(value, targets);
  }

  void _selectTarget(QuotationTarget target, {bool updateController = true}) {
    if (updateController) {
      _jobId.text =
          '${target.displayCustomer} (#${_shortJobPrefix(target.requestId)})';
      _jobId.selection = TextSelection.collapsed(offset: _jobId.text.length);
    }
    setState(() {
      _requestId = target.requestId;
      _customerId = target.customerId;
      _error = null;
    });
  }

  void _removeItem(int index) {
    final removed = _items.removeAt(index);
    removed.dispose();
    setState(() {});
  }

  Future<void> _createCustomUnit() async {
    final unit = await showDialog<QuotationUnit>(
      context: context,
      builder: (context) => const _CreateUnitDialog(),
    );
    if (unit == null || !mounted) return;
    ref.invalidate(quotationUnitsProvider);
    setState(() {
      if (_items.isNotEmpty) _items.last.unitId = unit.id;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final items = <QuotationDraftItem>[];
    for (final draft in _items) {
      final quantity = double.tryParse(draft.quantity.text.replaceAll(',', ''));
      final unitPrice = double.tryParse(
        draft.unitPrice.text.replaceAll(',', ''),
      );
      if (draft.unitId == null || quantity == null || unitPrice == null) {
        setState(() => _error = 'Check every quotation item and unit.');
        return;
      }
      items.add(
        QuotationDraftItem(
          name: draft.name.text,
          description: draft.description.text,
          unitId: draft.unitId!,
          quantity: quantity,
          unitPrice: unitPrice,
        ),
      );
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(quotationRepositoryProvider);
      final parsedTransport =
          double.tryParse(_transport.text.replaceAll(',', '')) ?? 0;
      final parsedTerms = _terms.text
          .split('\n')
          .map((term) => term.trim())
          .where((term) => term.isNotEmpty)
          .toList(growable: false);
      final expiresAt = DateTime.now().add(Duration(days: _validityDays));
      final currentProfile = ref.read(currentProfileProvider).asData?.value;
      final companyLogoUrl = currentProfile?.avatarUrl.trim() ?? '';
      final effectiveRequestId = (_requestId ?? '').trim();
      final effectiveCustomerId = effectiveRequestId.isEmpty
          ? (currentProfile?.userId.trim() ?? '')
          : (_customerId ?? '').trim();
      if (_manualClientMode &&
          _manualClientName.trim().isEmpty &&
          _manualClientPhone.trim().isEmpty) {
        final ok = await _openManualClientDialog();
        if (!ok || !mounted) {
          setState(() => _busy = false);
          return;
        }
      }
      final quotation = _isEditing
          ? await repo.update(
              id: widget.quotationId!,
              customerId: (_customerId ?? '').trim(),
              requestId: effectiveRequestId,
              items: items,
              customerName: _manualClientMode ? _manualClientName : '',
              customerPhone: _manualClientMode ? _manualClientPhone : '',
              customerEmail: _manualClientMode ? _manualClientEmail : '',
              customerLocation: _manualClientMode ? _manualClientLocation : '',
              companyLogoUrl: companyLogoUrl,
              transportAmount: parsedTransport,
              terms: parsedTerms,
              notes: _notes.text,
              paymentMethod: _paymentMethod,
              paymentDetails: _paymentDetails(),
              expiresAt: expiresAt,
              topology: _topology,
            )
          : await repo.create(
              customerId: effectiveCustomerId,
              requestId: effectiveRequestId,
              idempotencyKey: _idempotencyKey ??= const Uuid().v4(),
              items: items,
              customerName: _manualClientMode ? _manualClientName : '',
              customerPhone: _manualClientMode ? _manualClientPhone : '',
              customerEmail: _manualClientMode ? _manualClientEmail : '',
              customerLocation: _manualClientMode ? _manualClientLocation : '',
              companyLogoUrl: companyLogoUrl,
              transportAmount: parsedTransport,
              terms: parsedTerms,
              notes: _notes.text,
              paymentMethod: _paymentMethod,
              paymentDetails: _paymentDetails(),
              expiresAt: expiresAt,
              topology: _topology,
            );
      _idempotencyKey = null;
      ref.invalidate(quotationsProvider(null));
      if (_isEditing) {
        ref.invalidate(quotationProvider(widget.quotationId!));
      }
      if (!mounted) return;
      context.go('/quotations/${Uri.encodeComponent(quotation.id)}');
    } on QuotationsUnavailable {
      if (mounted) {
        setState(
          () => _error = _isEditing
              ? 'This quotation could not be updated. It may have been accepted, rejected, or expired.'
              : 'The quotation could not be created. Confirm the request and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, String> _paymentDetails() {
    final primary = _paymentPrimary.text.trim();
    final secondary = _paymentSecondary.text.trim();
    return switch (_paymentMethod) {
      'TILL' => {'till_number': primary},
      'PAYBILL' => {'paybill_number': primary, 'account_number': secondary},
      'BANK' => {'bank_name': primary, 'account_number': secondary},
      'OTHER' => {'instructions': primary},
      _ => const {},
    };
  }
}

class _QuotationLineDraft {
  final name = TextEditingController();
  final description = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitPrice = TextEditingController();
  String? unitId;

  void dispose() {
    name.dispose();
    description.dispose();
    quantity.dispose();
    unitPrice.dispose();
  }
}

class _QuotationItemEditor extends StatelessWidget {
  const _QuotationItemEditor({
    required this.index,
    required this.draft,
    required this.units,
    required this.canRemove,
    required this.enabled,
    required this.onRemove,
  });

  final int index;
  final _QuotationLineDraft draft;
  final List<QuotationUnit> units;
  final bool canRemove;
  final bool enabled;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Item ${index + 1}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'Remove item',
                  onPressed: enabled ? onRemove : null,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          TextFormField(
            controller: draft.name,
            enabled: enabled,
            validator: (value) => AppValidators.requiredText(value, max: 120),
            decoration: const InputDecoration(
              labelText: 'Item or service',
              prefixIcon: Icon(Icons.build_outlined),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String>(
            key: ValueKey(
              'quotation-unit-$index-${draft.unitId}-${units.length}',
            ),
            initialValue: units.any((unit) => unit.id == draft.unitId)
                ? draft.unitId
                : null,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Unit',
              prefixIcon: Icon(Icons.straighten_outlined),
            ),
            items: [
              for (final unit in units)
                DropdownMenuItem(
                  value: unit.id,
                  child: Text(
                    unit.symbol.isEmpty
                        ? unit.name
                        : '${unit.name} (${unit.symbol})',
                  ),
                ),
            ],
            validator: (value) => value == null ? 'Choose a unit' : null,
            onChanged: enabled ? (value) => draft.unitId = value : null,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: draft.quantity,
                  enabled: enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  validator: (value) {
                    final parsed = double.tryParse(value?.trim() ?? '');
                    return parsed == null || parsed <= 0
                        ? 'Enter quantity'
                        : null;
                  },
                  decoration: const InputDecoration(labelText: 'Quantity'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TextFormField(
                  controller: draft.unitPrice,
                  enabled: enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  validator: (value) =>
                      AppValidators.money(value, max: 10000000),
                  decoration: const InputDecoration(
                    labelText: 'Unit price',
                    prefixText: 'KES  ',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: draft.description,
            enabled: enabled,
            maxLines: 2,
            maxLength: 300,
            validator: (value) => AppValidators.description(value, max: 300),
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateUnitDialog extends ConsumerStatefulWidget {
  const _CreateUnitDialog();

  @override
  ConsumerState<_CreateUnitDialog> createState() => _CreateUnitDialogState();
}

class _CreateUnitDialogState extends ConsumerState<_CreateUnitDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _singular = TextEditingController();
  final _plural = TextEditingController();
  final _symbol = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _singular.dispose();
    _plural.dispose();
    _symbol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Create quotation unit'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                validator: (value) =>
                    AppValidators.requiredText(value, max: 80),
                decoration: const InputDecoration(labelText: 'Unit name'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _singular,
                validator: (value) =>
                    AppValidators.requiredText(value, max: 50),
                decoration: const InputDecoration(labelText: 'Singular name'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _plural,
                validator: (value) =>
                    AppValidators.requiredText(value, max: 50),
                decoration: const InputDecoration(labelText: 'Plural name'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _symbol,
                maxLength: 12,
                decoration: const InputDecoration(labelText: 'Symbol'),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(_error!),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Creating…' : 'Create unit'),
      ),
    ],
  );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final unit = await ref
          .read(quotationRepositoryProvider)
          .createUnit(
            name: _name.text,
            singularName: _singular.text,
            pluralName: _plural.text,
            symbol: _symbol.text,
          );
      if (mounted) Navigator.of(context).pop(unit);
    } on QuotationsUnavailable {
      if (mounted) setState(() => _error = 'Could not create this unit.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.title, required this.onRetry});

  final String title;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => SystemStateView(
    variant: SystemStateVariant.offline,
    statusLabel: 'Temporarily unavailable',
    title: title,
    body: 'Check your connection and try again.',
    primaryLabel: 'Try again',
    onPrimary: onRetry,
  );
}

class _CreateQuotationDenied extends StatelessWidget {
  const _CreateQuotationDenied();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(fallback: '/quotations'),
      title: const Text('Create quotation'),
    ),
    body: SystemStateView(
      variant: SystemStateVariant.noAccess,
      statusLabel: 'Provider account required',
      title: 'Only providers can create quotations',
      body:
          'Use an ISP or technician account to prepare an itemized quotation.',
      primaryLabel: 'Back to quotations',
      onPrimary: () => context.go('/quotations'),
    ),
  );
}
