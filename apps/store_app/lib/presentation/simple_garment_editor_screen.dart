import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../app/providers.dart';
import '../domain/garment.dart';
import '../domain/persian.dart';
import 'common.dart';

class SimpleGarmentEditorScreen extends ConsumerStatefulWidget {
  const SimpleGarmentEditorScreen({this.id, super.key});
  final String? id;
  @override
  ConsumerState<SimpleGarmentEditorScreen> createState() =>
      _SimpleGarmentEditorState();
}

class _SimpleGarmentEditorState
    extends ConsumerState<SimpleGarmentEditorScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _price = TextEditingController(),
      _stock = TextEditingController();
  Garment? _item;
  String? _photo, _error;
  String _category = 'top', _photoType = 'flat-lay';
  bool _active = true, _busy = false, _picking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final item = widget.id == null
          ? Garment.create(id: const Uuid().v4(), name: '')
          : await ref.read(repositoryProvider).get(widget.id!);
      if (item == null) throw ArgumentError('این لباس پیدا نشد');
      if (!mounted) return;
      _name.text = item.name;
      _price.text = item.effectivePrice == null
          ? ''
          : faDigits(item.effectivePrice!);
      _stock.text = item.stock == null ? '' : faDigits(item.stock!);
      setState(() {
        _item = item;
        _photo = item.photos['front'];
        _category = item.category;
        _active = item.isActive;
        _photoType = item.metadata['photoType'] == 'model'
            ? 'model'
            : 'flat-lay';
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _stock.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (file == null) return;
      if (await file.length() > 15 * 1024 * 1024) {
        throw ArgumentError('حجم عکس باید کمتر از ۱۵ مگابایت باشد');
      }
      final path = await ref
          .read(assetStoreProvider)
          .importBytes(await file.readAsBytes());
      if (mounted) setState(() => _photo = path);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save(bool draft) async {
    if (!_form.currentState!.validate()) return;
    if (!draft && _photo == null) {
      showNotice(context, 'عکس لباس را انتخاب کنید');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final displayedPrice = parseWhole(_price.text);
      final priceChanged = displayedPrice != _item!.effectivePrice;
      final saved = _item!.copyWith(
        name: _name.text.trim().isEmpty
            ? (draft ? 'پیش‌نویس لباس' : garmentCategories[_category]!)
            : _name.text.trim(),
        price: priceChanged ? displayedPrice : _item!.price,
        clearPrice: _price.text.trim().isEmpty,
        stock: parseWhole(_stock.text),
        clearStock: _stock.text.trim().isEmpty,
        clearDiscount: priceChanged,
        category: _category,
        isActive: _active,
        isDraft: draft,
        photos: {..._item!.photos, 'front': ?_photo},
        metadata: {
          ..._item!.metadata,
          'tryonMode': 'photo',
          'photoType': _photoType,
        },
      );
      await ref.read(repositoryProvider).save(saved, _item!.localRevision);
      ref.invalidate(catalogProvider);
      if (mounted) context.go('/');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(repositoryProvider)
          .archive(_item!.id, _item!.localRevision);
      ref.invalidate(catalogProvider);
      if (mounted) context.go('/');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.id == null ? 'افزودن لباس' : 'ویرایش لباس'),
    ),
    bottomNavigationBar: _item == null
        ? null
        : SafeArea(
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('save-garment'),
                        onPressed: _busy || _picking
                            ? null
                            : () => _save(false),
                        child: Text(_busy ? 'در حال ذخیره…' : 'ثبت لباس'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
    body: _item == null
        ? Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : Text(_error!),
          )
        : SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'عکس لباس را انتخاب کن',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'لباس را کامل و در نور کافی نشان بده. نام و قیمت اختیاری‌اند.',
                      ),
                      const SizedBox(height: 20),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: GarmentPhoto(
                          key: ValueKey(_photo),
                          path: _photo,
                          height: 200,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('pick-garment-photo'),
                        onPressed: _busy || _picking
                            ? null
                            : () => _pick(ImageSource.gallery),
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(
                          _picking
                              ? 'در حال آماده‌سازی عکس…'
                              : _photo == null
                              ? 'انتخاب عکس لباس'
                              : 'تغییر عکس لباس',
                        ),
                      ),
                      if (!kIsWeb)
                        TextButton.icon(
                          onPressed: _busy || _picking
                              ? null
                              : () => _pick(ImageSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: const Text('عکس گرفتن از لباس'),
                        ),
                      const SizedBox(height: 20),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'دسته لباس',
                        ),
                        items: garmentCategories.entries
                            .map(
                              (e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                            )
                            .toList(),
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _category = v!),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _photoType,
                        decoration: const InputDecoration(
                          labelText: 'نوع عکس لباس',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'flat-lay',
                            child: Text('لباس به‌تنهایی / روی چوب‌لباسی'),
                          ),
                          DropdownMenuItem(
                            value: 'model',
                            child: Text('تن شخص یا مانکن'),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _photoType = v!),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('garment-name'),
                        controller: _name,
                        maxLength: 120,
                        enabled: !_busy,
                        decoration: const InputDecoration(
                          labelText: 'نام لباس (اختیاری)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('garment-price'),
                        controller: _price,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'قیمت به تومان (اختیاری)',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return null;
                          }
                          final price = parseWhole(v);
                          return price == null ||
                                  price < 0 ||
                                  price > 999999999999
                              ? 'قیمت معتبر وارد کنید'
                              : null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _stock,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'موجودی',
                          helperText: 'اختیاری؛ عدد صفر یعنی ناموجود',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          final n = parseWhole(v);
                          return n == null || n < 0 || n > 999999
                              ? 'موجودی معتبر وارد کنید'
                              : null;
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('نمایش در اتاق پرو'),
                        value: _active,
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _active = v),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      TextButton(
                        key: const Key('save-draft'),
                        onPressed: _busy || _picking ? null : () => _save(true),
                        child: const Text('ذخیره پیش‌نویس'),
                      ),
                      if (widget.id != null)
                        TextButton.icon(
                          onPressed: _busy || _picking ? null : _archive,
                          icon: const Icon(Icons.archive_outlined),
                          label: const Text('آرشیو لباس'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
  );
}
