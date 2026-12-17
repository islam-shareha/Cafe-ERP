import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

Future<String?> saveDownloadedBytes(
  Uint8List bytes, {
  required String filename,
  String mimeType = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
}) async {
  final ext = filename.contains('.') ? filename.split('.').last : 'xlsx';
  final path = await FilePicker.platform.saveFile(
    dialogTitle: 'حفظ الملف',
    fileName: filename,
    type: FileType.custom,
    allowedExtensions: [ext],
  );
  if (path == null || path.trim().isEmpty) return null;
  await File(path).writeAsBytes(bytes, flush: true);
  return path;
}
