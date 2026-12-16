// lib/services/constituency_service.dart
// Parses Constituency.dat (both binary and text/CSV formats)
// and resolves symbol image paths dynamically (including SymbolX.bmp naming).

import 'dart:convert';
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
    final baseDir = datFile.parent.path;

    try {
      final bytes = await datFile.readAsBytes();
      final dirListingCache = <String, Map<String, String>>{};
      // 1. Try parsing binary format (standard EVM/VVPAT binary format)
      final binaryCandidates = _parseBinary(bytes, baseDir, dirListingCache);
      if (binaryCandidates != null && binaryCandidates.isNotEmpty) {
        debugPrint(
          '[ConstituencyService] Loaded ${binaryCandidates.length} candidates from binary Constituency.dat.',
        );
        return binaryCandidates;
      }

      // 2. Fallback to text/CSV format
      final textCandidates = _parseText(bytes, baseDir, dirListingCache);
      debugPrint(
        '[ConstituencyService] Loaded ${textCandidates.length} candidates from text Constituency.dat.',
      );
      return textCandidates;
    } catch (e) {
      debugPrint('[ConstituencyService] Error reading Constituency.dat: $e');
      return [];
    }
  }

  /// Parses binary Constituency.dat format:
  /// Header:
  ///   uint32 BE: total candidates count
  ///   uint32 BE: language ID
  ///   uint32 BE: language name byte length
  ///   UTF-16BE bytes: language name (e.g. "English")
  ///   uint32 BE: font name byte length
  ///   UTF-16BE bytes: font name (e.g. "Arial")
  /// Candidate records (repeated for each candidate):
  ///   uint32 BE: candidate number (1-based)
  ///   uint32 BE: candidate name byte length
  ///   UTF-16BE bytes: candidate name
  ///   uint32 BE: unused (v1)
  ///   uint32 BE: unused (v2)
  ///   uint32 BE: symbol path byte length
  ///   UTF-16BE bytes: symbol path (e.g. "E:/Symbols/1.bmp")
  List<CandidateInfo>? _parseBinary(
    Uint8List bytes,
    String baseDir, [
    Map<String, Map<String, String>>? dirListingCache,
  ]) {
    if (bytes.length < 16) return null;

    try {
      final byteData = ByteData.view(
        bytes.buffer,
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
      int offset = 0;

      final candidateCount = byteData.getUint32(offset, Endian.big);
      offset += 4;
      if (candidateCount == 0 || candidateCount > 500) return null;

      final langId = byteData.getUint32(offset, Endian.big);
      offset += 4;

      final langNameLen = byteData.getUint32(offset, Endian.big);
      offset += 4;
      if (offset + langNameLen > bytes.length) return null;
      final langName = _decodeUtf16Be(bytes, offset, langNameLen);
      offset += langNameLen;

      final fontNameLen = byteData.getUint32(offset, Endian.big);
      offset += 4;
      if (offset + fontNameLen > bytes.length) return null;
      final fontName = _decodeUtf16Be(bytes, offset, fontNameLen);
      offset += fontNameLen;

      debugPrint(
        '[ConstituencyService] Binary header: candidates=$candidateCount, langId=$langId, lang="$langName", font="$fontName"',
      );

      final candidates = <CandidateInfo>[];

      for (int i = 0; i < candidateCount; i++) {
        if (offset + 8 > bytes.length) break;
        final candNum = byteData.getUint32(offset, Endian.big);
        offset += 4;

        final nameByteLen = byteData.getUint32(offset, Endian.big);
        offset += 4;
        if (offset + nameByteLen > bytes.length) break;
        final candName = _decodeUtf16Be(bytes, offset, nameByteLen);
        offset += nameByteLen;

        // Two 32-bit values (v1, v2)
        if (offset + 8 > bytes.length) break;
        offset += 8;

        if (offset + 4 > bytes.length) break;
        final symByteLen = byteData.getUint32(offset, Endian.big);
        offset += 4;
        if (offset + symByteLen > bytes.length) break;
        final symPath = _decodeUtf16Be(bytes, offset, symByteLen);
        offset += symByteLen;

        final resolvedPath = _resolveImagePath(
          candNum,
          symPath,
          baseDir,
          dirListingCache,
        );
        candidates.add(
          CandidateInfo(
            number: candNum,
            name: candName,
            symbolPath: resolvedPath,
          ),
        );
      }

      if (candidates.isNotEmpty) {
        return candidates;
      }
    } catch (e) {
      debugPrint('[ConstituencyService] Binary parse exception: $e');
    }
    return null;
  }

  /// Fallback parser for text/CSV formats (e.g. 1, Ajay Kumar, Symbols/1.bmp)
  List<CandidateInfo> _parseText(
    Uint8List bytes,
    String baseDir, [
    Map<String, Map<String, String>>? dirListingCache,
  ]) {
    String content;
    try {
      content = utf8.decode(bytes);
    } catch (_) {
      try {
        content = latin1.decode(bytes);
      } catch (_) {
        return [];
      }
    }

    final lines = content.split(RegExp(r'\r?\n'));
    final candidates = <CandidateInfo>[];

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final parts = line.split(',');
      if (parts.length < 3) continue;
      final num = int.tryParse(parts[0].trim());
      if (num == null) continue;
      final name = parts[1].trim();
      final relPath = parts.sublist(2).join(',').trim();
      final absPath = _resolveImagePath(num, relPath, baseDir, dirListingCache);
      candidates.add(
        CandidateInfo(number: num, name: name, symbolPath: absPath),
      );
    }
    return candidates;
  }

  /// Decodes UTF-16BE bytes to String, discarding null characters and trimming.
  String _decodeUtf16Be(Uint8List bytes, int offset, int lengthInBytes) {
    final buffer = StringBuffer();
    for (int i = 0; i < lengthInBytes - 1; i += 2) {
      final codeUnit = (bytes[offset + i] << 8) | bytes[offset + i + 1];
      if (codeUnit != 0) {
        buffer.writeCharCode(codeUnit);
      }
    }
    return buffer.toString().trim();
  }

  File? _checkFile(String rawPath) {
    if (rawPath.trim().isEmpty) return null;
    final clean = rawPath.trim().replaceAll('"', '').replaceAll("'", '');
    final f = File(clean);
    if (f.existsSync()) return f;

    final norm = File(p.normalize(clean));
    if (norm.existsSync()) return norm;

    // Defensive recovery: if backslashes were stripped e.g. "C:UsersPDIC1..."
    if (clean.length > 3 &&
        clean[1] == ':' &&
        !clean.contains('\\') &&
        !clean.contains('/')) {
      final reconstructed = _tryReconstructWindowsPath(clean);
      if (reconstructed != null && File(reconstructed).existsSync()) {
        return File(reconstructed);
      }
    }
    return null;
  }

  String? _tryReconstructWindowsPath(String stripped) {
    // Attempt common folder repairs
    String s = stripped;
    if (s.startsWith('C:Users')) {
      s = s.replaceFirst('C:Users', r'C:\Users\');
      final match = RegExp(
        r'C:\\Users\\([^\\]+)(Downloads|Documents|Desktop|AppData)(.*)',
      ).firstMatch(s);
      if (match != null) {
        final user = match.group(1);
        final folder = match.group(2);
        final rest = match.group(3);
        final repaired = 'C:\\Users\\$user\\$folder\\$rest';
        if (File(repaired).existsSync() || Directory(repaired).existsSync()) {
          return repaired;
        }
      }
    }
    return null;
  }

  File? _findDatFile() {
    // 1. Configured path from AppConfig
    if (AppConfig.constituencyDatPath.isNotEmpty) {
      final f = _checkFile(AppConfig.constituencyDatPath);
      if (f != null) return f;
    }

    // 2. Next to configured symbol images dir (e.g. Downloads folder)
    if (AppConfig.symbolImagesDir.isNotEmpty) {
      final imgDir = _checkDirectory(AppConfig.symbolImagesDir);
      if (imgDir != null) {
        final fNext = File(p.join(imgDir.parent.path, 'Constituency.dat'));
        if (fNext.existsSync()) return fNext;
        final fInside = File(p.join(imgDir.path, 'Constituency.dat'));
        if (fInside.existsSync()) return fInside;
      }
    }

    // 3. Executable directory
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final f1 = File(p.join(exeDir, 'Constituency.dat'));
      if (f1.existsSync()) return f1;
      final f2 = File(p.join(exeDir, 'data', 'Constituency.dat'));
      if (f2.existsSync()) return f2;
    } catch (_) {}

    // 4. Current working directory
    final f3 = File('Constituency.dat');
    if (f3.existsSync()) return f3;
    final f4 = File(p.join('data', 'Constituency.dat'));
    if (f4.existsSync()) return f4;

    return null;
  }

  Directory? _checkDirectory(String rawPath) {
    if (rawPath.trim().isEmpty) return null;
    final clean = rawPath.trim().replaceAll('"', '').replaceAll("'", '');
    final d = Directory(clean);
    if (d.existsSync()) return d;

    final norm = Directory(p.normalize(clean));
    if (norm.existsSync()) return norm;

    if (clean.length > 3 &&
        clean[1] == ':' &&
        !clean.contains('\\') &&
        !clean.contains('/')) {
      final reconstructed = _tryReconstructWindowsPath(clean);
      if (reconstructed != null && Directory(reconstructed).existsSync()) {
        return Directory(reconstructed);
      }
    }
    return null;
  }

  /// Resolves the symbol image path for a candidate by checking candidate number
  /// patterns (e.g. Symbol1.bmp, Symbol01.bmp, 1.bmp) across configured directories.
  String _resolveImagePath(
    int candidateNumber,
    String symPath,
    String baseDir, [
    Map<String, Map<String, String>>? dirListingCache,
  ]) {
    final searchDirs = <String>[];

    void addDir(String? dirPath) {
      if (dirPath == null || dirPath.trim().isEmpty) return;
      final dir = _checkDirectory(dirPath);
      if (dir != null && !searchDirs.contains(dir.path)) {
        searchDirs.add(dir.path);
      }
    }

    // 1. Configured symbols directory
    addDir(AppConfig.symbolImagesDir);

    // 2. Dat file base directory & standard subfolders
    addDir(baseDir);
    addDir(p.join(baseDir, 'VVPAT_Slips'));
    addDir(p.join(baseDir, 'Symbols'));
    addDir(p.join(baseDir, 'symbols'));

    // 3. Executable directory & data subfolders
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      addDir(exeDir);
      addDir(p.join(exeDir, 'VVPAT_Slips'));
      addDir(p.join(exeDir, 'Symbols'));
      addDir(p.join(exeDir, 'data', 'VVPAT_Slips'));
      addDir(p.join(exeDir, 'data', 'Symbols'));
    } catch (_) {}

    // 4. Current working directory
    addDir(Directory.current.path);
    addDir(p.join(Directory.current.path, 'VVPAT_Slips'));
    addDir(p.join(Directory.current.path, 'Symbols'));

    // If symPath is already a valid absolute or relative path, check directly
    if (symPath.isNotEmpty) {
      final directFile = _checkFile(symPath);
      if (directFile != null) {
        debugPrint(
          '[ConstituencyService] Symbol direct match: ${directFile.path}',
        );
        return directFile.path;
      }
    }

    // Build candidate file names to search for:
    // e.g. for candidate #1:
    // Symbol1.bmp, Symbol01.bmp, symbol1.bmp, symbol01.bmp,
    // Symbol_1.bmp, 1.bmp, etc.
    final candidateFilenames = <String>{};

    final numStr = candidateNumber.toString();
    final paddedNumStr = candidateNumber.toString().padLeft(2, '0');

    final extensions = ['.bmp', '.png', '.jpg', '.jpeg'];

    for (final ext in extensions) {
      candidateFilenames.add('Symbol$numStr$ext');
      candidateFilenames.add('Symbol$paddedNumStr$ext');
      candidateFilenames.add('symbol$numStr$ext');
      candidateFilenames.add('symbol$paddedNumStr$ext');
      candidateFilenames.add('Symbol_$numStr$ext');
      candidateFilenames.add('Symbol_$paddedNumStr$ext');
      candidateFilenames.add('$numStr$ext');
      candidateFilenames.add('$paddedNumStr$ext');
    }

    if (symPath.isNotEmpty) {
      final base = p.basename(symPath);
      candidateFilenames.add(base);
      final baseNoExt = p.basenameWithoutExtension(symPath);
      for (final ext in extensions) {
        candidateFilenames.add('Symbol$baseNoExt$ext');
        candidateFilenames.add('Symbol_$baseNoExt$ext');
        candidateFilenames.add('$baseNoExt$ext');
      }
    }

    final cache = dirListingCache ?? <String, Map<String, String>>{};
    Map<String, String> getDirFiles(String dir) {
      return cache.putIfAbsent(dir, () {
        final map = <String, String>{};
        try {
          for (final entity in Directory(dir).listSync()) {
            if (entity is File) {
              map.putIfAbsent(
                p.basename(entity.path).toLowerCase(),
                () => entity.path,
              );
            }
          }
        } catch (_) {}
        return map;
      });
    }

    // Check search directories for each candidate name via cached listing
    for (final dir in searchDirs) {
      final filesByLowerName = getDirFiles(dir);
      for (final name in candidateFilenames) {
        final match = filesByLowerName[name.toLowerCase()];
        if (match != null) {
          debugPrint(
            '[ConstituencyService] Symbol resolved: $match for cand #$candidateNumber',
          );
          return match;
        }
      }
    }

    // Directory regex scan as fallback (case-insensitive check for Symbol1.bmp)
    final regex = RegExp(
      '^symbol_?0*$numStr\\.(bmp|png|jpe?g)\$',
      caseSensitive: false,
    );
    for (final dir in searchDirs) {
      final filesByLowerName = getDirFiles(dir);
      for (final entry in filesByLowerName.entries) {
        if (regex.hasMatch(entry.key)) {
          debugPrint(
            '[ConstituencyService] Symbol matched via scan: ${entry.value} for cand #$candidateNumber',
          );
          return entry.value;
        }
      }
    }

    debugPrint(
      '[ConstituencyService] Symbol not found for cand #$candidateNumber (symPath: $symPath)',
    );
    return '';
  }
}
