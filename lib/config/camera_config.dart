import '../app_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CameraConfig — Central place for 4-CU camera image-receiver configuration.
//
// Reads active values from AppConfig (which loads optional overrides from
// config.json at startup) and enforces the 4-CU camera scope.
// ─────────────────────────────────────────────────────────────────────────────

class CameraConfig {
  CameraConfig._();

  static const int maxCameras = 4;

  static int get cameraPort => AppConfig.cameraPort;

  static List<String> get cameraIps =>
      List.unmodifiable(AppConfig.cameraIps.take(maxCameras));

  static List<int> get cameraPorts {
    final ips = cameraIps;
    return List.generate(ips.length, (i) {
      if (i < AppConfig.cameraPorts.length) {
        return AppConfig.cameraPorts[i];
      }
      return cameraPort;
    });
  }

  static Duration get connectTimeout =>
      Duration(seconds: AppConfig.cuConnectTimeoutSeconds);

  static Duration get reconnectInterval =>
      Duration(seconds: AppConfig.cuReconnectIntervalSeconds);
}
