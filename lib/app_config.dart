import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// ============================================================
///  APP CONFIGURATION
///  Loads configuration dynamically from an external 'config.json'
///  located next to the executable (release folder) or current directory.
///  If no config.json exists, uses sensible defaults and generates
///  a sample config.json so operators can easily change IPs and paths
///  without rebuilding the app.
/// ============================================================
class AppConfig {
  AppConfig._();

  // ── Defaults ────────────────────────────────────────────────
  static const List<String> defaultCuHosts = [
    '127.0.0.1', // CU-01
    '127.0.0.2', // CU-02
    '127.0.0.3', // CU-03
    '127.0.0.4', // CU-04
  ];

  static const List<int> defaultCuPorts = [
    65432, // CU-01
    65432, // CU-02
    65432, // CU-03
    65432, // CU-04
  ];

  static const int defaultConnectTimeoutSeconds = 5;
  static const int defaultReconnectIntervalSeconds = 30;
  static const int defaultCameraPort = 8485;
  static const List<String> defaultCameraIps = [
    '127.0.0.1', // Cam-01
    '127.0.0.2', // Cam-02
    '127.0.0.3', // Cam-03
    '127.0.0.4', // Cam-04
  ];
  static const List<int> defaultCameraPorts = [
    8485, // Cam-01
    8485, // Cam-02
    8485, // Cam-03
    8485, // Cam-04
  ];
  static const String defaultConstituencyDatPath = 'Constituency.dat';
  static const String defaultSymbolImagesDir = 'VVPAT_Slips';
  static const String defaultDefaultAcNumber = '001';
  static const String defaultDefaultPcNumber = '001';

  // ── Active Configuration (Mutable at startup) ───────────────
  static List<String> cuHosts = List.from(defaultCuHosts);
  static List<int> cuPorts = List.from(defaultCuPorts);

  static int get cuPort => cuPorts.isNotEmpty ? cuPorts.first : 65432;

  static int cuPortAt(int index) {
    if (index >= 0 && index < cuPorts.length) {
      return cuPorts[index];
    }
    return cuPort;
  }

  static List<String> cameraIps = List.from(defaultCameraIps);
  static List<int> cameraPorts = List.from(defaultCameraPorts);

  static int get cameraPort =>
      cameraPorts.isNotEmpty ? cameraPorts.first : defaultCameraPort;

  static int cuConnectTimeoutSeconds = defaultConnectTimeoutSeconds;
  static int cuReconnectIntervalSeconds = defaultReconnectIntervalSeconds;

  static String constituencyDatPath = defaultConstituencyDatPath;
  static String symbolImagesDir = defaultSymbolImagesDir;

  static String defaultAcNumber = defaultDefaultAcNumber;
  static String defaultPcNumber = defaultDefaultPcNumber;

  /// Path to the loaded config file, if found.
  static String? loadedConfigFilePath;

  /// Loads configuration from an external `config.json`.
  /// Checks:
  /// 1. Directory of the running executable (e.g. Release folder on client laptops)
  /// 2. Current working directory
  ///
  /// If neither contains `config.json`, generates a default `config.json`
  /// beside the executable so operators can edit it anytime.
  static Future<void> loadExternalConfig() async {
    try {
      final exeDir = _getExecutableDir();
      final cwd = Directory.current.path;

      final candidates = <String>[];
      if (exeDir != null && exeDir.isNotEmpty) {
        candidates.add(p.join(exeDir, 'config.json'));
        candidates.add(p.join(exeDir, 'app_config.json'));
      }
      candidates.add(p.join(cwd, 'config.json'));
      candidates.add(p.join(cwd, 'app_config.json'));

      File? configFile;
      for (final path in candidates) {
        final f = File(path);
        if (f.existsSync()) {
          configFile = f;
          break;
        }
      }

      if (configFile != null) {
        final content = await configFile.readAsString();
        final Map<String, dynamic> json = jsonDecode(content);
        _applyJsonConfig(json, configFile.parent.path);
        loadedConfigFilePath = configFile.path;
        debugPrint('[AppConfig] Loaded configuration from: ${configFile.path}');
      } else {
        // Fallback: check fallback search paths for Constituency.dat / VVPAT_Slips
        _resolveDefaultPaths(exeDir ?? cwd);

        // Auto-generate template config.json in release folder or cwd
        final targetDir = exeDir ?? cwd;
        final templatePath = p.join(targetDir, 'config.json');
        try {
          final templateFile = File(templatePath);
          if (!templateFile.existsSync()) {
            await templateFile.writeAsString(_generateDefaultJsonString());
            debugPrint(
              '[AppConfig] Created default config template at: $templatePath',
            );
          }
        } catch (e) {
          debugPrint('[AppConfig] Could not auto-generate template config: $e');
        }
      }
    } catch (e, st) {
      debugPrint('[AppConfig] Error loading external configuration: $e\n$st');
    }
  }

