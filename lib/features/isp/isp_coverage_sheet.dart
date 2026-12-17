import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/county_picker_sheet.dart';
import '../discovery/providers.dart';
import '../profile/providers.dart';
import 'data/isp_providers.dart';

class IspCoverageSheet extends ConsumerStatefulWidget {
  const IspCoverageSheet({
    super.key,
    required this.initialMainCounty,
    required this.initialSubCounty,
    required this.initialWorkingCounties,
    required this.onSaved,
  });

  final String initialMainCounty;
  final String initialSubCounty;
  final List<String> initialWorkingCounties;
  final VoidCallback onSaved;

  static Future<void> show(
    BuildContext context, {
    required String initialMainCounty,
    required String initialSubCounty,
    required List<String> initialWorkingCounties,
    required VoidCallback onSaved,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => IspCoverageSheet(
        initialMainCounty: initialMainCounty,
        initialSubCounty: initialSubCounty,
        initialWorkingCounties: initialWorkingCounties,
        onSaved: onSaved,
      ),
    );
  }

  @override
  ConsumerState<IspCoverageSheet> createState() => _IspCoverageSheetState();
}

class _IspCoverageSheetState extends ConsumerState<IspCoverageSheet> {
  late String _mainCounty;
  late final TextEditingController _subCountyCtrl;
  late final Set<String> _workingCounties;
  String _searchQuery = '';
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _mainCounty = widget.initialMainCounty.isNotEmpty
        ? widget.initialMainCounty
        : (CountyPickerSheet.counties.contains('Nairobi')
              ? 'Nairobi'
              : CountyPickerSheet.counties.first);
    _subCountyCtrl = TextEditingController(text: widget.initialSubCounty);
    _workingCounties = Set<String>.from(widget.initialWorkingCounties);
    if (_mainCounty.isNotEmpty) {
      _workingCounties.add(_mainCounty);
    }
  }

  @override
  void dispose() {
    _subCountyCtrl.dispose();
    super.dispose();
  }

  void _toggleCounty(String county) {
    setState(() {
      if (_workingCounties.contains(county)) {
        if (county == _mainCounty) {
          // If unselecting main county, don't allow or warn
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Your main working county must be included in coverage.',
              ),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
          return;
        }
        _workingCounties.remove(county);
      } else {
        _workingCounties.add(county);
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final scaffold = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    try {
      final repo = ref.read(ispRepositoryProvider);
      final countyList = _workingCounties.toList(growable: false)..sort();
      await repo.updateCoverage(
        mainCounty: _mainCounty,
        subCounty: _subCountyCtrl.text.trim(),
        workingCounties: countyList,
      );

      ref.invalidate(myIspProfileProvider);
      ref.invalidate(myIspPackagesProvider);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(allIspsProvider);
      ref.invalidate(featuredIspsProvider);
      widget.onSaved();
      if (mounted) {
        Navigator.of(context).pop();
        scaffold.showSnackBar(
          SnackBar(
            content: Text(
              'Coverage updated: Main county is $_mainCounty (${countyList.length} counties served).',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '').replaceFirst('IspRepositoryException: ', '');
      if (mounted) {
        setState(() => _saveError = cleanMsg);
      }
      scaffold.showSnackBar(
        SnackBar(
          content: Text('Failed to update coverage: $cleanMsg'),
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

    final visibleCounties = CountyPickerSheet.counties
        .where((c) {
          if (_searchQuery.isEmpty) return true;
          return c.toLowerCase().contains(_searchQuery.toLowerCase());
        })
        .toList(growable: false);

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
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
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
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Working places & coverage',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Set your main working county and all counties you serve.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            if (_saveError != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _saveError!,
                        style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: scheme.onErrorContainer, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => setState(() => _saveError = null),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),

            Expanded(
              child: ListView(
                children: [
                  // Main Working County Picker
                  Text(
                    'Main Working County *',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _mainCounty,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.location_on_rounded),
                      helperText: 'Shown as your primary base of operations to customers',
                    ),
                    items: CountyPickerSheet.counties.map((c) {
                      return DropdownMenuItem(value: c, child: Text(c));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _mainCounty = val;
                          _workingCounties.add(val);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Sub-county / Town (optional)
                  TextFormField(
                    controller: _subCountyCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Primary Town / Sub-county (optional)',
                      hintText: 'e.g. Westlands, Kilimani, Thika, Nakuru CBD',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.apartment_rounded),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Working Counties & Coverage Areas
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'All Served Counties (${_workingCounties.length} selected)',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            if (_workingCounties.length ==
                                CountyPickerSheet.counties.length) {
                              _workingCounties.clear();
                              _workingCounties.add(_mainCounty);
                            } else {
                              _workingCounties.addAll(
                                CountyPickerSheet.counties,
                              );
                            }
                          });
                        },
                        child: Text(
                          _workingCounties.length ==
                                  CountyPickerSheet.counties.length
                              ? 'Select none'
                              : 'Select all Kenya',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),

                  // Filter search
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'Search counties...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () =>
                                  setState(() => _searchQuery = ''),
                            )
                          : null,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final county in visibleCounties) ...[
                        FilterChip(
                          selected: _workingCounties.contains(county),
                          avatar: county == _mainCounty
                              ? const Icon(Icons.star_rounded, size: 16)
                              : null,
                          label: Text(
                            county == _mainCounty ? '$county (Main)' : county,
                            style: TextStyle(
                              fontWeight: county == _mainCounty
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          onSelected: (_) => _toggleCounty(county),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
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
                    label: const Text('Save working counties'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
