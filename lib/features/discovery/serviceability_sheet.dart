import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_tokens.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import 'data/geo_serviceability_repository.dart';

class ServiceabilitySheet extends ConsumerStatefulWidget {
  const ServiceabilitySheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const ServiceabilitySheet(),
    );
  }

  @override
  ConsumerState<ServiceabilitySheet> createState() =>
      _ServiceabilitySheetState();
}

class _ServiceabilitySheetState extends ConsumerState<ServiceabilitySheet> {
  final _countyCtrl = TextEditingController();
  final _townCtrl = TextEditingController();
  final _estateCtrl = TextEditingController();
  bool _checking = false;
  bool _joining = false;
  ServiceabilityResult? _result;

  @override
  void initState() {
    super.initState();
    _countyCtrl.text = ref.read(selectedCountyProvider) ?? 'Nairobi';
  }

  @override
  void dispose() {
    _countyCtrl.dispose();
    _townCtrl.dispose();
    _estateCtrl.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final county = _countyCtrl.text.trim();
    if (county.isEmpty) return;
    setState(() => _checking = true);
    try {
      final res = await ref
          .read(geoServiceabilityRepositoryProvider)
          .checkServiceability(
            county: county,
            town: _townCtrl.text.trim(),
            estate: _estateCtrl.text.trim(),
          );
      if (mounted) setState(() => _result = res);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not check serviceability: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _joinWaitlist() async {
    final allowed = await requireSignedIn(
      context,
      ref,
      next: '/area-check',
      reason: 'Sign in to join the coverage waitlist for this area and return to area check.',
    );
    if (!allowed || !mounted) return;
    setState(() => _joining = true);
    try {
      await ref
          .read(geoServiceabilityRepositoryProvider)
          .joinWaitlist(
            county: _countyCtrl.text.trim(),
            town: _townCtrl.text.trim(),
            estate: _estateCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Added to serviceability waitlist!')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not join waitlist: $e')));
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Check Area Serviceability',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _countyCtrl,
              decoration: const InputDecoration(labelText: 'County'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _townCtrl,
              decoration: const InputDecoration(labelText: 'Town / Sub-county'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _estateCtrl,
              decoration: const InputDecoration(labelText: 'Estate / Building'),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _checking ? null : _check,
                child: _checking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Check Coverage'),
              ),
            ),
            if (_result != null) ...[
              const SizedBox(height: AppSpacing.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _result!.serviceable
                            ? 'Covered (${_result!.providerCount} providers)'
                            : 'Not Covered Yet',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(_result!.message),
                      if (!_result!.serviceable) ...[
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton.icon(
                          onPressed: _joining ? null : _joinWaitlist,
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: const Text('Join Coverage Waitlist'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
