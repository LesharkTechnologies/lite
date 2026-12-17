import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/security/admin_pin_lock.dart';
import '../../core/security/secure_screen.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../media/media_repository.dart';
import 'data/profile_repository.dart';
import 'providers.dart';

class IdentityUploadScreen extends ConsumerStatefulWidget {
  const IdentityUploadScreen({super.key});

  @override
  ConsumerState<IdentityUploadScreen> createState() =>
      _IdentityUploadScreenState();
}

class _IdentityUploadScreenState extends ConsumerState<IdentityUploadScreen> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();
  String _type = 'national_id';
  String? _front;
  String? _back;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _submittedRecord;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    try {
      final res = await ref
          .read(safeDioProvider)
          .get<Map<String, dynamic>>('/identity/status');
      final data = res.data?['data'];
      if (mounted && data is Map) {
        final m = Map<String, dynamic>.from(data);
        final idNum = '${m['id_number'] ?? ''}'.trim();
        final st = '${m['status'] ?? m['identity_status'] ?? ''}'.trim();
        if (idNum.isNotEmpty || (st.isNotEmpty && st != 'unverified')) {
          setState(() => _submittedRecord = m);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SecureScreen(
    child: Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/profile'),
        title: const Text('Identity document'),
      ),
    body: Material(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Form(
            key: _form,
            child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Verify your identity',
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Upload clear, well-lit photos of your document so we can verify your account quickly.',
              ),
              if (_submittedRecord != null) ...[
                const SizedBox(height: 16),
                RaisedPanel(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Submitted private record (masked)',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if ('${_submittedRecord!['document_type'] ?? ''}'
                          .isNotEmpty)
                        Text(
                          'Document: ${_submittedRecord!['document_type']}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if ('${_submittedRecord!['id_number'] ?? ''}'.isNotEmpty)
                        Text(
                          'ID / Permit Number: ${maskPrivateRecord('${_submittedRecord!['id_number']}')}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      if ('${_submittedRecord!['phone'] ?? ''}'.isNotEmpty)
                        Text(
                          'Phone: ${maskPrivateRecord('${_submittedRecord!['phone']}')}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      Text(
                        'Status: ${_submittedRecord!['status'] ?? _submittedRecord!['identity_status'] ?? 'submitted'} · Documents stored securely',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Document type'),
                items: const [
                  DropdownMenuItem(
                    value: 'national_id',
                    child: Text('National ID'),
                  ),
                  DropdownMenuItem(value: 'passport', child: Text('Passport')),
                  DropdownMenuItem(
                    value: 'business_permit',
                    child: Text('Business permit'),
                  ),
                  DropdownMenuItem(
                    value: 'driving_license',
                    child: Text('Driving licence'),
                  ),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _type = value ?? _type),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _number,
                enabled: !_busy,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter the document number'
                    : null,
                decoration: const InputDecoration(labelText: 'Document number'),
              ),
              const SizedBox(height: 20),
              MediaUploadPlaceholder(
                url: _front,
                kind: MediaKind.identityDocument,
                label: 'Upload document front / photo page',
                onUploaded: (url) => setState(() => _front = url),
              ),
              if (_type == 'national_id') ...[
                const SizedBox(height: 16),
                MediaUploadPlaceholder(
                  url: _back,
                  kind: MediaKind.identityDocument,
                  label: 'Upload document back',
                  onUploaded: (url) => setState(() => _back = url),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.verified_user_outlined),
                label: Text(_busy ? 'Submitting…' : 'Submit for verification'),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
),
);

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_front == null || (_type == 'national_id' && _back == null)) {
      setState(() => _error = 'Upload every required document image.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .submitIdentity(
            frontUrl: _front!,
            backUrl: _back,
            documentType: _type,
            idNumber: _number.text,
          );
      ref.invalidate(profileCompletionProvider);
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Identity document submitted.')),
      );
      context.pop();
    } on ProfileUnavailable {
      if (mounted) {
        setState(() => _error = 'Could not submit the document. Try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not submit the document. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
