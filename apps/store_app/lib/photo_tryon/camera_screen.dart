import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../domain/persian.dart';
import 'capture_cleanup_io.dart'
    if (dart.library.js_interop) 'capture_cleanup_web.dart';

const uploadNotice =
    'با زدن دکمه، عکس شما و لباس انتخابی برای ساخت تصویر به سرویس عمومی FASHN در Hugging Face ارسال می‌شوند.';

abstract interface class StillCamera {
  Future<void> open();
  Widget preview();
  Future<Uint8List> capture();
  Future<void> close();
}

// Web video size already includes rotation. Match the entire captured frame.
Widget webCameraPreview(Size sensor, Widget preview) =>
    AspectRatio(aspectRatio: sensor.aspectRatio, child: preview);

class DeviceCamera implements StillCamera {
  CameraController? _controller;
  bool _closed = false;
  @override
  Future<void> open() async {
    final cameras = await availableCameras();
    if (_closed) return;
    if (cameras.isEmpty) throw StateError('No camera');
    final lens = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );
    final controller = CameraController(
      lens,
      ResolutionPreset.high,
      enableAudio: false,
    );
    _controller = controller;
    await controller.initialize();
  }

  @override
  Widget preview() {
    final controller = _controller!;
    if (!kIsWeb) return CameraPreview(controller);
    return webCameraPreview(
      controller.value.previewSize!,
      controller.buildPreview(),
    );
  }

  @override
  Future<Uint8List> capture() async {
    final file = await _controller!.takePicture();
    try {
      return await file.readAsBytes();
    } finally {
      await releaseCapture(file.path);
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({required this.camera, super.key});
  final StillCamera camera;
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  bool _ready = false, _closed = false, _taking = false;
  int _remaining = 0;
  Timer? _timer;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  Future<void> _open() async {
    try {
      await widget.camera.open().timeout(const Duration(seconds: 30));
      if (mounted && !_closed) setState(() => _ready = true);
    } catch (_) {
      _stop(
        'دسترسی به دوربین ممکن نشد. مجوز دوربین را بررسی کنید یا از گالری عکس انتخاب کنید.',
      );
    }
  }

  void _stop(String message) {
    if (!mounted || _closed) return;
    setState(() => _error = message);
    _release();
  }

  void _release() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    unawaited(widget.camera.close().catchError((Object _) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A native permission dialog can cause an inactive event during startup.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        (state == AppLifecycleState.inactive && _ready)) {
      _stop('دوربین متوقف شد. برای گرفتن عکس دوباره وارد دوربین شوید.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release();
    super.dispose();
  }

  void _countdown() {
    if (_closed || _taking || _remaining > 0) return;
    setState(() => _remaining = 5);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _remaining--);
      if (_remaining == 0) {
        timer.cancel();
        _capture();
      }
    });
  }

  Future<void> _capture() async {
    if (_closed || _taking || ModalRoute.of(context)?.isCurrent != true) return;
    setState(() => _taking = true);
    try {
      final photo = await widget.camera.capture().timeout(
        const Duration(seconds: 15),
      );
      if (!mounted || _closed || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      setState(() => _ready = false);
      _release();
      Navigator.pop(context, photo);
    } catch (_) {
      _stop('ثبت عکس ممکن نشد. دوباره دوربین را باز کنید.');
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (popped, _) {
      if (popped) _release();
    },
    child: Scaffold(
      backgroundColor: const Color(0xff101615),
      appBar: AppBar(
        title: const Text('عکس پرو'),
        foregroundColor: Colors.white,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close),
          tooltip: 'بستن دوربین',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: _error != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.no_photography_outlined,
                          color: Colors.white70,
                          size: 52,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('بازگشت به اتاق پرو'),
                        ),
                      ],
                    )
                  : !_ready || _closed
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: widget.camera.preview(),
                                ),
                              ),
                              if (_remaining > 0)
                                CircleAvatar(
                                  radius: 48,
                                  backgroundColor: Colors.black54,
                                  child: Text(
                                    faDigits(_remaining),
                                    style: const TextStyle(
                                      fontSize: 56,
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * .42,
                          ),
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 12),
                                const Text(
                                  'روبه‌روی دوربین بایست و دست‌ها را کمی از بدن فاصله بده.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  uploadNotice,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                if (_remaining > 0)
                                  FilledButton.tonal(
                                    key: const Key('cancel-countdown'),
                                    onPressed: () {
                                      _timer?.cancel();
                                      setState(() => _remaining = 0);
                                    },
                                    child: const Text('لغو شمارش معکوس'),
                                  )
                                else
                                  FilledButton.icon(
                                    key: const Key('shutter'),
                                    onPressed: _taking ? null : _countdown,
                                    icon: const Icon(Icons.timer_outlined),
                                    label: Text(
                                      _taking
                                          ? 'در حال ثبت عکس…'
                                          : 'ثبت و ارسال با تأخیر ۵ ثانیه',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}
