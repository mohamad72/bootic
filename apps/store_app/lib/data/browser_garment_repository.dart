import 'dart:convert';
import 'package:web/web.dart' as web;
import '../domain/garment.dart';
import '../domain/garment_repository.dart';
import '../domain/field_definition.dart';
import '../domain/persian.dart';

/// Browser persistence adapter; native builds retain the existing SQLite DB.
class BrowserGarmentRepository implements GarmentRepository {
  static const _key = 'bootic.catalog.v1';
  Map<String, dynamic> _read() =>
      jsonDecode(
            web.window.localStorage.getItem(_key) ??
                '{"garments":{},"settings":{},"fields":{}}',
          )
          as Map<String, dynamic>;
  void _write(Map<String, dynamic> state) {
    try {
      web.window.localStorage.setItem(_key, jsonEncode(state));
    } catch (_) {
      throw ArgumentError('ذخیره اطلاعات ممکن نشد؛ فضای مرورگر را بررسی کنید');
    }
  }

  @override
  Future<List<Garment>> list({
    String query = '',
    String? category,
    bool includeArchived = false,
  }) async {
    final all = (_read()['garments'] as Map).values.map(
      (v) => Garment.fromJson(Map<String, dynamic>.from(v as Map)),
    );
    return all
        .where(
          (g) =>
              (includeArchived || !g.archived) &&
              (category == null || g.category == category) &&
              searchKey(
                '${g.name} ${g.sku} ${g.barcode} ${g.collection}',
              ).contains(searchKey(query)),
        )
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  @override
  Future<Garment?> get(String id) async {
    final value = (_read()['garments'] as Map)[id];
    return value == null
        ? null
        : Garment.fromJson(Map<String, dynamic>.from(value as Map));
  }

  @override
  Future<Garment> save(Garment g, int expectedRevision) async {
    final errors = g.validate();
    if (errors.isNotEmpty) throw ArgumentError(errors.join('\n'));
    final state = _read();
    final garments = state['garments'] as Map;
    final old = garments[g.id] as Map?;
    if ((old?['localRevision'] ?? 0) != expectedRevision) {
      throw RevisionConflict();
    }
    final saved = g.copyWith(
      localRevision: expectedRevision + 1,
      updatedAt: DateTime.now().toUtc(),
    );
    garments[g.id] = saved.toJson();
    _write(state);
    return saved;
  }

  @override
  Future<void> archive(String id, int revision) async {
    final g = await get(id);
    if (g == null) throw RevisionConflict();
    await save(g.copyWith(archived: true, isActive: false), revision);
  }

  @override
  Future<String?> readSetting(String key) async =>
      (_read()['settings'] as Map)[key] as String?;
  @override
  Future<void> saveSetting(String key, String value) async {
    final state = _read();
    (state['settings'] as Map)[key] = value;
    _write(state);
  }

  @override
  Future<List<FieldDefinition>> fields() async => (_read()['fields'] as Map)
      .values
      .map((v) => FieldDefinition.fromJson(Map<String, dynamic>.from(v as Map)))
      .toList();
  @override
  Future<void> saveField(FieldDefinition f) async {
    final state = _read();
    (state['fields'] as Map)[f.key] = f.toJson();
    _write(state);
  }
}
