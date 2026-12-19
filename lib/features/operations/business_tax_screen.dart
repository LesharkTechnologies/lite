import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import 'data/operations_repository.dart';

class BusinessTaxScreen extends ConsumerStatefulWidget {
  const BusinessTaxScreen({super.key});

  @override
  ConsumerState<BusinessTaxScreen> createState() => _BusinessTaxScreenState();
}

class _BusinessTaxScreenState extends ConsumerState<BusinessTaxScreen> {
  final _bizFormKey = GlobalKey<FormState>();
  final _taxFormKey = GlobalKey<FormState>();
  final _legalNameCtrl = TextEditingController();
  final _regNoCtrl = TextEditingController();
  final _taxNoCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _taxNameCtrl = TextEditingController();
  final _taxRateCtrl = TextEditingController();
  bool _loaded = false;
  bool _savingBiz = false;
  bool _savingTax = false;

  @override
  void dispose() {
    _legalNameCtrl.dispose();
    _regNoCtrl.dispose();
    _taxNoCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _taxNameCtrl.dispose();
    _taxRateCtrl.dispose();
    super.dispose();
  }

  String _errorMessage(Object error, String fallback) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final msg = (data['message'] ?? data['error'] ?? '').toString().trim();
        if (msg.isNotEmpty) return msg;
      }
      if (error.response == null) {
        return 'Can’t connect to server. Check your internet connection.';
      }
    }
    return fallback;
  }

  Future<void> _saveBusinessProfile() async {
    if (!(_bizFormKey.currentState?.validate() ?? false)) return;
    setState(() => _savingBiz = true);
    try {
      await ref.read(operationsRepositoryProvider).updateBusinessProfile({
        'legal_name': _legalNameCtrl.text.trim(),
        'registration_number': _regNoCtrl.text.trim(),
        'tax_number': _taxNoCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
      });
      ref.invalidate(myBusinessProfileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Business profile saved.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_errorMessage(e, 'Could not save business profile.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _savingBiz = false);
    }
  }

  Future<void> _addTaxRate() async {
    if (!(_taxFormKey.currentState?.validate() ?? false)) return;
    final rate = double.tryParse(_taxRateCtrl.text.trim()) ?? 0;
    setState(() => _savingTax = true);
    try {
      await ref.read(operationsRepositoryProvider).createTaxRate(
            name: _taxNameCtrl.text.trim(),
            rate: rate,
          );
      _taxNameCtrl.clear();
      _taxRateCtrl.clear();
      ref.invalidate(myTaxRatesProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_errorMessage(e, 'Could not add tax rate.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _savingTax = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bizAsync = ref.watch(myBusinessProfileProvider);
    final taxAsync = ref.watch(myTaxRatesProvider);

    bizAsync.whenData((data) {
      if (!_loaded) {
        _loaded = true;
        _legalNameCtrl.text =
            (data['legal_name'] ?? data['business_name'] ?? '').toString();
        _regNoCtrl.text = (data['registration_number'] ?? '').toString();
        _taxNoCtrl.text =
            (data['tax_number'] ?? data['tax_pin'] ?? '').toString();
        _addressCtrl.text = (data['address'] ?? '').toString();
        _phoneCtrl.text = (data['phone'] ?? '').toString();
        _emailCtrl.text = (data['email'] ?? '').toString();
      }
    });

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Business Profile & Tax Rates'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Form(
                    key: _bizFormKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Business Details',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          controller: _legalNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Legal / Business Name *',
                          ),
                          validator: (v) =>
                              (v == null || v.trim().isEmpty) ? 'Required' : null,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _regNoCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Registration Number',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: TextFormField(
                                controller: _taxNoCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Tax / KRA PIN',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          controller: _addressCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Physical / Billing Address',
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _phoneCtrl,
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(
                                  labelText: 'Business Phone',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: TextFormField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  labelText: 'Business Email',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: _savingBiz ? null : _saveBusinessProfile,
                            child: _savingBiz
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('Save Business Profile'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Form(
                    key: _taxFormKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Custom Tax Rates',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: _taxNameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Tax Name (e.g. VAT)',
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty)
                                    ? 'Required'
                                    : null,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: TextFormField(
                                controller: _taxRateCtrl,
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: const InputDecoration(
                                  labelText: 'Rate (%)',
                                ),
                                validator: (v) {
                                  final n = double.tryParse(v?.trim() ?? '');
                                  if (n == null || n < 0 || n > 100) {
                                    return '0-100';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        FilledButton.tonal(
                          onPressed: _savingTax ? null : _addTaxRate,
                          child: const Text('Add Tax Rate'),
                        ),
                        const Divider(height: AppSpacing.lg),
                        taxAsync.when(
                          loading: () => const Center(child: CircularProgressIndicator()),
                          error: (_, _) => const Text('Could not load tax rates.'),
                          data: (list) {
                            if (list.isEmpty) {
                              return const Text('No custom tax rates.');
                            }
                            return Column(
                              children: [
                                for (final t in list)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text((t['name'] ?? 'Tax').toString()),
                                    subtitle: Text('${t['rate'] ?? 0}%'),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () async {
                                        await ref
                                            .read(operationsRepositoryProvider)
                                            .deleteTaxRate((t['id'] ?? '').toString());
                                        ref.invalidate(myTaxRatesProvider);
                                      },
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
