import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class PickedLogoFile {
  const PickedLogoFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

abstract interface class LogoPicker {
  Future<PickedLogoFile?> pickLogo();
}

class FilePickerLogoPicker implements LogoPicker {
  @override
  Future<PickedLogoFile?> pickLogo() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (file == null) return null;
    return PickedLogoFile(
      name: file.name,
      bytes: await file.readAsBytes(),
    );
  }
}
