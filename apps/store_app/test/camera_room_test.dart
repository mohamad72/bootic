import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:store_app/app/providers.dart';
import 'package:store_app/data/local_asset_store.dart';
import 'package:store_app/data/photo_bytes.dart';
import 'package:store_app/domain/garment.dart';
import 'package:store_app/photo_tryon/camera_screen.dart';
import 'package:store_app/photo_tryon/catalog_tryon_screen.dart';
import 'package:store_app/photo_tryon/free_tryon_service.dart';

final photo = img.encodePng(img.Image(width: 90, height: 128));

class Lens implements StillCamera {
  int shots = 0, closed = 0;
  bool denied = false;
  @override
  Future<void> open() async {
    if (denied) throw Exception();
  }

  @override
  Widget preview() => const Text('preview');
  @override
  Future<Uint8List> capture() async {
    shots++;
    return photo;
  }

  @override
  Future<void> close() async {
    closed++;
  }
}

class Photos extends LocalAssetStore {
  Photos() : super(Directory.systemTemp);
  @override
  Future<Uint8List> readPhoto(String relative) async => photo;
}

void main() {
  testWidgets(
    'camera waits for shutter, cancels countdown and releases on pause',
    (t) async {
      final lens = Lens();
      await t.pumpWidget(MaterialApp(home: CameraScreen(camera: lens)));
      await t.pumpAndSettle();
      expect(find.text('preview'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
      expect(lens.shots, 0);
      await t.tap(find.byKey(const Key('shutter')));
      await t.pump(const Duration(seconds: 2));
      await t.tap(find.byKey(const Key('cancel-countdown')));
      await t.pump(const Duration(seconds: 6));
      expect(lens.shots, 0);
      await t.tap(find.byKey(const Key('shutter')));
      await t.pump();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump(const Duration(seconds: 6));
      expect(lens.shots, 0);
      expect(lens.closed, 1);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
    },
  );

  testWidgets('denied camera access is recoverable without an upload', (
    t,
  ) async {
    final lens = Lens()..denied = true;
    await t.pumpWidget(MaterialApp(home: CameraScreen(camera: lens)));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('shutter')), findsNothing);
    expect(find.textContaining('دسترسی'), findsOneWidget);
    expect(lens.shots, 0);
  });

  for (final mode in ['success', 'cancel', 'retry', 'gallery']) {
    testWidgets('one selected garment, one photo and $mode', (t) async {
      t.view.physicalSize = const Size(360, 720);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final clothes = ['top', 'dress']
          .map(
            (id) => Garment.create(
              id: id,
              name: id,
            ).copyWith(isDraft: false, category: id, photos: {'front': id}),
          )
          .toList();
      final lens = Lens();
      final result = Completer<Uint8List>();
      final requests = <String>[];
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            catalogProvider.overrideWith((_) async => clothes),
            assetStoreProvider.overrideWithValue(Photos()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: CatalogTryonScreen(
                initialGarmentId: 'dress',
                cameraFactory: () => lens,
                pickPhoto: () async => photo,
                preparePerson: (bytes) async => prepareUploadPhoto(bytes),
                generate:
                    ({
                      required category,
                      required garment,
                      required person,
                      required photoType,
                      required onProgress,
                    }) async {
                      requests.add(category);
                      onProgress('queued');
                      if (mode == 'retry' && requests.length == 1) {
                        throw const TryonFailure('quota');
                      }
                      return result.future;
                    },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String key) async {
        final finder = find.byKey(Key(key));
        await t.ensureVisible(finder);
        await t.tap(finder);
        await t.pump();
      }

      if (mode == 'gallery') {
        await tap('pick-person-photo');
        await t.pumpAndSettle();
        expect(requests, isEmpty);
        await tap('send-photo');
      } else {
        await tap('open-camera');
        await t.pumpAndSettle();
        expect(requests, isEmpty);
        await tap('shutter');
        await t.pump(const Duration(seconds: 4));
        expect(lens.shots, 0);
        await t.pump(const Duration(seconds: 1));
        await t.pump(const Duration(milliseconds: 450));
        expect(lens.shots, 1);
        expect(lens.closed, 1);
      }
      await t.pump();
      expect(requests, ['one-pieces']);
      if (mode == 'retry') {
        expect(find.text('quota'), findsOneWidget);
        await tap('retry');
        expect(requests, ['one-pieces', 'one-pieces']);
        expect(lens.shots, 1);
      }
      expect(find.text('queued'), findsOneWidget);
      if (mode == 'cancel') await tap('cancel-generation');
      result.complete(photo);
      await t.pumpAndSettle();
      if (mode == 'cancel') {
        expect(find.byKey(const Key('result')), findsNothing);
        expect(find.byKey(const Key('open-camera')), findsOneWidget);
      } else {
        expect(find.byKey(const Key('result')), findsOneWidget);
        await tap('compare');
        expect(find.byKey(const Key('original')), findsOneWidget);
        await tap('retake');
        expect(find.byKey(const Key('open-camera')), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  }
}
