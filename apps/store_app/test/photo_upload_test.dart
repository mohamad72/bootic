import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:store_app/data/photo_bytes.dart';

void main() {
  test(
    'API uploads are bounded JPEGs with white background for transparency',
    () {
      final input = img.Image(width: 1500, height: 2000, numChannels: 4);
      final result = prepareUploadPhoto(
        Uint8List.fromList(img.encodePng(input)),
      );
      final decoded = img.decodeJpg(result)!;
      expect(decoded.width, 768);
      expect(decoded.height, 1024);
      expect(decoded.getPixel(0, 0).r, greaterThan(245));
      expect(result.length, lessThan(150000));
    },
  );
}
