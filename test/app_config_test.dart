import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:result_display_system/app_config.dart';

void main() {
  test('AppConfig loads settings from config.json and resolves relative paths', () async {
    final tempDir = await Directory.systemTemp.createTemp('app_config_test_');
    final configFile = File(p.join(tempDir.path, 'config.json'));

    final sampleConfig = {
      'cu_hosts': ['192.168.1.50', '192.168.1.51', '192.168.1.52', '192.168.1.53'],
      'cu_ports': [8001, 8002, 8003, 8004],
      'cu_connect_timeout_seconds': 10,
      'cu_reconnect_interval_seconds': 15,
      'constituency_dat_path': 'Constituency.dat',
      'symbol_images_dir': 'VVPAT_Slips',
      'default_ac_number': '042',
      'default_pc_number': '007',
    };

    await configFile.writeAsString(jsonEncode(sampleConfig));

    // Save previous Directory.current and switch to tempDir
    final previousDir = Directory.current;
    Directory.current = tempDir;

    try {
      await AppConfig.loadExternalConfig();

      expect(AppConfig.cuHosts, ['192.168.1.50', '192.168.1.51', '192.168.1.52', '192.168.1.53']);
      expect(AppConfig.cuPorts, [8001, 8002, 8003, 8004]);
      expect(AppConfig.cuConnectTimeoutSeconds, 10);
      expect(AppConfig.cuReconnectIntervalSeconds, 15);
      expect(AppConfig.defaultAcNumber, '042');
      expect(AppConfig.defaultPcNumber, '007');

      // Relative path resolved relative to tempDir
      expect(AppConfig.constituencyDatPath, p.join(tempDir.path, 'Constituency.dat'));
      expect(AppConfig.symbolImagesDir, p.join(tempDir.path, 'VVPAT_Slips'));
    } finally {
      Directory.current = previousDir;
      await tempDir.delete(recursive: true);
    }
  });
}
