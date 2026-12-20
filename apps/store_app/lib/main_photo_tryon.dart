import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'photo_tryon/photo_tryon_screen.dart';

void main() => runApp(const PhotoTryonApp());

class PhotoTryonApp extends StatelessWidget {
  const PhotoTryonApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'بوتیک | اتاق پرو',
    debugShowCheckedModeBanner: false,
    locale: const Locale('fa', 'IR'),
    supportedLocales: const [Locale('fa', 'IR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'Vazirmatn',
      scaffoldBackgroundColor: const Color(0xfff7f5f0),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff24564a)),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    ),
    home: const PhotoTryonScreen(),
  );
}
