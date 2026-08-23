import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

class PickedTorrentFile {
  final String fileName;
  final Uint8List bytes;

  const PickedTorrentFile({required this.fileName, required this.bytes});
}

class TorrentFilePicker {
  const TorrentFilePicker();

  Future<PickedTorrentFile?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['torrent'],
    );

    if (file == null) {
      return null;
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return null;
    }

    return PickedTorrentFile(fileName: file.name, bytes: bytes);
  }
}
