// lib/services/constituency_service.dart
// Parses Constituency.dat and resolves symbol image paths dynamically.

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../app_config.dart';

class CandidateInfo {
  final int number;
  final String name;
  final String symbolPath; // absolute resolved path, or '' if not found

  const CandidateInfo({
    required this.number,
    required this.name,
    required this.symbolPath,
  });
}

class ConstituencyService {
  static ConstituencyService? _instance;
  static ConstituencyService get instance =>
      _instance ??= ConstituencyService._();
  ConstituencyService._();

  List<CandidateInfo>? _cached;

  /// Returns parsed candidate list (cached after first call).
  Future<List<CandidateInfo>> loadCandidates() async {
    if (_cached != null) return _cached!;
    _cached = await _parse();
    return _cached!;
  }

  void clearCache() => _cached = null;

  // ── Helpers ───────────────────────────────────────────────────

  Future<List<CandidateInfo>> _parse() async {
    final datFile = _findDatFile();
    if (datFile == null) {
      debugPrint('[ConstituencyService] Constituency.dat not found.');
      return [];
    }
    debugPrint('[ConstituencyService] Reading: ${datFile.path}');
    final lines = await datFile.readAsLines();
    final baseDir = datFile.parent.path;
    final candidates = <CandidateInfo>[];

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final parts = line.split(',');
      if (parts.length < 3) continue;
      final num = int.tryParse(parts[0].trim());
      if (num == null) continue;
      final name = parts[1].trim();
      final relPath = parts.sublist(2).join(',').trim(); // handle commas in path
      final absPath = _resolveImagePath(relPath, baseDir);
      candidates.add(CandidateInfo(
        number: num,
        name: name,
        symbolPath: absPath,
      ));
    }
    debugPrint('[ConstituencyService] Loaded ${candidates.length} candidates.');
    return candidates;
  }

  File? _findDatFile() {
    // 1. Configured path
    if (AppConfig.constituencyDatPath.isNotEmpty) {
      final f = File(AppConfig.constituencyDatPath);
      if (f.existsSync()) return f;
    }
    // 2. Executable directory
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final f1 = File(p.join(exeDir, 'Constituency.dat'));
      if (f1.existsSync()) return f1;
      final f2 = File(p.join(exeDir, 'data', 'Constituency.dat'));
      if (f2.existsSync()) return f2;
    } catch (_) {}
    // 3. Current directory
    final f3 = File('Constituency.dat');
    if (f3.existsSync()) return f3;
    return null;
  }

  String _resolveImagePath(String relPath, String baseDir) {
    if (relPath.isEmpty) return '';

    // Determine symbol images root
    String? imgRoot;
    if (AppConfig.symbolImagesDir.isNotEmpty) {
      imgRoot = AppConfig.symbolImagesDir;
    } else {
      try {
        imgRoot = File(Platform.resolvedExecutable).parent.path;
      } catch (_) {
        imgRoot = Directory.current.path;
      }
    }

    // Try relPath directly from imgRoot, then from baseDir
    final candidates = [
      p.join(imgRoot!, relPath),
      p.join(imgRoot, p.basename(relPath)),
      p.join(baseDir, relPath),
      p.join(baseDir, p.basename(relPath)),
      relPath, // absolute or CWD-relative as-is
    ];

    for (final path in candidates) {
      if (File(path).existsSync()) {
        debugPrint('[ConstituencyService] Symbol resolved: $path');
        return path;
      }
    }
    debugPrint('[ConstituencyService] Symbol not found for: $relPath');
    return '';
  }
}
