import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/domain/garment.dart';
import 'package:store_app/photo_tryon/catalog_tryon_controller.dart';
import 'package:store_app/photo_tryon/free_tryon_service.dart';

void main() {
  final person = Uint8List.fromList([42]);
  List<Garment> catalog() => List.generate(
    5,
    (i) => Garment.create(id: '$i', name: 'لباس $i').copyWith(
      isDraft: false,
      price: (i + 1) * 100000,
      metadata: {'tryonMode': 'photo'},
      photos: {'front': '$i'},
    ),
  );

  test(
    'five sequential outputs keep garment prices and always use original person',
    () async {
      var active = 0, maxActive = 0;
      final inputs = <Uint8List>[];
      final controller = CatalogTryonController(
        readPhoto: (path) async => Uint8List.fromList([int.parse(path)]),
        generate:
            ({
              required person,
              required garment,
              required category,
              required photoType,
              required onProgress,
            }) async {
              active++;
              if (active > maxActive) maxActive = active;
              inputs.add(person);
              await Future<void>.delayed(Duration.zero);
              active--;
              return Uint8List.fromList([garment.first + 10]);
            },
      );
      await controller.start(person, catalog());
      expect(controller.completed, 5);
      expect(maxActive, 1);
      expect(inputs.every((p) => identical(p, person)), isTrue);
      expect(controller.items.map((r) => r.garment.effectivePrice), [
        100000,
        200000,
        300000,
        400000,
        500000,
      ]);
      expect(controller.items.map((r) => r.image!.first), [10, 11, 12, 13, 14]);
      controller.dispose();
    },
  );

  test('quota error pauses batch; resume skips completed outputs', () async {
    final seen = <int>[];
    var fail = true;
    final c = CatalogTryonController(
      readPhoto: (p) async => Uint8List.fromList([int.parse(p)]),
      generate:
          ({
            required person,
            required garment,
            required category,
            required photoType,
            required onProgress,
          }) async {
            seen.add(garment.first);
            if (garment.first == 1 && fail) throw const TryonFailure('quota');
            return garment;
          },
    );
    await c.start(person, catalog());
    expect(seen, [0, 1]);
    expect(c.completed, 1);
    expect(c.items[1].error, 'quota');
    fail = false;
    await c.resume();
    expect(seen, [0, 1, 1, 2, 3, 4]);
    expect(c.completed, 5);
    c.dispose();
  });

  test('cancel ignores late output and stops subsequent calls', () async {
    final pending = Completer<Uint8List>();
    var calls = 0;
    final c = CatalogTryonController(
      readPhoto: (p) async => Uint8List(1),
      generate:
          ({
            required person,
            required garment,
            required category,
            required photoType,
            required onProgress,
          }) {
            calls++;
            return pending.future;
          },
    );
    final run = c.start(person, catalog());
    await Future<void>.delayed(Duration.zero);
    c.cancel();
    pending.complete(Uint8List(1));
    await run;
    expect(calls, 1);
    expect(c.completed, 0);
    expect(c.busy, isFalse);
    c.dispose();
  });
}
