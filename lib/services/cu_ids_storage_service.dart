import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persists the 10 authorized Control Unit (CU) IDs across application restarts
/// and clears them on Hard Reset.
class CuIdsStorageService {
  CuIdsStorageService._();

  static final CuIdsStorageService instance = CuIdsStorageService._();

  static const int requiredCount = 10;
  static const String _fileName = 'allowed_cu_ids.json';

  /// Cached CU IDs, also serving as an in-memory fallback when platform
  /// channels (e.g. `path_provider` in widget tests) are unavailable.
  List<String> _cachedCuIds = const [];
  int _pendingCount = 0;
  Future<void>? _queue;

  @visibleForTesting
  Future<Directory> Function()? directoryProviderForTest;

  Future<T> _serial<T>(Future<T> Function() action) async {
    _pendingCount++;
    final Future<void>? prev = _queue;
    final Completer<void> done = Completer<void>();
    _queue = done.future;
    try {
      if (prev != null) {
        try {
          await prev;
        } catch (_) {}
      }
      return await action();
    } finally {
      _pendingCount--;
      if (_pendingCount == 0 && identical(_queue, done.future)) {
        _queue = null;
      }
      done.complete();
    }
  }

  /// Waits for any queued read/write/clear operation to finish.
  Future<void> waitForIdle() async {
    while (_queue != null) {
      await _queue;
    }
  }

  List<String> get cachedCuIds => List<String>.unmodifiable(_cachedCuIds);

  bool get hasValidTenCuIds => _cachedCuIds.length == requiredCount;

  /// Validates and normalizes a list of CU IDs. Returns an empty list if there
  /// are not exactly [requiredCount] unique non-empty IDs (case-insensitive).
  static List<String> normalizeAndValidate(Iterable<String> rawIds) {
    final List<String> cleaned = [];
    final Set<String> seenLower = {};
    for (final raw in rawIds) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        return const [];
      }
      final lower = trimmed.toLowerCase();
      if (!seenLower.add(lower)) {
        return const [];
      }
      cleaned.add(trimmed);
    }
    if (cleaned.length != requiredCount) {
      return const [];
    }
    return List<String>.unmodifiable(cleaned);
  }

  Future<File?> _resolveStorageFile() async {
    try {
      final Directory dir = directoryProviderForTest != null
          ? await directoryProviderForTest!()
          : await getApplicationDocumentsDirectory();
      return File(p.join(dir.path, _fileName));
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('[CuIdsStorageService] Failed to resolve storage dir: $e');
      return null;
    }
  }

  /// Loads the saved CU IDs from disk (or memory fallback in widget tests).
  Future<List<String>> loadCuIds() => _serial(() async {
    final File? file = await _resolveStorageFile();
    if (file == null) {
      return cachedCuIds;
    }

    try {
      if (!await file.exists()) {
        _cachedCuIds = const [];
        return const [];
      }
      final String raw = await file.readAsString();
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) {
        _cachedCuIds = const [];
        return const [];
      }
      final List<String> validated = normalizeAndValidate(
        decoded.map((e) => e.toString()),
      );
      _cachedCuIds = validated;
      return cachedCuIds;
    } catch (e) {
      debugPrint('[CuIdsStorageService] Error reading CU IDs: $e');
      _cachedCuIds = const [];
      return const [];
    }
  });

  /// Saves exactly 10 unique non-empty CU IDs to disk (and cache).
  Future<void> saveCuIds(List<String> ids) => _serial(() async {
    final List<String> validated = normalizeAndValidate(ids);
    if (validated.length != requiredCount) {
      throw ArgumentError(
        'Expected $requiredCount unique non-empty CU IDs, got ${ids.length}.',
      );
    }

    final File? file = await _resolveStorageFile();
    if (file != null) {
      try {
        await file.parent.create(recursive: true);
        await file.writeAsString(jsonEncode(validated), flush: true);
      } catch (e) {
        debugPrint('[CuIdsStorageService] Error writing CU IDs: $e');
      }
    }
    _cachedCuIds = validated;
  });

  /// Clears saved CU IDs from both memory and disk (used on Hard Reset).
  Future<void> clearCuIds() => _serial(() async {
    _cachedCuIds = const [];
    final File? file = await _resolveStorageFile();
    if (file == null) {
      return;
    }

    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('[CuIdsStorageService] Error clearing CU IDs: $e');
    }
  });

  @visibleForTesting
  void resetForTest({bool clearDirectoryProvider = false}) {
    _cachedCuIds = const [];
    _pendingCount = 0;
    _queue = null;
    if (clearDirectoryProvider) {
      directoryProviderForTest = null;
    }
  }
}
