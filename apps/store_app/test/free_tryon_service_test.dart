import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:store_app/photo_tryon/free_tryon_service.dart';

void main() {
  test('closing a queued request terminates the open event stream', () async {
    final client = WaitingClient();
    final service = FreeTryonService(client: client);
    final done = expectLater(
      service.generate(
        person: Uint8List(1),
        garment: Uint8List(1),
        photoType: 'model',
        category: 'tops',
        onProgress: (_) {},
      ),
      throwsA(isA<TryonFailure>()),
    );
    await client.queued.future;
    service.close();
    await client.cancelled.future.timeout(const Duration(seconds: 1));
    await done;
  });

  test(
    'uploads two inputs, follows queue and returns only result image bytes',
    () async {
      var uploads = 0;
      final stages = <String>[];
      final service = FreeTryonService(
        client: MockClient((r) async {
          if (r.url.path.endsWith('/upload')) {
            uploads++;
            return http.Response('["/tmp/$uploads.png"]', 200);
          }
          if (r.method == 'POST') {
            final data = (jsonDecode(r.body) as Map)['data'] as List;
            expect((data[0] as Map)['path'], '/tmp/1.png');
            expect((data[1] as Map)['path'], '/tmp/2.png');
            expect(data.sublist(2), ['tops', 'flat-lay', 30, 1.5, 42, true]);
            return http.Response('{"event_id":"abc"}', 200);
          }
          if (r.url.path.contains('/call/')) {
            return http.Response(
              'event: heartbeat\ndata: null\n\nevent: complete\ndata: [{"url":"https://fashn-ai-fashn-vton-1-5.hf.space/gradio_api/file=result.png"}]\n\n',
              200,
            );
          }
          return http.Response.bytes(
            [1, 2, 3],
            200,
            headers: {'content-type': 'image/png'},
          );
        }),
      );
      final result = await service.generate(
        person: Uint8List.fromList([9]),
        garment: Uint8List.fromList([8]),
        category: 'tops',
        photoType: 'flat-lay',
        onProgress: stages.add,
      );
      expect(result, [1, 2, 3]);
      expect(uploads, 2);
      expect(stages, hasLength(3));
      service.close();
    },
  );

  test(
    'quota failure is visible, without paid fallback or automatic retries',
    () async {
      var calls = 0;
      final service = FreeTryonService(
        client: MockClient((r) async {
          calls++;
          return http.Response('quota', 429);
        }),
      );
      await expectLater(
        service.generate(
          person: Uint8List(1),
          garment: Uint8List(1),
          category: 'tops',
          photoType: 'model',
          onProgress: (_) {},
        ),
        throwsA(isA<TryonFailure>()),
      );
      expect(calls, 1);
      service.close();
    },
  );

  test('ZeroGPU error event does not become a generated result', () async {
    final service = FreeTryonService(
      client: MockClient((r) async {
        if (r.url.path.endsWith('/upload')) {
          return http.Response('["/tmp/image.png"]', 200);
        }
        if (r.method == 'POST') return http.Response('{"event_id":"abc"}', 200);
        return http.Response(
          'event: error\ndata: "GPU quota exceeded"\n\n',
          200,
        );
      }),
    );
    await expectLater(
      service.generate(
        person: Uint8List(1),
        garment: Uint8List(1),
        category: 'tops',
        photoType: 'model',
        onProgress: (_) {},
      ),
      throwsA(isA<TryonFailure>()),
    );
    service.close();
  });
}

class WaitingClient extends http.BaseClient {
  final queued = Completer<void>();
  final cancelled = Completer<void>();
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'POST') {
      final body = request.url.path.endsWith('/upload')
          ? '["/tmp/input"]'
          : '{"event_id":"42"}';
      return http.StreamedResponse(Stream.value(utf8.encode(body)), 200);
    }
    final stream = StreamController<List<int>>(
      onListen: () => queued.complete(),
      onCancel: () => cancelled.complete(),
    );
    if (request is http.AbortableRequest) {
      request.abortTrigger?.then((_) => stream.close());
    }
    return http.StreamedResponse(stream.stream, 200);
  }
}
