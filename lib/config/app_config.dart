// ─────────────────────────────────────────────────────────────────────────────
// AppConfig — Central place for all network configuration.
//
// To switch from testing to production:
//   1. Set controlUnitPort to the actual CU port (default 65432).
//   2. Fill controlUnitIps with the 14 actual CU IP addresses.
// No other file needs to be edited.
// ─────────────────────────────────────────────────────────────────────────────

class AppConfig {
  AppConfig._(); // not instantiable

  // ── Port — shared by ALL Control Units ────────────────────────────────────
  //
  // All 14 CUs listen on the same port; they are differentiated by IP address.
  static const int controlUnitPort = 65432;

  // ── IP Addresses — one per Control Unit (CU-01 … CU-14) ──────────────────
  //
  // Testing (single dummy CU on localhost):
  //   Use '127.0.0.1' for the active CU and any placeholder for the rest.
  //
  // Production (Raspberry Pi units):
  //   Replace each entry with the actual CU IP address.

  static const List<String> controlUnitIps = [
    '127.0.0.1',       // CU-01  (prod: e.g. '172.16.11.1')
    '127.0.0.2',       // CU-02
    '127.0.0.3',       // CU-03
    '127.0.0.4',       // CU-04
    '127.0.0.5',       // CU-05
    '127.0.0.6',       // CU-06
    '127.0.0.7',       // CU-07
    '127.0.0.8',       // CU-08
    '127.0.0.9',       // CU-09
    '127.0.0.10',      // CU-10
    '127.0.0.11',      // CU-11
    '127.0.0.12',      // CU-12
    '127.0.0.13',      // CU-13
    '127.0.0.14',      // CU-14
  ];

  // ── Connection timing ──────────────────────────────────────────────────────

  /// How long to wait for a TCP connect before giving up.
  static const Duration connectTimeout = Duration(seconds: 3);

  /// How often the auto-reconnection timer retries disconnected CUs.
  static const Duration reconnectInterval = Duration(seconds: 30);

  /// Max simultaneous TCP connect attempts (low-end / multi-platform).
  static const int maxConcurrentConnects = 4;
}
