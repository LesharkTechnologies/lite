import 'file_download_stub.dart'
    if (dart.library.io) 'file_download_io.dart'
    if (dart.library.html) 'file_download_web.dart';

Future<String?> saveQuotationFile({
  required String fileName,
  required List<int> bytes,
}) => saveDocumentFile(fileName, bytes);
