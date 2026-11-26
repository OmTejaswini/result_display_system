/// ============================================================
///  APP CONFIGURATION — All system parameters here.
///  Edit this file to point at the real CU IPs/ports.
/// ============================================================
class AppConfig {
  AppConfig._();

  // ── Four CU TCP Connections ──────────────────────────────────
  /// IP addresses of the four Control Units.
  /// For Windows testing with the simulator, all four can be '127.0.0.1'
  /// and differentiated by port below.
  static const List<String> cuHosts = [
    '127.0.0.1', // CU-01
    '127.0.0.2', // CU-02
    '127.0.0.3', // CU-03
    '127.0.0.4', // CU-04
  ];

  /// TCP ports for each CU (index-matched to cuHosts).
  /// For production where all CUs share the same port, set all to the same value.
  static const List<int> cuPorts = [
    65432, // CU-01
    65432, // CU-02
    65432, // CU-03
    65432, // CU-04
  ];

  /// Default single CU port fallback.
  static int get cuPort => cuPorts.isNotEmpty ? cuPorts.first : 65432;

  /// Timeout (seconds) when attempting to connect.
  static const int cuConnectTimeoutSeconds = 5;

  /// How often (seconds) to retry a disconnected CU.
  static const int cuReconnectIntervalSeconds = 30;

  // ── Constituency data file ───────────────────────────────────
  /// Absolute path to Constituency.dat file.
  /// Leave empty to let the app search the executable's directory.
  static const String constituencyDatPath =
      r'C:\Users\PDIC1\Downloads\Constituency.dat';

  /// Absolute path to the VVPAT symbol images directory.
  /// Leave empty to let the app search the executable's directory.
  static const String symbolImagesDir = r'C:\Users\PDIC1\Downloads\VVPAT_Slips';

  // ── Header Display ───────────────────────────────────────────
  static const String defaultAcNumber = '001';
  static const String defaultPcNumber = '001';
}
