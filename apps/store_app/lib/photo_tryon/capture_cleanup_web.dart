import 'package:web/web.dart' as web;

Future<void> releaseCapture(String path) async {
  if (path.startsWith('blob:')) web.URL.revokeObjectURL(path);
}

Future<void> releasePickerPhoto(String path) => releaseCapture(path);
