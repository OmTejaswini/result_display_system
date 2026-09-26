// ─────────────────────────────────────────────────────────────────────────────
// CameraConfig — Central place for all image-receiver network configuration.
//
// All 14 camera units use the same port but each has its own IP address.
// To deploy to production:
//   1. Set cameraPort to the actual camera unit port.
//   2. Fill cameraIps with the 14 actual camera IP addresses.
// No other file needs to be edited.
// ─────────────────────────────────────────────────────────────────────────────

class CameraConfig {
  CameraConfig._(); // not instantiable

  // ── Port — shared by ALL Camera Units ─────────────────────────────────────
  static const int cameraPort = 8485;

  // ── IP Addresses — one per Camera Unit (Cam-01 … Cam-14) ─────────────────
  //
  // Testing (single dummy camera on localhost):
  //   Use '127.0.0.1' for the active camera; leave the rest as placeholders.
  //
  // Production:
  //   Replace each entry with the actual camera unit IP address.
  static const List<String> cameraIps = [
    '127.0.0.1',    // Cam-01  (prod: e.g. '172.16.11.1')
    '127.0.0.2',    // Cam-02
    '127.0.0.3',    // Cam-03
    '127.0.0.4',    // Cam-04
    '127.0.0.5',    // Cam-05
    '127.0.0.6',    // Cam-06
    '127.0.0.7',    // Cam-07
    '127.0.0.8',    // Cam-08
    '127.0.0.9',    // Cam-09
    '127.0.0.10',   // Cam-10
    '127.0.0.11',   // Cam-11
    '127.0.0.12',   // Cam-12
    '127.0.0.13',   // Cam-13
    '127.0.0.14',   // Cam-14
  ];

  // ── Connection timing ──────────────────────────────────────────────────────

  /// How long to wait for a TCP connect before giving up.
  static const Duration connectTimeout = Duration(seconds: 3);

  /// How often the auto-reconnection timer retries disconnected cameras.
  static const Duration reconnectInterval = Duration(seconds: 30);

  // ── Performance (low-end / multi-platform) ─────────────────────────────────

  /// Max simultaneous TCP connect attempts. Keeps weak CPUs / NICs from stalling.
  static const int maxConcurrentConnects = 4;

  /// Minimum time between published frames per camera (~5 FPS).
  /// Intermediate TCP frames are dropped so UI/decode work stays bounded on
  /// Linux, Windows, and mobile — including low-end machines with all 14 up.
  static const Duration minFramePublishInterval = Duration(milliseconds: 200);

  /// Target UI grid refresh period. One setState batch for all dirty tiles.
  static const Duration uiFrameFlushInterval = Duration(milliseconds: 200);

  /// Decoded pixel width for grid tiles (keeps JPEG decode cheap).
  static const int gridDecodeWidth = 240;

  /// Decoded pixel width for fullscreen view.
  static const int fullscreenDecodeWidth = 960;
}
