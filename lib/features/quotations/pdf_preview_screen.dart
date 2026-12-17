import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/utils/file_download_helper.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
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
                      onPressed: () => _sharePdf(bytes),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('Share PDF'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _downloading ? null : () => _savePdf(bytes),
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
