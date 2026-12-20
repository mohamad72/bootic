import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/providers.dart';
import 'app/store_app.dart';
import 'data/browser_garment_repository.dart';
import 'data/local_asset_store.dart';
import 'domain/local_access.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final repository = BrowserGarmentRepository();
    final remembered = LocalAccess.hasPreviouslyGranted(
      rememberedSetting: await repository.readSetting(
        LocalAccess.accessGrantedSetting,
      ),
      storeName: await repository.readSetting('storeName'),
    );
    runApp(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repository),
          assetStoreProvider.overrideWithValue(LocalAssetStore.forBrowser()),
          initialAccessProvider.overrideWithValue(remembered),
        ],
        child: const StoreApp(),
      ),
    );
  } catch (_) {
    runApp(const StartupFailureApp());
  }
}
