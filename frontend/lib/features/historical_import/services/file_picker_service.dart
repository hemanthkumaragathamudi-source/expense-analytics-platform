import 'dart:convert';
import 'package:file_picker/file_picker.dart';

class PickedFileData {
  final String name;
  final int size;
  final String content;

  const PickedFileData({
    required this.name,
    required this.size,
    required this.content,
  });
}

abstract class FilePickerService {
  Future<PickedFileData?> pickJsonFile();
}

class PlatformFilePickerService implements FilePickerService {
  @override
  Future<PickedFileData?> pickJsonFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );

    if (files.isEmpty) {
      return null;
    }

    final file = files.first;
    final bytes = await file.readAsBytes();
    final content = utf8.decode(bytes);
    final size = file.lengthSync() ?? bytes.length;

    return PickedFileData(
      name: file.name,
      size: size,
      content: content,
    );
  }
}
