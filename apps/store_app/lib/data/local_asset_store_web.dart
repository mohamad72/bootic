import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:web/web.dart' as web;
import 'photo_bytes.dart';

class LocalAssetStore {
  LocalAssetStore([Object? unused]);
  factory LocalAssetStore.forBrowser() => LocalAssetStore();
  Future<web.IDBDatabase>? _opening;
  Future<web.IDBDatabase> _open() => _opening ??= () {
    final done = Completer<web.IDBDatabase>();
    final request = web.window.indexedDB.open('bootic.photos', 1);
    request.onupgradeneeded = ((web.Event e) {
      final db = request.result as web.IDBDatabase;
      db.createObjectStore('photos');
    }).toJS;
    request.onsuccess = ((web.Event e) {
      if (!done.isCompleted) done.complete(request.result as web.IDBDatabase);
    }).toJS;
    request.onerror = ((web.Event e) {
      if (!done.isCompleted) {
        done.completeError(
          ArgumentError('فضای ذخیره‌سازی مرورگر در دسترس نیست'),
        );
      }
    }).toJS;
    request.onblocked = ((web.Event e) {
      if (!done.isCompleted) {
        done.completeError(
          ArgumentError('برگه‌های قدیمی بوتیک را ببندید و دوباره باز کنید'),
        );
      }
    }).toJS;
    return done.future;
  }();

  Future<String> importBytes(Uint8List bytes) async {
    final clean = await compute(preparePhoto, bytes);
    final key = 'garments/${const Uuid().v4()}.png';
    final db = await _open();
    final done = Completer<void>();
    final tx = db.transaction('photos'.toJS, 'readwrite');
    tx.objectStore('photos').put(base64Encode(clean).toJS, key.toJS);
    tx.oncomplete = ((web.Event e) => done.complete()).toJS;
    tx.onabort = ((web.Event e) => done.completeError(
      ArgumentError('ذخیره عکس ممکن نشد؛ فضای مرورگر را بررسی کنید'),
    )).toJS;
    await done.future;
    return key;
  }

  Future<Uint8List> readPhoto(String key) async {
    if (!key.startsWith('garments/') || key.contains('..')) {
      throw ArgumentError('مسیر تصویر نامعتبر است');
    }
    final db = await _open();
    final done = Completer<Uint8List>();
    final request = db
        .transaction('photos'.toJS)
        .objectStore('photos')
        .get(key.toJS);
    request.onsuccess = ((web.Event e) {
      final value = request.result;
      if (value == null || value.isUndefinedOrNull) {
        done.completeError(ArgumentError('فایل عکس در دسترس نیست'));
      } else {
        done.complete(base64Decode((value as JSString).toDart));
      }
    }).toJS;
    request.onerror = ((web.Event e) => done.completeError(
      ArgumentError('خواندن عکس ممکن نشد'),
    )).toJS;
    return done.future;
  }

  // Legacy geometry screens are not routed in the browser application.
  dynamic get root =>
      throw UnsupportedError('Native files are unavailable on web');
  dynamic resolve(String key) => throw UnsupportedError('Use readPhoto on web');
  Future<String> importPhoto(String path) =>
      throw UnsupportedError('Use importBytes on web');
}
