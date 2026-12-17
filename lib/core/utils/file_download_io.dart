import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Saves a quotation PDF to the device's Downloads folder on Android (when
/// writable) or the app's Documents directory so the user can find and open it.
Future<String?> saveDocumentFile(String fileName, List<int> bytes) async {
  final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  if (Platform.isAndroid) {
    final downloadsDir = Directory('/storage/emulated/0/Download');
    try {
      if (await downloadsDir.exists()) {
        final target = File('${downloadsDir.path}/$safeName');
        await target.writeAsBytes(bytes, flush: true);
        return 'Saved to Downloads/$safeName';
      }
    } catch (_) {
      // Fall back to app-specific external/documents directory on scoped storage.
    }
    try {
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final target = File('${extDir.path}/$safeName');
        await target.writeAsBytes(bytes, flush: true);
        return 'Saved to ${target.path}';
      }
    } catch (_) {}
  }

  final docsDir = await getApplicationDocumentsDirectory();
  final file = File('${docsDir.path}/$safeName');
  await file.writeAsBytes(bytes, flush: true);
  return 'Saved to Documents/$safeName';
}
