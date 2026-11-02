/// ============================================================
///  DISPLAY APP CONFIGURATION — Modify all system parameters here.
///  Copy this file to each display machine and adjust IPs as needed.
/// ============================================================
class DisplayConfig {
  DisplayConfig._(); // Prevent instantiation.

  // ── Identity — which display is this machine? ──────────────────────────────
  /// Set to 1 or 2, depending on which physical display this machine is.
  /// Display 1 shows CU1 + CU2 data on the left.
  /// Display 2 shows CU3 + CU4 data on the left.
  /// Both displays show cumulative totals of ALL CUs on the right.
  static const int displayId = 1;

  // ── Network — this display listens on this port ────────────────────────────
  /// Port on which this display listens for the MASTER's push connections.
  static const int listenPort = 65433;

  /// Optional: Bind to a specific IP on this machine (leave empty to bind all).
  static const String listenAddress = '0.0.0.0';

  // ── CU Assignment — which CUs does each display show on the left panel ─────
  /// Display 1 shows these CUs on the left (live receiving panel).
  static const List<String> display1CUs = ['CU1', 'CU2'];

  /// Display 2 shows these CUs on the left (live receiving panel).
  static const List<String> display2CUs = ['CU3', 'CU4'];

  // ── All known CU IDs (used for cumulative panel) ───────────────────────────
  static const List<String> allCuIds = ['CU1', 'CU2', 'CU3', 'CU4'];

  // ── Log settings ──────────────────────────────────────────────────────────
  /// Maximum number of log entries to keep in memory.
  static const int maxLogEntries = 500;

  // ── UI settings ────────────────────────────────────────────────────────────
  /// Maximum number of candidates to display per page before scrolling.
  static const int candidateDisplayLimit = 20;

  // ── Reconnect / timeout settings ──────────────────────────────────────────
  /// How long (ms) before a connection is considered stale.
  static const int connectionTimeoutMs = 30000;

  // ── Derived helpers ─────────────────────────────────────────────────────────
  /// Returns the CUs assigned to the left panel of this display.
  static List<String> get assignedCUs =>
      displayId == 1 ? display1CUs : display2CUs;

  /// Display name for UI.
  static String get displayName => 'Display $displayId';

  /// Label for the left panel.
  static String get leftPanelLabel =>
      '${assignedCUs.join(" + ")} — Live Data';
}
