/// ============================================================
///  DISPLAY WEB SERVER CONFIGURATION
///  All display-server parameters are defined here.
///  Edit this file to change ports, routes, CU assignments,
///  or automatic-launch behaviour. Do not scatter settings
///  throughout other files.
/// ============================================================
class DisplayWebConfig {
  DisplayWebConfig._(); // Prevent instantiation.

  // ── HTTP / WebSocket server ────────────────────────────────────────────────
  /// Port the HTTP + WebSocket server listens on.
  /// Browser URLs: http://LAPTOP-IP:8080/display1  and  /display2
  static const int httpPort = 8080;

  /// Bind address. '0.0.0.0' makes the server reachable on all interfaces
  /// (LAN clients included). Use '127.0.0.1' to restrict to localhost only.
  static const String bindAddress = '0.0.0.0';

  // ── HTTP routes ───────────────────────────────────────────────────────────
  static const String display1Route = '/display1';
  static const String display2Route = '/display2';

  // ── WebSocket routes ──────────────────────────────────────────────────────
  static const String wsDisplay1Route = '/ws/display1';
  static const String wsDisplay2Route = '/ws/display2';

  // ── CU-to-display assignment (fixed, never swapped) ───────────────────────
  /// CUs whose individual live data is shown on Display 1 (right panel).
  static const List<String> display1CUs = ['CU1', 'CU2'];

  /// CUs whose individual live data is shown on Display 2 (right panel).
  static const List<String> display2CUs = ['CU3', 'CU4'];

  // ── Auto-launch settings (Configuration A — same laptop) ─────────────────
  /// Automatically open Display 1 and Display 2 in browser tabs on start.
  static const bool autoLaunchBrowsers = true;

  /// Open browsers in kiosk / fullscreen mode (uses --kiosk flag for Chrome).
  static const bool kioskMode = false;

  // ── Reconnection behaviour ────────────────────────────────────────────────
  /// Maximum number of WebSocket clients allowed per display channel.
  /// Increase if you need more than one browser per display for mirroring.
  static const int maxClientsPerDisplay = 4;

  // ── Helpers ───────────────────────────────────────────────────────────────
  static String get serverUrl => 'http://localhost:$httpPort';
  static String get display1Url => '$serverUrl$display1Route';
  static String get display2Url => '$serverUrl$display2Route';
}

