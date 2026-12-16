import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Lightweight, non-throwing file logger for diagnosing unexpected errors or
/// restarts on target devices without a console window.
class StabilityLogger {
  StabilityLogger._();

  static const int _maxLogBytes = 512 * 1024; // 512 KB cap
  static String? _resolvedLogPath;

  static String? _getLogPath() {
    if (_resolvedLogPath != null) return _resolvedLogPath;

    try {
      final exePath = Platform.resolvedExecutable;
      final exeName = p.basenameWithoutExtension(exePath).toLowerCase();
      if (exePath.isNotEmpty &&
          exeName != 'flutter_tester' &&
          exeName != 'dart') {
        final exeDir = File(exePath).parent.path;
        _resolvedLogPath = p.join(exeDir, 'app_stability.log');
        return _resolvedLogPath;
      }
    } catch (_) {}

    try {
      _resolvedLogPath = p.join(
        Directory.systemTemp.path,
        'result_display_system_stability.log',
      );
      return _resolvedLogPath;
    } catch (_) {
      return null;
    }
  }

  static void log(String source, Object error, [StackTrace? stackTrace]) {
    final timestamp = DateTime.now().toIso8601String();
    final message = stackTrace != null
        ? '[$timestamp] [$source] $error\n$stackTrace\n'
        : '[$timestamp] [$source] $error\n';

    debugPrint(message);

    try {
      final path = _getLogPath();
      if (path == null) return;
      final file = File(path);
      if (file.existsSync() && file.lengthSync() > _maxLogBytes) {
        final backup = File('$path.old');
        if (backup.existsSync()) {
          backup.deleteSync();
        }
        file.renameSync(backup.path);
      }
      file.writeAsStringSync(message, mode: FileMode.append, flush: false);
    } catch (_) {
      // Never throw from the stability logger.
    }
  }
}
