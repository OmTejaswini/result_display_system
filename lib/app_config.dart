/// ============================================================
///  APP CONFIGURATION — Modify all system parameters here.
/// ============================================================
class AppConfig {
  AppConfig._(); // Prevent instantiation.

  // ── CU IP Addresses ───────────────────────────────────────────────────────
  /// The IPs of each Control Unit. The MASTER connects OUT to these IPs.
  /// CUs will listen/wait forever; the master initiates all connections.
  /// Index matches cuIds: cuIps[0] is the IP for cuIds[0], etc.
  static const List<String> cuIps = [
    '127.0.0.1',
    '127.0.0.2',
    '127.0.0.3',
    '127.0.0.4',
  ];

  /// Port that each CU listens on (master connects to this port on each CU).
  static const int cuListenPort = 65432;

  // ── CU Identification ─────────────────────────────────────────────────────
  /// Total number of Control Units in the system.
  static const int totalCUs = 4;

  /// CU IDs are strings: 'CU1', 'CU2', 'CU3', 'CU4'.
  static const List<String> cuIds = ['CU1', 'CU2', 'CU3', 'CU4'];

  // ── Display HTTP/WebSocket Server ─────────────────────────────────────────
  /// The HTTP + WebSocket display server port.
  /// Browser clients open: http://LAPTOP-IP:httpServerPort/display1 (or /display2).
  /// WebSocket:             ws://LAPTOP-IP:httpServerPort/ws/display1 (or /ws/display2).
  /// Set in DisplayWebConfig for all display-specific options.
  static const int httpServerPort = 8080;

  // ── Display Layout — which CUs each display shows ─────────────────────────
  /// Display 1 shows individual live data for these 2 CUs (right panel).
  /// Left panel on BOTH displays always shows ALL 4 CUs cumulatively.
  static const List<String> display1CUs = ['CU1', 'CU2'];

  /// Display 2 shows individual live data for these 2 CUs (right panel).
  static const List<String> display2CUs = ['CU3', 'CU4'];

  // ── Trigger Messages ──────────────────────────────────────────────────────
  /// The exact message the master sends to ALL CUs to trigger counting.
  /// Sent immediately after the Counting Screen is opened.
  static const String cuTriggerMessage = 'TEXT';

  // ── Connection ────────────────────────────────────────────────────────────
  /// Timeout in seconds waiting for ACK before retry.
  static const int ackTimeoutSeconds = 5;

  /// How long (in ms) to wait before retrying a failed connection to a CU.
  static const int reconnectDelayMs = 3000;

  // ── Header Display ────────────────────────────────────────────────────────
  static const String defaultAcNumber = '001';
  static const String defaultPcNumber = '001';

  // ── Auto-scroll ───────────────────────────────────────────────────────────
  static const int autoScrollInactivitySeconds = 10;
  static const int autoScrollPeriodSeconds = 5;
  static const int candidateDisplayLimit = 16;
  static const int candidatesPerColumn = 8;

  // ── Retry / Dedup ─────────────────────────────────────────────────────────
  /// Maximum message ID history kept in memory for deduplication.
  static const int dedupCacheSize = 10000;
}
