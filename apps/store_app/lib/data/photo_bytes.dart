import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// The model processes RGB; avoid uploading large lossless catalog PNGs.
Uint8List prepareUploadPhoto(Uint8List bytes) {
  final oriented = _decode(bytes);
  final bounded = oriented.width > 1024 || oriented.height > 1024
      ? img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? 1024 : null,
          height: oriented.height > oriented.width ? 1024 : null,
        )
      : oriented;
  final rgb = img.Image(width: bounded.width, height: bounded.height);
  img.fill(rgb, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(rgb, bounded);
  return Uint8List.fromList(img.encodeJpg(rgb, quality: 85));
}

img.Image _decode(Uint8List bytes) {
  if (bytes.length > 15 * 1024 * 1024) {
    throw ArgumentError('حجم عکس باید کمتر از ۱۵ مگابایت باشد');
  }
  final decoder = img.findDecoderForData(bytes);
  final header = decoder?.startDecode(bytes);
  if (header == null ||
      header.width > 6000 ||
      header.height > 6000 ||
      header.width < 64 ||
      header.height < 64) {
    throw ArgumentError('عکس معتبر با ابعاد ۶۴ تا ۶۰۰۰ پیکسل انتخاب کنید');
  }
  final image = decoder!.decodeFrame(0);
  if (image == null) throw ArgumentError('خواندن عکس ممکن نشد');
  return img.bakeOrientation(image);
}

Uint8List preparePhoto(Uint8List bytes) {
  final oriented = _decode(bytes);
  final bounded = oriented.width > 1200 || oriented.height > 1600
      ? img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? 1200 : null,
          height: oriented.height > oriented.width ? 1600 : null,
        )
      : oriented;
  final clean = img.Image(
    width: bounded.width,
    height: bounded.height,
    numChannels: 4,
  );
  for (final p in bounded) {
    clean.setPixelRgba(p.x, p.y, p.r, p.g, p.b, p.a);
  }
  return Uint8List.fromList(img.encodePng(clean));
}
