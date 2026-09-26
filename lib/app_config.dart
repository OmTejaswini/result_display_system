/// ============================================================
///  APP CONFIGURATION — Modify all system parameters here.
/// ============================================================
class AppConfig {
  AppConfig._(); // Prevent instantiation.

  // ── CU TCP Connection ─────────────────────────────────────────────────────
  /// IP address of the Control Unit (Python TCP server).
  static const String cuHost = '127.0.0.1';

  /// TCP port the Control Unit listens on.
  static const int cuPort = 65432;

  /// Timeout (seconds) when attempting to connect to the CU.
  static const int cuConnectTimeoutSeconds = 5;

  // ── Display Timing ────────────────────────────────────────────────────────
  /// Delay (milliseconds) between displaying consecutive candidate rows.
  /// This matches the real EVM output cadence. If the real gap between
  /// two consecutive candidate lines is smaller than [minRealGapThresholdMs],
  /// this value is used as a fallback.
  static const int minCandidateDisplayDelayMs = 5000; // 5 seconds

  /// Minimum real gap (ms) required to use the real timestamp; otherwise
  /// [minCandidateDisplayDelayMs] is used.
  static const int minRealGapThresholdMs = 500;

  // ── Auto-scroll ───────────────────────────────────────────────────────────
  /// Seconds of inactivity after which the candidate list auto-scrolls.
  static const int autoScrollInactivitySeconds = 10;

  /// Period (seconds) between auto-scroll steps.
  static const int autoScrollPeriodSeconds = 5;

  /// Maximum candidates shown at one time per panel.
  static const int candidateDisplayLimit = 16;

  /// Candidates per column (left/right within a panel).
  static const int candidatesPerColumn = 8;

  // ── Header Display ────────────────────────────────────────────────────────
  static const String defaultAcNumber = '001';
  static const String defaultPcNumber = '001';
}
