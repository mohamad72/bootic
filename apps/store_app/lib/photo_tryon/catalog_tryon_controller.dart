import 'package:flutter/foundation.dart';
import '../domain/garment.dart';

typedef TryonImageGenerator =
    Future<Uint8List> Function({
      required Uint8List person,
      required Uint8List garment,
      required String category,
      required String photoType,
      required void Function(String) onProgress,
    });

class CatalogTryonItem {
  CatalogTryonItem(this.garment);
  final Garment garment;
  Uint8List? image;
  String? error;
  bool working = false;
}

/// One customer session. Prices and garments are frozen at start; a failed call
/// pauses the queue rather than burning the remaining anonymous quota.
class CatalogTryonController extends ChangeNotifier {
  CatalogTryonController({
    required this.readPhoto,
    required this.generate,
    this.abort,
  });
  final Future<Uint8List> Function(String path) readPhoto;
  final TryonImageGenerator generate;
  final VoidCallback? abort;
  List<CatalogTryonItem> _items = [];
  List<CatalogTryonItem> get items => List.unmodifiable(_items);
  Uint8List? _person;
  bool busy = false;
  String progress = '';
  int _run = 0;
  int get completed => _items.where((r) => r.image != null).length;

  Future<void> start(Uint8List person, List<Garment> garments) async {
    cancel();
    _person = person;
    _items = garments
        .where((g) => g.photoTryonEligible)
        .map(CatalogTryonItem.new)
        .toList();
    await resume();
  }

  Future<void> resume() async {
    if (busy || _person == null || completed == _items.length) return;
    final run = ++_run;
    busy = true;
    notifyListeners();
    for (final item in _items) {
      if (run != _run) return;
      if (item.image != null) continue;
      item.working = true;
      item.error = null;
      progress = 'در حال آماده‌سازی عکس لباس…';
      notifyListeners();
      try {
        final bytes = await readPhoto(item.garment.photos['front']!);
        if (run != _run) return;
        final result = await generate(
          person: _person!,
          garment: bytes,
          category: item.garment.photoTryonCategory,
          photoType: item.garment.metadata['photoType'] == 'model'
              ? 'model'
              : 'flat-lay',
          onProgress: (message) {
            if (run != _run) return;
            progress = message;
            notifyListeners();
          },
        );
        if (run != _run) return;
        item.image = result;
      } catch (e) {
        if (run != _run) return;
        item.error = e.toString();
        item.working = false;
        busy = false;
        progress = 'ساخت عکس‌ها متوقف شد؛ نتیجه‌های آماده محفوظ‌اند.';
        notifyListeners();
        return;
      }
      item.working = false;
      notifyListeners();
    }
    if (run == _run) {
      busy = false;
      progress = 'همهٔ عکس‌ها آماده‌اند.';
      notifyListeners();
    }
  }

  void cancel() {
    _run++;
    abort?.call();
    busy = false;
    for (final item in _items) {
      item.working = false;
    }
    progress = 'متوقف شد؛ می‌توانید ادامه دهید.';
    notifyListeners();
  }

  void clear() {
    cancel();
    _items = [];
    _person = null;
    progress = '';
    notifyListeners();
  }

  @override
  void dispose() {
    _run++;
    abort?.call();
    super.dispose();
  }
}
