import 'package:file_picker/file_picker.dart';

import '../../data/models/material_models.dart';

/// Сведения о выбранном на устройстве файле. Содержимое файла не читается и не хранится:
/// приложение запоминает только имя и размер.
class PickedFileInfo {
  const PickedFileInfo({required this.name, this.sizeBytes});
  final String name;
  final int? sizeBytes;
}

/// Выбор файла; подменяется в тестах. null — пользователь отменил.
typedef FilePickFn = Future<PickedFileInfo?> Function(MaterialFormat format);

List<String>? _extensions(MaterialFormat f) => switch (f) {
      MaterialFormat.pdf => ['pdf'],
      MaterialFormat.slides => ['ppt', 'pptx', 'odp', 'key'],
      MaterialFormat.audio => ['mp3', 'm4a', 'wav', 'ogg', 'aac'],
      _ => null,
    };

/// Системный выбор файла (web, Android, iOS). `withData: false`: байты в память не грузим.
Future<PickedFileInfo?> pickDeviceFile(MaterialFormat format) async {
  final ext = _extensions(format);
  final r = await FilePicker.pickFiles(
    type: ext == null ? FileType.any : FileType.custom,
    allowedExtensions: ext,
    withData: false,
  );
  if (r == null || r.files.isEmpty) return null;
  final f = r.files.first;
  return PickedFileInfo(name: f.name, sizeBytes: f.size > 0 ? f.size : null);
}
