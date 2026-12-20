import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

// Only for files returned by CameraController.takePicture, never gallery files.
Future<void> releaseCapture(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // The camera plugin may already have removed the temporary file.
  }
}

Future<void> releasePickerPhoto(String path) async {
  if (!Platform.isAndroid) return;
  try {
    await removePickerCopy(path, await getTemporaryDirectory());
  } on Exception {
    // Cleanup is best effort if the OS has already purged its cache.
  }
}

// image_picker_android copies a gallery URI to cache/<uuid>/<filename>.
// Never delete an original selected by a platform that returns a direct path.
Future<void> removePickerCopy(String path, Directory cache) async {
  final file = File(path);
  final parent = file.parent;
  if (parent.parent.path != cache.path ||
      !RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(p.basename(parent.path)) ||
      await FileSystemEntity.isLink(parent.path)) {
    return;
  }
  await file.delete();
  if (await parent.list().isEmpty) await parent.delete();
}
