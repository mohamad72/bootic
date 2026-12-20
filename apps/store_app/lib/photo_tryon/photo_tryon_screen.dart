import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'free_tryon_service.dart';

class PhotoTryonScreen extends StatefulWidget {
  const PhotoTryonScreen({super.key});
  @override
  State<PhotoTryonScreen> createState() => _PhotoTryonScreenState();
}

class _PhotoTryonScreenState extends State<PhotoTryonScreen> {
  final _picker = ImagePicker();
  FreeTryonService? _service;
  Uint8List? _person, _garment, _result;
  String _photoType = 'flat-lay', _category = 'tops', _progress = '';
  String? _error;
  bool _busy = false, _consent = false, _showBefore = false, _picking = false;

  @override
  void dispose() {
    _service?.close();
    super.dispose();
  }

  Future<void> _pick(bool person, ImageSource source) async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1536,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (file == null) return;
      if (await file.length() > 15 * 1024 * 1024) {
        throw const TryonFailure('حجم عکس باید کمتر از ۱۵ مگابایت باشد.');
      }
      final bytes = await file.readAsBytes();
      // Decode before accepting the input; corrupt files must not reach inference.
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1200);
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
      if (!mounted) return;
      setState(() {
        if (person) {
          _person = bytes;
        } else {
          _garment = bytes;
        }
        _result = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is TryonFailure
              ? e.message
              : 'باز کردن عکس ممکن نشد. یک عکس JPG یا PNG انتخاب کنید.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _generate() async {
    if (_busy || _person == null || _garment == null || !_consent) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _showBefore = false;
    });
    final service = FreeTryonService();
    _service = service;
    try {
      final result = await service.generate(
        person: _person!,
        garment: _garment!,
        photoType: _photoType,
        category: _category,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      if (mounted) setState(() => _result = result);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      service.close();
      _service = null;
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: const Color(0xfff7f5f0),
      title: const Text(
        'بوتیک / اتاق پرو',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      actions: [
        TextButton(
          onPressed: _busy || _picking
              ? null
              : () => setState(() {
                  _person = null;
                  _garment = null;
                  _result = null;
                  _error = null;
                  _consent = false;
                }),
          child: const Text('شروع دوباره'),
        ),
        const SizedBox(width: 12),
      ],
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),
                const Text(
                  'قبل از پوشیدن، ببین.',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'یک عکس از خودت، یک عکس از لباس؛ یک ترکیب تازه.',
                  style: TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xffe6ede7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'تست رایگان آنلاین • FASHN در Hugging Face\nپردازش روی سرور انجام می‌شود؛ صف و سهمیه محدود است و ممکن است سرویس موقتاً پاسخ ندهد.',
                  ),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, box) {
                    final person = _input(
                      true,
                      '۱. عکس قدی شما',
                      'روبرو، نور کافی، دست‌ها کمی دور از بدن',
                      _person,
                    );
                    final garment = _input(
                      false,
                      '۲. عکس لباس',
                      'لباس کامل و واضح، ترجیحاً با پس‌زمینه ساده',
                      _garment,
                    );
                    return box.maxWidth > 640
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: person),
                              const SizedBox(width: 20),
                              Expanded(child: garment),
                            ],
                          )
                        : Column(
                            children: [
                              person,
                              const SizedBox(height: 16),
                              garment,
                            ],
                          );
                  },
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 20,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 230,
                      child: DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'نوع لباس',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'tops',
                            child: Text('کاپشن و بالاتنه'),
                          ),
                          DropdownMenuItem(
                            value: 'bottoms',
                            child: Text('شلوار و پایین‌تنه'),
                          ),
                          DropdownMenuItem(
                            value: 'one-pieces',
                            child: Text('لباس یک‌تکه'),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                _category = v!;
                                _result = null;
                              }),
                      ),
                    ),
                    SizedBox(
                      width: 260,
                      child: DropdownButtonFormField<String>(
                        initialValue: _photoType,
                        decoration: const InputDecoration(
                          labelText: 'عکس لباس چطور گرفته شده؟',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'flat-lay',
                            child: Text('لباس به‌تنهایی / روی چوب‌لباسی'),
                          ),
                          DropdownMenuItem(
                            value: 'model',
                            child: Text('تن یک شخص یا مانکن'),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                _photoType = v!;
                                _result = null;
                              }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _consent,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _consent = v!),
                  title: const Text(
                    'با ارسال این دو عکس به دموی عمومی Hugging Face / FASHN موافقم.',
                  ),
                  subtitle: const Text(
                    'اجازهٔ صاحب عکس را بگیرید. این نسخه عکس‌ها را در کاتالوگ ذخیره نمی‌کند.',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed:
                      _busy ||
                          _picking ||
                          !_consent ||
                          _person == null ||
                          _garment == null
                      ? null
                      : _generate,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(_busy ? 'در حال ساخت عکس…' : '۳. لباس را تنم کن'),
                ),
                if (_busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 10),
                  Text(_progress, textAlign: TextAlign.center),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(_error!),
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'نتیجهٔ پرو',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (_result != null)
                            TextButton(
                              onPressed: () =>
                                  setState(() => _showBefore = !_showBefore),
                              child: Text(
                                _showBefore ? 'نمایش نتیجه' : 'مقایسه با اصل',
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_result != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 680),
                          child: Image.memory(
                            _showBefore ? _person! : _result!,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                const Text('نمایش تصویر خروجی ممکن نشد.'),
                          ),
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 56),
                          child: Column(
                            children: [
                              Icon(
                                Icons.checkroom_outlined,
                                size: 48,
                                color: Color(0xff74877c),
                              ),
                              SizedBox(height: 12),
                              Text('عکس جدیدت اینجا نمایش داده می‌شود.'),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      const Text(
                        'پیش‌نمایش ظاهری است؛ اندازه و تن‌خور واقعی لباس را تضمین نمی‌کند.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _input(
    bool person,
    String title,
    String hint,
    Uint8List? bytes,
  ) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(hint, style: const TextStyle(color: Colors.black54, fontSize: 12)),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ColoredBox(
            color: const Color(0xfff3f3ef),
            child: SizedBox(
              height: 230,
              child: bytes == null
                  ? Icon(
                      person ? Icons.person_outline : Icons.checkroom_outlined,
                      size: 66,
                      color: const Color(0xffa3afa5),
                    )
                  : Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy || _picking
              ? null
              : () => _pick(person, ImageSource.gallery),
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(bytes == null ? 'انتخاب عکس' : 'تغییر عکس'),
        ),
        if (!kIsWeb)
          TextButton.icon(
            onPressed: _busy || _picking
                ? null
                : () => _pick(person, ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('گرفتن عکس'),
          ),
      ],
    ),
  );
}
