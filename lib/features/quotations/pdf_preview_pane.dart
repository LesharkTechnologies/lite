import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'data/quotation_repository.dart';
import 'pdf_preview_pane_stub.dart'
    if (dart.library.html) 'pdf_preview_pane_web.dart'
    as impl;

Widget buildEmbeddedPdfPane({
  required QuotationSummary quotation,
  required Uint8List pdfBytes,
}) => impl.buildEmbeddedPdfPane(quotation: quotation, pdfBytes: pdfBytes);
