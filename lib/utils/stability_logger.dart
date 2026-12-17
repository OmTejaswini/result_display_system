import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Lightweight, non-throwing file logger for diagnosing unexpected errors or
/// restarts on target devices without a console window.
///
/// Errors go through [log] and are written at once. Ordinary diagnostics (connection state,
/// window events, reload steps) go through [note] and are written within a quarter of a second,
/// so that after an unexplained close the last lines show what the app was doing.
class StabilityLogger {
  StabilityLogger._();

  static const int _maxLogBytes = 512 * 1024; // 512 KB cap
  static const int _maxNotesPerSecond = 300;
  static String? _resolvedLogPath;

  /// The original debugPrint, kept so that [log] does not echo itself back into the file.
  static DebugPrintCallback? rawPrint;

  static final StringBuffer _pending = StringBuffer();
  static Timer? _flushTimer;
  static int _approxSize = -1;
  static int _noteWindowStart = 0;
  static int _noteWindowCount = 0;
  static int _noteDropped = 0;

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

  /// Records one line of ordinary diagnostics.
  static void note(String line) {
    try {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (nowSec != _noteWindowStart) {
        if (_noteDropped > 0) {
          _pending.writeln(
            '[${DateTime.now().toIso8601String()}] ($_noteDropped log lines skipped: too many per second)',
          );
        }
        _noteWindowStart = nowSec;
        _noteWindowCount = 0;
        _noteDropped = 0;
      }
      if (++_noteWindowCount > _maxNotesPerSecond) {
        _noteDropped++;
        return;
      }
      _pending.writeln('[${DateTime.now().toIso8601String()}] $line');
      _flushTimer ??= Timer(const Duration(milliseconds: 250), () {
        _flushTimer = null;
        _flush();
      });
    } catch (_) {}
  }

  static void _flush() {
    try {
      if (_pending.isEmpty) return;
      final text = _pending.toString();
      _pending.clear();
      final path = _getLogPath();
      if (path == null) return;
      final file = File(path);
      if (_approxSize < 0) {
        _approxSize = file.existsSync() ? file.lengthSync() : 0;
      }
      if (_approxSize > _maxLogBytes) {
        final backup = File('$path.old');
        if (backup.existsSync()) {
          backup.deleteSync();
        }
        file.renameSync(backup.path);
        _approxSize = 0;
      }
      file.writeAsStringSync(text, mode: FileMode.append, flush: false);
      _approxSize += text.length;
    } catch (_) {
      // Never throw from the stability logger.
    }
  }

  static void log(String source, Object error, [StackTrace? stackTrace]) {
    final timestamp = DateTime.now().toIso8601String();
    final message = stackTrace != null
        ? '[$timestamp] [$source] $error\n$stackTrace\n'
        : '[$timestamp] [$source] $error\n';

    (rawPrint ?? debugPrint)(message);

    _pending.write(message);
    _flush();
  }
}
