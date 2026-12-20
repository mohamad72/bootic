import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:store_app/app/providers.dart';
import 'package:store_app/data/app_database.dart';
import 'package:store_app/data/garment_repository_impl.dart';
import 'package:store_app/domain/garment.dart';
import 'package:store_app/presentation/simple_garment_editor_screen.dart';

void main() {
  testWidgets(
    'editing a name preserves existing discount and hidden legacy data',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = GarmentRepositoryImpl(db);
      await repo.save(
        Garment.create(id: 'old', name: 'قدیمی').copyWith(
          isDraft: false,
          price: 100000,
          discountPrice: 80000,
          photos: {'front': 'old.png'},
          metadata: {'tryonMode': 'photo'},
          aiImportJson: '{"legacy":true}',
        ),
        0,
      );
      final router = GoRouter(
        initialLocation: '/edit',
        routes: [
          GoRoute(
            path: '/edit',
            builder: (_, _) => const SimpleGarmentEditorScreen(id: 'old'),
          ),
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final field = tester.widget<TextFormField>(
        find.byKey(const Key('garment-price')),
      );
      expect(field.controller!.text, '۸۰۰۰۰');
      await tester.enterText(find.byKey(const Key('garment-name')), 'نام جدید');
      await tester.ensureVisible(find.byKey(const Key('save-garment')));
      await tester.tap(find.byKey(const Key('save-garment')));
      await tester.pumpAndSettle();
      final saved = (await repo.get('old'))!;
      expect(saved.name, 'نام جدید');
      expect(saved.price, 100000);
      expect(saved.discountPrice, 80000);
      expect(saved.aiImportJson, '{"legacy":true}');
    },
  );
}
