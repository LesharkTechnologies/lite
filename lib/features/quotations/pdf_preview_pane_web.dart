// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';

import 'data/quotation_repository.dart';

Widget buildEmbeddedPdfPane({
  required QuotationSummary quotation,
  required Uint8List pdfBytes,
}) {
  return _WebPdfIframePane(pdfBytes: pdfBytes);
}

class _WebPdfIframePane extends StatefulWidget {
  const _WebPdfIframePane({required this.pdfBytes});

  final Uint8List pdfBytes;

  @override
  State<_WebPdfIframePane> createState() => _WebPdfIframePaneState();
}

class _WebPdfIframePaneState extends State<_WebPdfIframePane> {
  static int _viewCounter = 0;
  late final String _viewType;
  late final String _objectUrl;

  @override
  void initState() {
    super.initState();
    _viewCounter += 1;
    _viewType = 'quotation-pdf-preview-$_viewCounter';
    final blob = html.Blob([widget.pdfBytes], 'application/pdf');
    _objectUrl = html.Url.createObjectUrlFromBlob(blob);
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      return html.IFrameElement()
        ..src = _objectUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%';
    });
  }

  @override
  void dispose() {
    html.Url.revokeObjectUrl(_objectUrl);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
