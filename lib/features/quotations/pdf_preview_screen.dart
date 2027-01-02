import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/utils/file_download_helper.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../profile/providers.dart';
import 'data/quotation_repository.dart';
import 'pdf_preview_pane.dart';
import 'providers.dart';

class QuotationPdfPreviewScreen extends ConsumerStatefulWidget {
  const QuotationPdfPreviewScreen({super.key, required this.quotation});

  final QuotationSummary quotation;

  @override
  ConsumerState<QuotationPdfPreviewScreen> createState() =>
      _QuotationPdfPreviewScreenState();
}

class _QuotationPdfPreviewScreenState
    extends ConsumerState<QuotationPdfPreviewScreen> {
  bool _downloading = false;
  bool _downloadingClean = false;
  WatermarkUnlockStatus? _unlockStatus;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshUnlockStatus());
  }

  Future<void> _refreshUnlockStatus() async {
    try {
      final status = await ref
          .read(quotationRepositoryProvider)
          .getWatermarkUnlockStatus(widget.quotation.id);
      if (mounted) setState(() => _unlockStatus = status);
    } catch (_) {}
  }

  Future<void> _saveCleanPdf() async {
    if (_downloadingClean) return;
    setState(() => _downloadingClean = true);
    try {
      final raw = await ref
          .read(quotationRepositoryProvider)
          .downloadCleanPdf(widget.quotation);
      final bytes = Uint8List.fromList(raw);
      final tag = widget.quotation.number.isNotEmpty
          ? widget.quotation.number
          : widget.quotation.id;
      final fileName = 'quotation-$tag-clean.pdf';
      final result = await saveQuotationFile(fileName: fileName, bytes: bytes);
      await _refreshUnlockStatus();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result ?? 'Saved watermark-free $fileName'),
          duration: const Duration(seconds: 4),
        ),
      );
    } on QuotationsUnavailable catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not download watermark-free PDF.')),
      );
    } finally {
      if (mounted) setState(() => _downloadingClean = false);
    }
  }

  Future<void> _openCleanPdfFlow(Uint8List watermarkedBytes) async {
    if (_downloadingClean) return;
    try {
      final status = await ref
          .read(quotationRepositoryProvider)
          .getWatermarkUnlockStatus(widget.quotation.id);
      if (!mounted) return;
      setState(() => _unlockStatus = status);
      if (status.unlocked) {
        await _saveCleanPdf();
        return;
      }
      final initialPhone = status.phone.isNotEmpty
          ? status.phone
          : (ref.read(currentProfileProvider).asData?.value.phone ?? '');
      final choice = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => _CleanPdfPaySheet(
          quotationId: widget.quotation.id,
          initialPhone: initialPhone,
          initialStatus: status,
        ),
      );
      if (!mounted) return;
      if (choice == 'paid') {
        await _saveCleanPdf();
      } else if (choice == 'free') {
        await _savePdf(watermarkedBytes);
      }
    } on QuotationsUnavailable catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _savePdf(Uint8List bytes) async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final fileName =
          'quotation-${widget.quotation.number.isNotEmpty ? widget.quotation.number : widget.quotation.id}.pdf';
      final result = await saveQuotationFile(fileName: fileName, bytes: bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result ?? 'Saved $fileName'),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save quotation PDF.')),
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _sharePdf(Uint8List bytes) async {
    final fileName =
        'quotation-${widget.quotation.number.isNotEmpty ? widget.quotation.number : (widget.quotation.publicCode.isNotEmpty ? widget.quotation.publicCode : widget.quotation.id)}.pdf';
    try {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open share sheet.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.quotation.number.isNotEmpty
        ? 'PDF Preview · ${widget.quotation.number}'
        : 'Quotation PDF Preview';
    final pdfAsync = ref.watch(quotationPdfBytesProvider(widget.quotation));
    final bytes = pdfAsync.asData?.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (bytes != null)
            IconButton(
              tooltip: 'Share PDF',
              onPressed: () => _sharePdf(bytes),
              icon: const Icon(Icons.share_rounded),
            ),
          if (bytes != null)
            IconButton(
              tooltip: 'Download PDF',
              onPressed: _downloading ? null : () => _savePdf(bytes),
              icon: _downloading
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded),
            ),
        ],
      ),
      body: ResponsivePageFrame(
        maxWidth: 960,
        child: pdfAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => SystemStateView(
            variant: SystemStateVariant.offline,
            statusLabel: 'PDF unavailable',
            title: 'Could not load PDF preview',
            body: 'We could not load the quotation PDF right now.',
            primaryLabel: 'Try again',
            onPrimary: () =>
                ref.invalidate(quotationPdfBytesProvider(widget.quotation)),
          ),
          data: (data) => buildEmbeddedPdfPane(
            quotation: widget.quotation,
            pdfBytes: data,
          ),
        ),
      ),
      bottomNavigationBar: bytes == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.xs,
                AppSpacing.screen,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _downloading ? null : () => _savePdf(bytes),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(_downloading ? 'Saving…' : 'Free PDF'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _downloadingClean
                          ? null
                          : () => _openCleanPdfFlow(bytes),
                      icon: _downloadingClean
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_outlined, size: 18),
                      label: Text(
                        _downloadingClean
                            ? 'Saving…'
                            : (_unlockStatus?.unlocked == true)
                                ? 'No watermark (${_unlockStatus!.downloadCount}x)'
                                : 'No watermark',
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Public quotation PDF overlay route (`/quotation/:code`) so App Links and
/// shared links open the branded PDF directly in the APK with Download & Share.
class PublicQuotationPdfScreen extends ConsumerStatefulWidget {
  const PublicQuotationPdfScreen({super.key, required this.publicCode});

  final String publicCode;

  @override
  ConsumerState<PublicQuotationPdfScreen> createState() =>
      _PublicQuotationPdfScreenState();
}

class _PublicQuotationPdfScreenState
    extends ConsumerState<PublicQuotationPdfScreen> {
  bool _downloading = false;

  String _fileName(QuotationSummary? q) {
    final tag = (q != null && q.number.isNotEmpty)
        ? q.number
        : widget.publicCode.trim();
    return 'quotation-$tag.pdf';
  }

  Future<void> _save(QuotationSummary q, Uint8List bytes) async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final result = await saveQuotationFile(
        fileName: _fileName(q),
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result ?? 'Saved ${_fileName(q)}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save quotation PDF.')),
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _share(QuotationSummary q, Uint8List bytes) async {
    try {
      await Printing.sharePdf(bytes: bytes, filename: _fileName(q));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final pdfAsync = ref.watch(publicQuotationPdfProvider(widget.publicCode));
    final loaded = pdfAsync.asData?.value;
    final q = loaded?.quotation;
    final bytes = loaded?.bytes;
    final title = (q != null && q.number.isNotEmpty)
        ? 'Quotation ${q.number}'
        : 'Quotation ${widget.publicCode}';

    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (q != null && bytes != null)
            IconButton(
              tooltip: 'Share PDF',
              onPressed: () => _share(q, bytes),
              icon: const Icon(Icons.share_rounded),
            ),
          if (q != null && bytes != null)
            IconButton(
              tooltip: 'Download PDF',
              onPressed: _downloading ? null : () => _save(q, bytes),
              icon: _downloading
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded),
            ),
        ],
      ),
      body: ResponsivePageFrame(
        maxWidth: 960,
        child: pdfAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => SystemStateView(
            variant: SystemStateVariant.offline,
            statusLabel: 'Quotation unavailable',
            title: 'Could not open quotation PDF',
            body: 'We could not load quotation ${widget.publicCode} right now.',
            primaryLabel: 'Try again',
            onPrimary: () =>
                ref.invalidate(publicQuotationPdfProvider(widget.publicCode)),
          ),
          data: (data) => buildEmbeddedPdfPane(
            quotation: data.quotation,
            pdfBytes: data.bytes,
          ),
        ),
      ),
      bottomNavigationBar: (q == null || bytes == null)
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.xs,
                AppSpacing.screen,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _share(q, bytes),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('Share PDF'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _downloading ? null : () => _save(q, bytes),
                      icon: const Icon(Icons.download_rounded),
                      label: Text(_downloading ? 'Saving…' : 'Download PDF'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _CleanPdfPaySheet extends ConsumerStatefulWidget {
  const _CleanPdfPaySheet({
    required this.quotationId,
    required this.initialPhone,
    required this.initialStatus,
  });

  final String quotationId;
  final String initialPhone;
  final WatermarkUnlockStatus initialStatus;

  @override
  ConsumerState<_CleanPdfPaySheet> createState() => _CleanPdfPaySheetState();
}

class _CleanPdfPaySheetState extends ConsumerState<_CleanPdfPaySheet> {
  late final TextEditingController _phoneCtrl = TextEditingController(
    text: widget.initialPhone,
  );
  Timer? _pollTimer;
  String _plan = 'free'; // 'free' | 'single' (KSh 30) | 'pack_2' (KSh 50 for 2 PDFs)
  bool _sending = false;
  bool _checking = false;
  bool _prompted = false;
  String? _message;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.initialStatus.unlocked &&
        widget.initialStatus.status.toLowerCase() == 'pending') {
      _prompted = true;
      _message =
          'Waiting for payment confirmation... checking automatically.';
      _startPolling();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _useCredit() async {
    setState(() {
      _sending = true;
      _error = null;
      _message = null;
    });
    try {
      final res = await ref
          .read(quotationRepositoryProvider)
          .redeemWatermarkCredit(widget.quotationId);
      if (!mounted) return;
      if (res.unlocked) {
        Navigator.of(context).pop('paid');
      }
    } on QuotationsUnavailable catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendPrompt() async {
    if (_plan == 'free') {
      Navigator.of(context).pop('free');
      return;
    }
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) {
      setState(() => _error = 'Enter your M-Pesa phone number (e.g. 0712345678).');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _message = null;
    });
    try {
      final res = await ref
          .read(quotationRepositoryProvider)
          .payWatermarkUnlock(
            widget.quotationId,
            phone: phone,
            plan: _plan,
          );
      if (!mounted) return;
      if (res.unlocked) {
        Navigator.of(context).pop('paid');
        return;
      }
      final amount = _plan == 'pack_2'
          ? widget.initialStatus.packPriceKes
          : widget.initialStatus.singlePriceKes;
      setState(() {
        _prompted = true;
        _message = res.promptMessage.isNotEmpty
            ? res.promptMessage
            : 'M-Pesa prompt sent for KSh $amount. Enter your PIN, then tap Refresh if needed.';
      });
      _startPolling();
    } on QuotationsUnavailable catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    var ticks = 0;
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (timer) async {
      ticks++;
      if (!mounted || ticks > 22) {
        timer.cancel();
        return;
      }
      await _checkStatus(silent: true);
    });
  }

  Future<void> _checkStatus({bool silent = false}) async {
    if (_checking) return;
    if (!silent) {
      setState(() {
        _checking = true;
        _error = null;
      });
    }
    try {
      final res = await ref
          .read(quotationRepositoryProvider)
          .getWatermarkUnlockStatus(widget.quotationId);
      if (!mounted) return;
      if (res.unlocked) {
        _pollTimer?.cancel();
        Navigator.of(context).pop('paid');
        return;
      }
      if (!silent) {
        setState(() {
          _message = res.status == 'failed'
              ? 'Payment was not completed. Send the M-Pesa prompt again.'
              : 'Payment is still pending. Confirm on your phone and tap Refresh again.';
        });
      }
    } on QuotationsUnavailable catch (error) {
      if (!silent && mounted) setState(() => _error = error.message);
    } finally {
      if (!silent && mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final credits = widget.initialStatus.creditsRemaining;
    final singlePrice = widget.initialStatus.singlePriceKes;
    final packPrice = widget.initialStatus.packPriceKes;
    final packCount = widget.initialStatus.packCredits;
    final selectedAmount = _plan == 'pack_2' ? packPrice : singlePrice;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.sm,
        AppSpacing.screen,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Select PDF download plan',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Choose Free (with watermark) or unlock No watermark via M-Pesa. Paid quotations can be re-downloaded anytime.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (credits > 0) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.monetization_on_outlined,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Q-Coins Balance: $credits',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _sending ? null : _useCredit,
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('Use 1'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: Text(
                'or select a plan below',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<String>(
            segments: [
              const ButtonSegment<String>(
                value: 'free',
                label: Text('Free'),
              ),
              ButtonSegment<String>(
                value: 'single',
                label: Text('KSh $singlePrice · 1 PDF'),
              ),
              ButtonSegment<String>(
                value: 'pack_2',
                label: Text('KSh $packPrice · $packCount PDFs'),
              ),
            ],
            selected: {_plan},
            onSelectionChanged: (values) {
              if (values.isNotEmpty) setState(() => _plan = values.first);
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _plan == 'free'
                ? 'Free plan: downloads immediately with the ISPilo watermark.'
                : _plan == 'pack_2'
                    ? 'No watermark: unlock $packCount different quotations for any clients.'
                    : 'No watermark: unlock this quotation permanently.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (_plan != 'free') ...[
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'M-Pesa phone number to prompt',
                hintText: '0712345678 or 254712345678',
                prefixIcon: Icon(Icons.phone_android_rounded),
                border: OutlineInputBorder(),
              ),
            ),
          ],
          if (_message != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _message!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _sending ? null : _sendPrompt,
                  icon: _sending
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          _plan == 'free'
                              ? Icons.download_rounded
                              : Icons.send_to_mobile_rounded,
                          size: 18,
                        ),
                  label: Text(
                    _plan == 'free'
                        ? 'Download Free PDF'
                        : _prompted
                            ? 'Resend Prompt'
                            : 'Pay KSh $selectedAmount',
                  ),
                ),
              ),
              if (_plan != 'free') ...[
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: _checking ? null : () => _checkStatus(),
                  icon: _checking
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
