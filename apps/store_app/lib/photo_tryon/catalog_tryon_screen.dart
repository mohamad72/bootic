import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../app/providers.dart';
import '../data/photo_bytes.dart';
import '../domain/garment.dart';
import '../domain/persian.dart';
import '../presentation/common.dart';
import 'camera_screen.dart';
import 'capture_cleanup_io.dart'
    if (dart.library.js_interop) 'capture_cleanup_web.dart';
import 'catalog_tryon_controller.dart';
import 'free_tryon_service.dart';

class CatalogTryonScreen extends ConsumerStatefulWidget {
  const CatalogTryonScreen({
    this.initialGarmentId,
    this.generate,
    this.cameraFactory,
    this.pickPhoto,
    this.preparePerson,
    this.onAdd,
    super.key,
  });
  final String? initialGarmentId;
  final TryonImageGenerator? generate;
  final StillCamera Function()? cameraFactory;
  final Future<Uint8List?> Function()? pickPhoto;
  final Future<Uint8List> Function(Uint8List)? preparePerson;
  final VoidCallback? onAdd;
  @override
  ConsumerState<CatalogTryonScreen> createState() => _CatalogTryonScreenState();
}

class _CatalogTryonScreenState extends ConsumerState<CatalogTryonScreen> {
  late final CatalogTryonController _session;
  FreeTryonService? _service;
  late String? _selected = widget.initialGarmentId;
  Uint8List? _person;
  bool _before = false, _picking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _session = CatalogTryonController(
      readPhoto: (path) => ref.read(assetStoreProvider).readPhoto(path),
      generate: widget.generate ?? _generate,
      abort: () {
        _service?.close();
        _service = null;
      },
    )..addListener(_refresh);
  }

  Future<Uint8List> _generate({
    required Uint8List person,
    required Uint8List garment,
    required String category,
    required String photoType,
    required void Function(String) onProgress,
  }) async {
    final service = FreeTryonService();
    _service = service;
    try {
      final ready = await compute(prepareUploadPhoto, garment);
      if (!identical(service, _service)) throw const TryonFailure('لغو شد');
      return await service.generate(
        person: person,
        garment: ready,
        category: category,
        photoType: photoType,
        onProgress: onProgress,
      );
    } finally {
      service.close();
      if (identical(service, _service)) _service = null;
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _evictPhotos();
    _session.removeListener(_refresh);
    _session.dispose();
    super.dispose();
  }

  Future<Uint8List?> _gallery() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return null;
    try {
      if (await file.length() > 15 * 1024 * 1024) {
        throw ArgumentError('حجم عکس باید کمتر از ۱۵ مگابایت باشد');
      }
      return await file.readAsBytes();
    } finally {
      await releasePickerPhoto(file.path);
    }
  }

  Future<void> _pick(Garment garment, {required bool camera}) async {
    if (_picking || _session.busy) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final lens = camera
          ? (widget.cameraFactory?.call() ?? DeviceCamera())
          : null;
      final bytes = camera
          ? await Navigator.of(context).push<Uint8List>(
              MaterialPageRoute(
                fullscreenDialog: true,
                builder: (_) => CameraScreen(camera: lens!),
              ),
            )
          : await (widget.pickPhoto ?? _gallery)();
      if (!mounted || bytes == null) return;
      final photo =
          await (widget.preparePerson?.call(bytes) ??
              compute(prepareUploadPhoto, bytes));
      if (!mounted) return;
      setState(() => _person = photo);
      // The timed shutter includes consent. A gallery pick is preview-only.
      if (camera) _start(garment);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _start(Garment garment) {
    if (_session.busy || _person == null) return;
    _selected = garment.id;
    _session.start(_person!, [garment]);
  }

  void _evictPhotos() {
    final result = _session.items.firstOrNull?.image;
    if (_person != null) MemoryImage(_person!).evict();
    if (result != null) MemoryImage(result).evict();
  }

  void _clear() {
    _evictPhotos();
    _person = null;
    _before = false;
    _error = null;
    _session.clear();
  }

  @override
  Widget build(BuildContext context) {
    final item = _session.items.firstOrNull;
    final catalog = ref.watch(catalogProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660),
        child: item != null
            ? _outcome(item)
            : catalog.when(
                loading: () => const CircularProgressIndicator(),
                error: (_, _) =>
                    ErrorRetry(onRetry: () => ref.invalidate(catalogProvider)),
                data: (items) {
                  final available = items
                      .where((g) => g.photoTryonEligible)
                      .toList();
                  if (available.isEmpty) return _empty();
                  final garment = available.firstWhere(
                    (g) => g.id == _selected,
                    orElse: () => available.first,
                  );
                  return _choose(garment, available);
                },
              ),
      ),
    );
  }

  Widget _empty() => SingleChildScrollView(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.checkroom_rounded, size: 64),
        const SizedBox(height: 16),
        const Text(
          'برای پرو، اول یک لباس اضافه کن',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        const Text(
          'لباس باید عکس داشته باشد و موجود و فعال باشد.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        if (widget.onAdd != null)
          FilledButton.icon(
            onPressed: widget.onAdd,
            icon: const Icon(Icons.add),
            label: const Text('افزودن لباس'),
          ),
      ],
    ),
  );

  Widget _choose(Garment garment, List<Garment> available) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
    children: [
      const Text(
        'اتاق پرو',
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 6),
      const Text('لباس را انتخاب کن و یک عکس روبه‌رو بگیر.'),
      const SizedBox(height: 20),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (_person == null)
              GarmentPhoto(
                key: ValueKey(garment.photos['front']),
                path: garment.photos['front'],
                height: (MediaQuery.sizeOf(context).height * .34).clamp(
                  150,
                  320,
                ),
                fit: BoxFit.contain,
              )
            else
              Image.memory(_person!, height: 240, fit: BoxFit.contain),
            ListTile(
              leading: _person == null
                  ? null
                  : SizedBox(
                      width: 46,
                      child: GarmentPhoto(
                        path: garment.photos['front'],
                        height: 56,
                      ),
                    ),
              title: Text(
                garment.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: garment.effectivePrice == null
                  ? null
                  : Text('${faNumber(garment.effectivePrice!)} تومان'),
              trailing: available.length < 2
                  ? null
                  : TextButton(
                      onPressed: _picking
                          ? null
                          : () => _select(available, garment),
                      child: const Text('تغییر لباس'),
                    ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (_picking) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 10),
        const Text('در حال آماده‌سازی عکس…', textAlign: TextAlign.center),
      ] else if (_person != null) ...[
        const Text(uploadNotice, style: TextStyle(fontSize: 12)),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('send-photo'),
          onPressed: () => _start(garment),
          icon: const Icon(Icons.auto_awesome_outlined),
          label: const Text('ارسال و ساخت عکس پرو'),
        ),
        TextButton(onPressed: _clear, child: const Text('انتخاب عکس دیگر')),
      ] else ...[
        FilledButton.icon(
          key: const Key('open-camera'),
          onPressed: () => _pick(garment, camera: true),
          icon: const Icon(Icons.camera_alt_outlined),
          label: const Text('باز کردن دوربین'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('pick-person-photo'),
          onPressed: () => _pick(garment, camera: false),
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('انتخاب عکس از گالری'),
        ),
        const SizedBox(height: 12),
        const Text(
          'بعد از زدن دکمهٔ ثبت، ۵ ثانیه فرصت داری تا در کادر قرار بگیری. پردازش عکس آنلاین است.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13),
        ),
      ],
    ],
  );

  Future<void> _select(List<Garment> items, Garment current) async {
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: items.length,
          itemBuilder: (_, i) {
            final g = items[i];
            return ListTile(
              selected: current.id == g.id,
              leading: SizedBox(
                width: 48,
                child: GarmentPhoto(path: g.photos['front'], height: 56),
              ),
              title: Text(g.name),
              trailing: current.id == g.id ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, g.id),
            );
          },
        ),
      ),
    );
    if (mounted && id != null) setState(() => _selected = id);
  }

  Widget _outcome(CatalogTryonItem item) {
    final garment = item.garment;
    if (item.image == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_session.busy)
              const CircularProgressIndicator()
            else
              const Icon(Icons.cloud_off_outlined, size: 52),
            const SizedBox(height: 24),
            Text(
              _session.busy ? 'در حال ساخت عکس پرو' : 'ساخت عکس انجام نشد',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(garment.name, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                item.error ?? _session.progress,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            if (!_session.busy)
              FilledButton(
                key: const Key('retry'),
                onPressed: _session.resume,
                child: const Text('تلاش دوباره با همین عکس'),
              ),
            TextButton(
              key: const Key('cancel-generation'),
              onPressed: _clear,
              child: Text(_session.busy ? 'لغو پرو' : 'بازگشت به اتاق پرو'),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _before ? 'عکس اصلی' : 'نتیجهٔ پرو',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: ColoredBox(
                color: Colors.white,
                child: InteractiveViewer(
                  maxScale: 4,
                  child: Image.memory(
                    _before ? _person! : item.image!,
                    key: Key(_before ? 'original' : 'result'),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Center(child: Text('نمایش عکس ممکن نشد.')),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            [
              garment.name,
              if (garment.effectivePrice != null)
                '${faNumber(garment.effectivePrice!)} تومان',
            ].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('compare'),
                  onPressed: () => setState(() => _before = !_before),
                  child: Text(_before ? 'دیدن نتیجه' : 'عکس اصلی'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const Key('retake'),
                  onPressed: _clear,
                  child: const Text('پرو دوباره'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