  static void _applyJsonConfig(Map<String, dynamic> json, String baseDir) {
    // CU Hosts
    final hostsVal = json['cu_hosts'] ?? json['cuHosts'];
    if (hostsVal is List) {
      final list = hostsVal
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .take(4)
          .toList();
      if (list.isNotEmpty) {
        cuHosts = list;
      }
    }

    // CU Ports
    final portsVal = json['cu_ports'] ?? json['cuPorts'];
    if (portsVal is List) {
      final list = <int>[];
      for (final item in portsVal.take(4)) {
        final port = int.tryParse(item.toString());
        if (port != null && port > 0 && port <= 65535) list.add(port);
      }
      if (list.isNotEmpty) {
        cuPorts = list;
      }
    } else {
      final portVal = json['cu_port'] ?? json['cuPort'];
      if (portVal != null) {
        final port = int.tryParse(portVal.toString());
        if (port != null && port > 0 && port <= 65535) {
          cuPorts = List.filled(cuHosts.length, port);
        }
      }
    }

    // Timeout & Reconnect
    final timeoutVal =
        json['cu_connect_timeout_seconds'] ?? json['cuConnectTimeoutSeconds'];
    if (timeoutVal != null) {
      final t = int.tryParse(timeoutVal.toString());
      if (t != null && t > 0) cuConnectTimeoutSeconds = t;
    }

    final reconnectVal =
        json['cu_reconnect_interval_seconds'] ??
        json['cuReconnectIntervalSeconds'];
    if (reconnectVal != null) {
      final r = int.tryParse(reconnectVal.toString());
      if (r != null && r > 0) cuReconnectIntervalSeconds = r;
    }

    // Paths (Resolve relative paths against baseDir)
    final datPathVal =
        json['constituency_dat_path'] ?? json['constituencyDatPath'];
    if (datPathVal != null) {
      final raw = datPathVal.toString().trim();
      constituencyDatPath = _resolvePath(raw, baseDir);
    }

    final imgDirVal = json['symbol_images_dir'] ?? json['symbolImagesDir'];
    if (imgDirVal != null) {
      final raw = imgDirVal.toString().trim();
      symbolImagesDir = _resolvePath(raw, baseDir);
    }

    // AC / PC Numbers
    final acVal = json['default_ac_number'] ?? json['defaultAcNumber'];
    if (acVal != null) defaultAcNumber = acVal.toString().trim();

    final pcVal = json['default_pc_number'] ?? json['defaultPcNumber'];
    if (pcVal != null) defaultPcNumber = pcVal.toString().trim();

    // Camera IPs (4 CUs max)
    final camIpsVal =
        json['camera_ips'] ?? json['cameraIps'] ?? json['camera_hosts'];
    if (camIpsVal is List) {
      final list = camIpsVal
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .take(4)
          .toList();
      if (list.isNotEmpty) {
        cameraIps = list;
      }
    }

    // Camera Ports
    final camPortsVal = json['camera_ports'] ?? json['cameraPorts'];
    if (camPortsVal is List) {
      final list = <int>[];
      for (final item in camPortsVal.take(4)) {
        final port = int.tryParse(item.toString());
        if (port != null && port > 0) list.add(port);
      }
      if (list.isNotEmpty) {
        cameraPorts = list;
      }
    } else {
      final camPortVal = json['camera_port'] ?? json['cameraPort'];
      if (camPortVal != null) {
        final port = int.tryParse(camPortVal.toString());
        if (port != null && port > 0) {
          cameraPorts = List.filled(cameraIps.length, port);
        }
      }
    }
  }

  static void _resolveDefaultPaths(String baseDir) {
    constituencyDatPath = _resolvePath(defaultConstituencyDatPath, baseDir);
    symbolImagesDir = _resolvePath(defaultSymbolImagesDir, baseDir);
  }

  static String _resolvePath(String raw, String baseDir) {
    if (raw.isEmpty) return '';
    final clean = raw.replaceAll('"', '').replaceAll("'", '').trim();
    if (p.isAbsolute(clean)) {
      return clean;
    }
    return p.normalize(p.join(baseDir, clean));
  }

  static String? _getExecutableDir() {
    try {
      final exe = Platform.resolvedExecutable;
      if (exe.isNotEmpty) {
        return File(exe).parent.path;
      }
    } catch (_) {}
    return null;
  }

  static String _generateDefaultJsonString() {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert({
      'cu_hosts': ['127.0.0.1', '127.0.0.2', '127.0.0.3', '127.0.0.4'],
      'cu_ports': [65432, 65432, 65432, 65432],
      'cu_connect_timeout_seconds': 5,
      'cu_reconnect_interval_seconds': 30,
      'camera_ips': ['127.0.0.1', '127.0.0.2', '127.0.0.3', '127.0.0.4'],
      'camera_ports': [8485, 8485, 8485, 8485],
      'constituency_dat_path': 'Constituency.dat',
      'symbol_images_dir': 'VVPAT_Slips',
      'default_ac_number': '001',
      'default_pc_number': '001',
    });
  }
}
