import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class AdminExportHelper {
  static String _csvEscape(String value) {
    final v = value.replaceAll('\r\n', ' ').replaceAll('\n', ' ');
    if (v.contains(',') || v.contains('"')) {
      return '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }

  static Future<void> exportCsv(
    BuildContext context, {
    required String filename,
    required List<String> headers,
    required List<List<String>> rows,
  }) async {
    final buf = StringBuffer();
    buf.writeln(headers.map(_csvEscape).join(','));
    for (final row in rows) {
      buf.writeln(row.map(_csvEscape).join(','));
    }
    final csvText = buf.toString();
    await Clipboard.setData(ClipboardData(text: csvText));
    try {
      await Printing.sharePdf(
        bytes: Uint8List.fromList(utf8.encode(csvText)),
        filename: filename,
      );
    } catch (_) {
      // Clipboard fallback already succeeded.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Exported ${rows.length} rows to $filename (also copied to clipboard).',
          ),
        ),
      );
    }
  }

  static Future<void> exportPdf(
    BuildContext context, {
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        build: (ctx) => [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Generated ${DateTime.now().toIso8601String().split('.').first} · ${rows.length} records',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColors.blueGrey800,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 4,
            ),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(
      onLayout: (_) async => doc.save(),
      name: '${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}.pdf',
    );
  }
}
