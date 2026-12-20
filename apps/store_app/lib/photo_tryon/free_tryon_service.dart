import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class TryonFailure implements Exception {
  const TryonFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Public ZeroGPU demo, not the paid FASHN API. No automatic paid fallback.
class FreeTryonService {
  FreeTryonService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static final _base = Uri.parse('https://fashn-ai-fashn-vton-1-5.hf.space');
  static const _limit = Duration(minutes: 4);
  final _abort = Completer<void>();
  void close() {
    if (_abort.isCompleted) return;
    _abort.complete();
    _client.close();
  }

  Future<Map<String, Object>> _upload(Uint8List bytes, String name) async {
    final request = http.MultipartRequest(
      'POST',
      _base.resolve('/gradio_api/upload'),
    )..files.add(http.MultipartFile.fromBytes('files', bytes, filename: name));
    final streamed = await _client.send(request).timeout(_limit);
    final response = await http.Response.fromStream(streamed).timeout(_limit);
    _check(response.statusCode);
    final paths = jsonDecode(response.body) as List;
    if (paths.isEmpty || paths.first is! String) {
      throw const TryonFailure('پاسخ بارگذاری معتبر نیست. دوباره تلاش کنید.');
    }
    return {
      'path': paths.first as String,
      'meta': {'_type': 'gradio.FileData'},
    };
  }

  Future<Uint8List> generate({
    required Uint8List person,
    required Uint8List garment,
    required String photoType,
    required String category,
    required void Function(String) onProgress,
  }) =>
      _generate(
        person: person,
        garment: garment,
        photoType: photoType,
        category: category,
        onProgress: onProgress,
      ).timeout(
        _limit,
        onTimeout: () {
          close();
          throw const TryonFailure(
            'زمان انتظار تمام شد. صف رایگان شلوغ است؛ بعداً دوباره امتحان کنید.',
          );
        },
      );

  Future<Uint8List> _generate({
    required Uint8List person,
    required Uint8List garment,
    required String photoType,
    required String category,
    required void Function(String) onProgress,
  }) async {
    try {
      onProgress('در حال ارسال دو عکس…');
      final p = await _upload(person, 'person.png');
      final g = await _upload(garment, 'garment.png');
      final response = await _client
          .post(
            _base.resolve('/gradio_api/call/try_on'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'data': [p, g, category, photoType, 30, 1.5, 42, true],
            }),
          )
          .timeout(_limit);
      _check(response.statusCode);
      final id = (jsonDecode(response.body) as Map)['event_id'] as String;
      onProgress('در صف رایگان؛ ساخت عکس ممکن است چند دقیقه طول بکشد…');
      final events = await _client
          .send(
            http.AbortableRequest(
              'GET',
              _base.resolve('/gradio_api/call/try_on/$id'),
              abortTrigger: _abort.future,
            ),
          )
          .timeout(_limit);
      _check(events.statusCode);
      String event = '';
      // Gradio sends a single JSON data line per event, separated by blank lines.
      final lines = events.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines.timeout(_limit)) {
        if (line.startsWith('event:')) event = line.substring(6).trim();
        if (!line.startsWith('data:')) continue;
        if (event == 'error') {
          throw const TryonFailure(
            'سرویس رایگان فعلاً در دسترس نیست یا سهمیهٔ GPU تمام شده. بعداً دوباره امتحان کنید.',
          );
        }
        if (event != 'complete') continue;
        final outputs = jsonDecode(line.substring(5).trim()) as List;
        final file = outputs.first as Map;
        final url = file['url'] as String?;
        final path = file['path'] as String?;
        final uri = url == null
            ? _base.resolve('/gradio_api/file=${Uri.encodeComponent(path!)}')
            : _base.resolve(url);
        if (uri.scheme != 'https' || uri.host != _base.host) {
          throw const TryonFailure('آدرس خروجی سرویس معتبر نیست.');
        }
        onProgress('در حال دریافت نتیجه…');
        final result = await _client.get(uri).timeout(_limit);
        _check(result.statusCode);
        if (result.bodyBytes.isEmpty ||
            !(result.headers['content-type'] ?? '').startsWith('image/')) {
          throw const TryonFailure(
            'سرویس تصویری برنگرداند. دوباره امتحان کنید.',
          );
        }
        return result.bodyBytes;
      }
      throw const TryonFailure(
        'صف سرویس بدون نتیجه بسته شد. دوباره امتحان کنید.',
      );
    } on TryonFailure {
      rethrow;
    } on TimeoutException {
      throw const TryonFailure(
        'زمان انتظار تمام شد. صف رایگان شلوغ است؛ بعداً دوباره امتحان کنید.',
      );
    } catch (_) {
      throw const TryonFailure(
        'ارتباط با سرویس رایگان برقرار نشد. اینترنت را بررسی کنید.',
      );
    }
  }

  void _check(int status) {
    if (status >= 200 && status < 300) return;
    throw TryonFailure(
      status == 429 || status == 401 || status == 403
          ? 'سهمیهٔ رایگان یا دسترسی عمومی سرویس محدود شده است. بعداً امتحان کنید.'
          : 'سرویس رایگان پاسخ نداد (کد $status). بعداً امتحان کنید.',
    );
  }
}
