import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../operations/data/operations_repository.dart';
import 'data/isp_package_model.dart';
import 'data/isp_providers.dart';

class IspPackagesView extends ConsumerStatefulWidget {
  const IspPackagesView({super.key});

  @override
  ConsumerState<IspPackagesView> createState() => _IspPackagesViewState();
}

class _IspPackagesViewState extends ConsumerState<IspPackagesView> {
  int _filterIndex = 0; // 0: All, 1: Home, 2: Business
  bool _isPopulating = false;

  Future<void> _handlePopulateTemplates({
    required bool home,
    required bool business,
  }) async {
    setState(() => _isPopulating = true);
    final scaffold = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    try {
      final repo = ref.read(ispRepositoryProvider);
      final count = await repo.populateStarterTemplates(
        includeHome: home,
        includeBusiness: business,
      );
      ref.invalidate(myIspPackagesProvider);
      scaffold.showSnackBar(
        SnackBar(
          content: Text(
            'Added $count starter package${count == 1 ? '' : 's'} successfully!',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Failed to add starter packages: $e'),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPopulating = false);
    }
  }

  void _openPackageEditor([IspPackageModel? existing]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _PackageEditorSheet(
        existing: existing,
        onSaved: () {
          ref.invalidate(myIspPackagesProvider);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  Future<void> _togglePackageActive(IspPackageModel package) async {
    final scaffold = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    try {
      final repo = ref.read(ispRepositoryProvider);
      await repo.updatePackage(package.id, {
        'name': package.name,
        'category': package.category,
        'speed_value': package.speedValue,
        'speed_unit': package.speedUnit,
        'base_price': package.basePrice,
        'billing_cycle': package.billingCycle,
        'capacity_type': package.capacityType,
        'description': package.description,
        'tier': package.tier,
        'is_active': !package.isActive,
      });
      ref.invalidate(myIspPackagesProvider);
    } catch (e) {
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Failed to update package: $e'),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _deletePackage(IspPackageModel package) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete package?'),
        content: Text(
          'Are you sure you want to remove "${package.name}"? Customers won’t be able to select it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    if (!mounted) return;

    final scaffold = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    try {
      final repo = ref.read(ispRepositoryProvider);
      try {
        await repo.deletePackage(package.id);
      } catch (_) {
        await repo.archivePackage(package.id);
      }
      ref.invalidate(myIspPackagesProvider);
      scaffold.showSnackBar(
        SnackBar(
          content: Text('"${package.name}" removed.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Failed to remove package: $e'),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openCountyPriceDialog(IspPackageModel pkg) async {
    final countyCtrl = TextEditingController();
    final priceCtrl = TextEditingController(
      text: pkg.basePrice > 0 ? pkg.basePrice.toStringAsFixed(0) : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text('County Price · ${pkg.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: countyCtrl,
              decoration: const InputDecoration(
                labelText: 'County (e.g. Nairobi)',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Price (KES)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true && countyCtrl.text.trim().isNotEmpty) {
      final price = num.tryParse(priceCtrl.text.trim()) ?? 0;
      if (price > 0) {
        await ref
            .read(operationsRepositoryProvider)
            .setPackageCountyPrice(
              packageId: pkg.id,
              county: countyCtrl.text.trim(),
              price: price,
            );
        ref.invalidate(myIspPackagesProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('County price updated.')),
          );
        }
      }
    }
    countyCtrl.dispose();
    priceCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final packagesAsync = ref.watch(myIspPackagesProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final packagesAppBar = AppBar(
      leading: const AppBackButton(fallback: '/isp'),
      title: const Text('Internet Packages'),
    );

    return packagesAsync.when(
      loading: () => Scaffold(
        appBar: packagesAppBar,
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: packagesAppBar,
        body: SystemStateView(
          variant: SystemStateVariant.error,
          title: 'Unable to load packages',
          body: 'Check your connection or try again.',
          primaryLabel: 'Retry',
          onPrimary: () => ref.invalidate(myIspPackagesProvider),
        ),
      ),
      data: (packages) {
        final homePackages = packages
            .where((p) => p.isHomePackage)
            .toList(growable: false);
        final businessPackages = packages
            .where((p) => p.isBusinessPackage)
            .toList(growable: false);

        final filtered = switch (_filterIndex) {
          1 => homePackages,
          2 => businessPackages,
          _ => packages,
        };

        return Scaffold(
          appBar: packagesAppBar,
          body: RefreshIndicator(
            onRefresh: () => ref.refresh(myIspPackagesProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.lg,
                AppSpacing.screen,
                100,
              ),
              children: [
                // Header row
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Internet packages',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Manage speeds, pricing, and plans for home and business clients.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => _openPackageEditor(),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add plan'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),

                // Filter Segment
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Text('All (${packages.length})'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: const Icon(Icons.home_outlined),
                      label: Text('Home (${homePackages.length})'),
                    ),
                    ButtonSegment(
                      value: 2,
                      icon: const Icon(Icons.business_outlined),
                      label: Text('Business (${businessPackages.length})'),
                    ),
                  ],
                  selected: {_filterIndex},
                  onSelectionChanged: (val) =>
                      setState(() => _filterIndex = val.first),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Starter Templates Banner (visible if 0 packages or if fewer than 5)
                if (packages.length < 10) ...[
                  _StarterTemplatesBanner(
                    isPopulating: _isPopulating,
                    homeCount: homePackages.length,
                    businessCount: businessPackages.length,
                    onPopulateHome: () =>
                        _handlePopulateTemplates(home: true, business: false),
                    onPopulateBusiness: () =>
                        _handlePopulateTemplates(home: false, business: true),
                    onPopulateAll: () =>
                        _handlePopulateTemplates(home: true, business: true),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],

                // Packages List
                if (filtered.isEmpty)
                  SoftSurface(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 36,
                        horizontal: 16,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 48,
                            color: scheme.primary.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _filterIndex == 1
                                ? 'No Home packages uploaded yet'
                                : _filterIndex == 2
                                ? 'No Business packages uploaded yet'
                                : 'No internet packages uploaded yet',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Upload speeds and monthly pricing or use our 5 standard placeholders.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.tonalIcon(
                            onPressed: () => _openPackageEditor(),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add your first plan'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final pkg in filtered) ...[
                    _PackageTile(
                      package: pkg,
                      onEdit: () => _openPackageEditor(pkg),
                      onToggleActive: () => _togglePackageActive(pkg),
                      onDelete: () => _deletePackage(pkg),
                      onCountyPrice: () => _openCountyPriceDialog(pkg),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StarterTemplatesBanner extends StatelessWidget {
  const _StarterTemplatesBanner({
    required this.isPopulating,
    required this.homeCount,
    required this.businessCount,
    required this.onPopulateHome,
    required this.onPopulateBusiness,
    required this.onPopulateAll,
  });

  final bool isPopulating;
  final int homeCount;
  final int businessCount;
  final VoidCallback onPopulateHome;
  final VoidCallback onPopulateBusiness;
  final VoidCallback onPopulateAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: scheme.primary, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Quick Setup: Standard Packages',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: scheme.primary,
                  ),
                ),
              ),
              if (isPopulating)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Upload 5 standard plans for both Home (10, 20, 50, 100, 200 Mbps) and Business (30, 50, 100, 200, 500 Mbps) with realistic Kenya market pricing in one click. You can customize them anytime.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (homeCount < 5)
                ActionChip(
                  avatar: const Icon(Icons.home_outlined, size: 16),
                  label: const Text('+ 5 Home Plans'),
                  onPressed: isPopulating ? null : onPopulateHome,
                ),
              if (businessCount < 5)
                ActionChip(
                  avatar: const Icon(Icons.business_outlined, size: 16),
                  label: const Text('+ 5 Business Plans'),
                  onPressed: isPopulating ? null : onPopulateBusiness,
                ),
              if (homeCount == 0 && businessCount == 0)
                FilledButton.tonalIcon(
                  onPressed: isPopulating ? null : onPopulateAll,
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('Add all 10 standard plans'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PackageTile extends StatelessWidget {
  const _PackageTile({
    required this.package,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
    required this.onCountyPrice,
  });

  final IspPackageModel package;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;
  final VoidCallback onCountyPrice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: package.isActive
          ? scheme.surface
          : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: package.isActive
                  ? scheme.outlineVariant
                  : scheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top line: Name & Tier & Status
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: package.isBusinessPackage
                          ? scheme.tertiaryContainer
                          : scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          package.isBusinessPackage
                              ? Icons.business_rounded
                              : Icons.home_rounded,
                          size: 14,
                          color: package.isBusinessPackage
                              ? scheme.onTertiaryContainer
                              : scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          package.isBusinessPackage ? 'Business' : 'Home',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: package.isBusinessPackage
                                ? scheme.onTertiaryContainer
                                : scheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      package.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Switch.adaptive(
                    value: package.isActive,
                    onChanged: (_) => onToggleActive(),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Middle: Speed & Price
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.speed_rounded,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          package.formattedSpeed,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    package.formattedPrice,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),

              if (package.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  package.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],

              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 6),

              // Bottom Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: onCountyPrice,
                    icon: const Icon(Icons.location_city_outlined, size: 16),
                    label: const Text(
                      'County Price',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onDelete,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 16,
                      color: scheme.error,
                    ),
                    label: Text(
                      'Remove',
                      style: TextStyle(color: scheme.error, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text(
                      'Edit plan',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PackageEditorSheet extends ConsumerStatefulWidget {
  const _PackageEditorSheet({this.existing, required this.onSaved});

  final IspPackageModel? existing;
  final VoidCallback onSaved;

  @override
  ConsumerState<_PackageEditorSheet> createState() =>
      _PackageEditorSheetState();
}

class _PackageEditorSheetState extends ConsumerState<_PackageEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _speedCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _descCtrl;
  late String _tier;
  late String _speedUnit;
  late String _billingCycle;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _speedCtrl = TextEditingController(
      text: p != null && p.speedValue > 0
          ? (p.speedValue % 1 == 0
                ? p.speedValue.toInt().toString()
                : p.speedValue.toString())
          : '',
    );
    _priceCtrl = TextEditingController(
      text: p != null && p.basePrice > 0
          ? (p.basePrice % 1 == 0
                ? p.basePrice.toInt().toString()
                : p.basePrice.toString())
          : '',
    );
    _descCtrl = TextEditingController(text: p?.description ?? '');
    _tier = p?.isBusinessPackage == true ? 'business' : 'home';
    _speedUnit = p?.speedUnit.isNotEmpty == true ? p!.speedUnit : 'Mbps';
    _billingCycle = p?.billingCycle.isNotEmpty == true
        ? p!.billingCycle
        : 'monthly';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _speedCtrl.dispose();
    _priceCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final scaffold = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    try {
      final repo = ref.read(ispRepositoryProvider);
      final speedVal = double.tryParse(_speedCtrl.text.trim()) ?? 0;
      final priceVal = double.tryParse(_priceCtrl.text.trim()) ?? 0;

      final data = <String, dynamic>{
        'name': _nameCtrl.text.trim(),
        'category': 'pppoe',
        'speed_value': speedVal,
        'speed_unit': _speedUnit,
        'base_price': priceVal,
        'billing_cycle': _billingCycle,
        'capacity_type': 'unlimited',
        'description': _descCtrl.text.trim(),
        'tier': _tier,
        'is_active': widget.existing?.isActive ?? true,
      };

      if (widget.existing != null) {
        await repo.updatePackage(widget.existing!.id, data);
      } else {
        await repo.createPackage(data);
      }

      widget.onSaved();
    } catch (e) {
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Failed to save package: $e'),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isEdit = widget.existing != null;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                isEdit ? 'Edit internet package' : 'New internet package',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Configure speeds, monthly pricing, and category for customer display.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Tier: Home or Business
              Text(
                'Package category',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'home',
                    icon: Icon(Icons.home_outlined),
                    label: Text('Home Internet'),
                  ),
                  ButtonSegment(
                    value: 'business',
                    icon: Icon(Icons.business_outlined),
                    label: Text('Business Internet'),
                  ),
                ],
                selected: {_tier},
                onSelectionChanged: (val) => setState(() => _tier = val.first),
              ),
              const SizedBox(height: AppSpacing.md),

              // Package Name
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Package name *',
                  hintText: _tier == 'home'
                      ? 'e.g. Gold Home 50'
                      : 'e.g. Biz Pro 50',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.label_outline_rounded),
                ),
                validator: (val) => val == null || val.trim().isEmpty
                    ? 'Please enter a package name'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),

              // Speed Value & Unit
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _speedCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Speed *',
                        hintText: 'e.g. 50',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.speed_rounded),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Enter speed';
                        }
                        final num = double.tryParse(val.trim());
                        if (num == null || num <= 0) return 'Invalid speed';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: DropdownButtonFormField<String>(
                      initialValue: _speedUnit,
                      decoration: const InputDecoration(
                        labelText: 'Unit',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Mbps', child: Text('Mbps')),
                        DropdownMenuItem(value: 'Gbps', child: Text('Gbps')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _speedUnit = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Price & Billing Cycle
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _priceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Base Price (KES) *',
                        hintText: 'e.g. 3500',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.payments_outlined),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Enter price';
                        }
                        final num = double.tryParse(val.trim());
                        if (num == null || num < 0) return 'Invalid price';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: DropdownButtonFormField<String>(
                      initialValue: _billingCycle,
                      decoration: const InputDecoration(
                        labelText: 'Cycle',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'monthly',
                          child: Text('Monthly'),
                        ),
                        DropdownMenuItem(
                          value: 'weekly',
                          child: Text('Weekly'),
                        ),
                        DropdownMenuItem(
                          value: 'yearly',
                          child: Text('Yearly'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _billingCycle = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Description
              TextFormField(
                controller: _descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Features & Description',
                  hintText: 'e.g. Unlimited downloads, free WiFi router, 24/7 technical support.',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.description_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Save button
              FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(isEdit ? 'Update package' : 'Create package'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
