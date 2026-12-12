import 'package:flutter/material.dart';
import 'package:multiwindow_view/multiwindow_view.dart';
import 'app_config.dart';
import 'screens/mode_selection_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.loadExternalConfig();

  runMultiApp(
    config: MultiAppConfig(
      generalParams: const MultiPlatformParams(
        closeMode: CloseMode.softCascade,
        enableDynamicAnchor: true,
      ),
      globalWindowOptions: const WindowOptions(
        size: Size(1280, 720),
        minimumSize: Size(800, 600),
        alignment: Alignment.center,
        title: 'Election Counting Monitoring System',
      ),
    ),
    home: (context, windowId) => const MyApp(),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Election Counting Monitoring System',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: const ModeSelectionScreen(),
    );
  }
}
