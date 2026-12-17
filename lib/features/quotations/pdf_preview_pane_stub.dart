import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import 'data/quotation_repository.dart';

/// Renders the actual branded quotation PDF natively inside Android/iOS APKs
/// using Android PdfRenderer / iOS PDFKit via `printing`'s `PdfPreview`,
/// with pinch-to-zoom, page scrolling, Print, and Share built in.
Widget buildEmbeddedPdfPane({
  required QuotationSummary quotation,
  required Uint8List pdfBytes,
}) {
  final fileName =
      'quotation-${quotation.number.isNotEmpty ? quotation.number : (quotation.publicCode.isNotEmpty ? quotation.publicCode : quotation.id)}.pdf';
  return PdfPreview(
    build: (_) async => pdfBytes,
    pdfFileName: fileName,
    allowPrinting: true,
    allowSharing: true,
    canChangeOrientation: false,
    canChangePageFormat: false,
    canDebug: false,
    loadingWidget: const Center(child: CircularProgressIndicator()),
  );
}
