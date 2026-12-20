import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/domain/garment.dart';

void main() {
  Garment photo() => Garment.create(id: 'coat', name: 'کاپشن').copyWith(
    isDraft: false,
    price: 1200000,
    photos: {'front': 'coat.png'},
    metadata: {'tryonMode': 'photo', 'photoType': 'flat-lay'},
  );

  test(
    'photo catalog registration needs no JSON or original-source anchors',
    () {
      expect(photo().validate(), isEmpty);
    },
  );

  test('a photo alone is enough for fitting, bad prices remain invalid', () {
    expect(photo().copyWith(clearPrice: true).validate(), isEmpty);
  });

  test('price cannot be negative', () {
    expect(photo().copyWith(price: -1).validate(), isNotEmpty);
  });

  test('unused legacy warp JSON does not block photo mode or get erased', () {
    final g = photo().copyWith(tryOnJson: 'legacy warp data');
    expect(g.validate(), isEmpty);
    expect(g.tryOnJson, 'legacy warp data');
  });

  test(
    'only registered available photographed garments enter the photo batch',
    () {
      final g = photo();
      expect(g.photoTryonEligible, isTrue);
      for (final invalid in [
        g.copyWith(isDraft: true),
        g.copyWith(archived: true),
        g.copyWith(isActive: false),
        g.copyWith(stock: 0),
        g.copyWith(photos: {}),
      ]) {
        expect(invalid.photoTryonEligible, isFalse);
      }
      expect(g.copyWith(category: 'trousers').photoTryonCategory, 'bottoms');
      expect(g.copyWith(category: 'dress').photoTryonCategory, 'one-pieces');
      expect(g.photoTryonCategory, 'tops');
    },
  );
}
