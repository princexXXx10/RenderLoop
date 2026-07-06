import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'app/theme.dart';
import 'features/home/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // media_kit native libs are only bundled for Windows
  if (Platform.isWindows) {
    MediaKit.ensureInitialized();
  }

  // Force dark status bar for the neon aesthetic
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: RLColors.background,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  // Lock to portrait for consistent visualizer experience
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  runApp(const RenderLoopApp());
}

class RenderLoopApp extends StatelessWidget {
  const RenderLoopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RenderLoop',
      debugShowCheckedModeBanner: false,
      theme: RLTheme.dark,
      home: const HomeScreen(),
    );
  }
}
