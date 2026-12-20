import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/photo_tryon/camera_screen.dart';
import 'package:store_app/photo_tryon/capture_cleanup_io.dart';

void main() {
  testWidgets('a portrait web video track keeps the captured aspect ratio', (
    t,
  ) async {
    await t.pumpWidget(
      Center(
        child: webCameraPreview(const Size(720, 1280), const SizedBox.expand()),
      ),
    );
    expect(t.getSize(find.byType(AspectRatio)), const Size(337.5, 600));
  });

  test('only app-owned picker cache copies are removed', () async {
    final root = await Directory.systemTemp.createTemp('camera-cleanup-');
    addTearDown(() => root.delete(recursive: true));
    const uuid = '11111111-2222-4333-8444-555555555555';
    final cache = await Directory('${root.path}/cache').create();
    final original = await File(
      '${root.path}/gallery/$uuid/image.jpg',
    ).create(recursive: true);
    final copy = await File(
      '${cache.path}/$uuid/image.jpg',
    ).create(recursive: true);
    final other = await File(
      '${cache.path}/unrelated/image.jpg',
    ).create(recursive: true);
    for (final file in [original, copy, other]) {
      await removePickerCopy(file.path, cache);
    }
    expect(await original.exists(), isTrue);
    expect(await other.exists(), isTrue);
    expect(await copy.exists(), isFalse);
  });
}
