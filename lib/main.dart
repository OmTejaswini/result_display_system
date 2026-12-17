import 'dart:async';
import 'dart:io' show pid;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:multiwindow_view/multiwindow_view.dart';
import 'app_config.dart';
import 'screens/mode_selection_screen.dart';
import 'utils/stability_logger.dart';

Future<void> main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // Everything the app prints is also kept in app_stability.log (except the per-line OCR
      // data), so that after an unexplained close the last lines say what it was doing.
      StabilityLogger.rawPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        StabilityLogger.rawPrint!(message, wrapWidth: wrapWidth);
        if (message != null && !message.contains('RX:')) {
          StabilityLogger.note(message);
        }
      };
      StabilityLogger.note('===== session start (process $pid) =====');

      // Bound Flutter's decoded image cache to keep RAM low on low-end devices.
      PaintingBinding.instance.imageCache.maximumSize = 200;
      PaintingBinding.instance.imageCache.maximumSizeBytes = 32 * 1024 * 1024;

      // Capture framework errors without terminating the UI isolate.
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
        StabilityLogger.log(
          'FlutterError',
          details.exception,
          details.stack,
        );
      };

      // Capture uncaught asynchronous / platform dispatcher errors and mark
      // them handled so the application stays open unless closed by the user.
      PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
        StabilityLogger.log('PlatformDispatcher', error, stack);
        return true;
      };

      // Render a safe fallback instead of crashing the view on widget build errors.
      ErrorWidget.builder = (FlutterErrorDetails details) {
        StabilityLogger.log('ErrorWidget', details.exception, details.stack);
        return const SizedBox.shrink();
      };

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
    },
    (Object error, StackTrace stack) {
      StabilityLogger.log('ZoneError', error, stack);
    },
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
