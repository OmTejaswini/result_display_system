import 'dart:async';
import '../database/database.dart';
import '../services/cu_server_service.dart';
import '../services/cu_message_parser.dart';
import '../services/display_server_service.dart';
import '../services/websocket_display_server.dart';
import '../app_config.dart';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DataCoordinator
//
// Ties together the CU client, WebSocket display server, and database.
// Acts as the single source of truth for in-memory state.
//
// Connection flow:
//   1. start() is called when CountingScreen opens.
//   2. CuClientService dials each CU IP (from AppConfig) and sends 'TEXT' trigger.
//   3. WebSocketDisplayServer starts an HTTP+WebSocket server on httpPort.
//      Browser clients connect to /display1 or /display2 to view results.
//
// Data isolation guarantee:
//   - CU data processing and DB writes are completely independent of display
//     connection state. If no displays are connected, vote data continues to
//     be received and persisted without any loss.
//   - Display clients receive a full snapshot when they (re-)connect, so
//     they will always catch up with the latest state.
// ─────────────────────────────────────────────────────────────────────────────

class DataCoordinator {
  final AppDatabase database;
  late final CuClientService _cuClient;
  late final WebSocketDisplayServer _wsServer;

  // Keep the legacy DisplayClientService for log streaming (the UI subscribes
  // to displayLogStream / displayLogHistory). We use it only for logging; it
  // no longer manages display sockets.
  final DisplayClientService _legacyLogService = DisplayClientService();

  // In-memory state — mirrors the database for fast UI reads.
  // Keys are AppConfig.cuIds labels (e.g. 'CU1') for UI grouping.
  final Map<String, Map<String, int>> cuCounts =
      {}; // cuLabel → {candName → count}
  final Map<String, int> candidateTotals =
      {}; // candName → total across all CUs
  final Map<String, bool> cuConnected = {}; // cuLabel → connected?
  final List<String> candidateNames =
      []; // ordered list of all known candidates

  // Broadcast stream — UI rebuilds on every event.
  final _updateController = StreamController<DataUpdate>.broadcast();
  Stream<DataUpdate> get updates => _updateController.stream;

  bool _started = false;

  DataCoordinator({required this.database}) {
    _wsServer = WebSocketDisplayServer();
    _cuClient = CuClientService(
      database: database,
      onData: _onCuData,
      onStatus: _onCuStatus,
      onLog: _log,
    );

    // Initialise connectivity state for all configured CU labels.
    for (final id in AppConfig.cuIds) {
      cuConnected[id] = false;
      cuCounts[id] = {};
    }
  }

  // ── Convenience log delegate ─────────────────────────────────────────────

  void _log(DisplayLogLevel level, String message, [String? detail]) {
    _legacyLogService.log(level, message, detail);
    _wsServer.log(level, message, detail);
  }

  // -- Start -------------------------------------------------------------------

  Future<void> start() async {
    if (_started) return;
    _started = true;

    _log(
      DisplayLogLevel.info,
      '[STAGE 1: SYSTEM-START] Election Monitoring System initializing...',
      'CUs: ${AppConfig.cuIds.join(", ")}',
    );

    // Load persisted state from DB so data survives app restarts.
    await _loadPersistedState();

    // Start the WebSocket display server (HTTP + WS on httpPort).
    await _wsServer.start();

    // Connect outbound to all CUs (retries forever on failure).
    await _cuClient.start();

    // Push initial snapshot so any browser that connects sees data immediately.
    _pushDisplayUpdate();
  }

  // -- Load persisted state ----------------------------------------------------

  Future<void> _loadPersistedState() async {
    try {
      final allCounts = await database.getAllCuCounts();
      final totals = await database.getCandidateTotals();
      final cus = await database.getAllControlUnits();

      cuCounts.clear();
      for (final id in AppConfig.cuIds) {
        cuCounts[id] = allCounts[id] ?? {};
      }

      candidateTotals
        ..clear()
        ..addAll(totals);

      // Build candidate list from all known sources.
      final allCandidates = <String>{};
      allCandidates.addAll(totals.keys);
      for (final m in allCounts.values) {
        allCandidates.addAll(m.keys);
      }
      candidateNames
        ..clear()
        ..addAll(allCandidates);

      // All CUs start as disconnected on load; live status comes from the client.
      for (final cu in cus) {
        if (cuConnected.containsKey(cu.cuId)) {
          cuConnected[cu.cuId] = false;
        }
      }

      final grandTotal = candidateTotals.values.fold<int>(0, (a, b) => a + b);
      _log(
        DisplayLogLevel.info,
        '[STAGE 1: DB-LOAD] Read persisted SQLite state: ${candidateNames.length} candidates, '
        'Grand Total: $grandTotal votes across ${cus.length} registered CUs',
      );
    } catch (e) {
      _log(
        DisplayLogLevel.error,
        '[STAGE 1: DB-LOAD] ✗ Failed to load persisted state from SQLite: $e',
      );
      debugPrint('[Coordinator] Failed to load persisted state: $e');
    }
  }

  // -- CU batch data callback (called from CuClientService) --------------------

  /// Called once per complete POLLRESULT block after it has been committed
  /// to the database. Updates in-memory state and notifies UI + displays.
  void _onCuData(String cuLabel, CuPollResult result) async {
    // Ensure the CU entry exists in the in-memory map.
    cuCounts.putIfAbsent(cuLabel, () => {});

    // Update all candidate vote counts for this CU.
    for (final entry in result.candidateVotes.entries) {
      final candName = entry.key;
      final count = entry.value;

      cuCounts[cuLabel]![candName] = count;

      // Track candidate in ordered list if newly seen.
      if (!candidateNames.contains(candName)) {
        candidateNames.add(candName);
      }
    }

    // Recompute cumulative totals for every candidate in this block.
    for (final candName in result.candidateVotes.keys) {
      final newTotal = cuCounts.values.fold<int>(
        0,
        (sum, m) => sum + (m[candName] ?? 0),
      );
      candidateTotals[candName] = newTotal;
    }

    final grandTotal = candidateTotals.values.fold<int>(0, (a, b) => a + b);
    _log(
      DisplayLogLevel.data,
      '[STAGE 5: AGGREGATE] $cuLabel block processed: +${result.totalPolled} votes polled. '
      'Recalculated Grand Total: $grandTotal votes (${candidateNames.length} candidates)',
    );

    // Push updated snapshot to all WebSocket display clients.
    _pushDisplayUpdate();

    // Notify UI to rebuild.
    if (!_updateController.isClosed) {
      _updateController.add(
        DataUpdate(
          type: UpdateType.countUpdate,
          cuId: cuLabel,
          candidateName: null,
          count: result.totalPolled,
        ),
      );
    }
  }

  // -- CU status callback -------------------------------------------------------

  void _onCuStatus(String cuId, bool connected) {
    cuConnected[cuId] = connected;
    _wsServer.pushCuStatus(cuId, connected);

    if (!_updateController.isClosed) {
      _updateController.add(
        DataUpdate(
          type: UpdateType.statusChange,
          cuId: cuId,
          connected: connected,
        ),
      );
    }
  }

  // -- Push display update -------------------------------------------------------

  /// Builds the display payload and broadcasts to all WebSocket clients.
  void _pushDisplayUpdate() {
    final totalPolled =
        candidateTotals.values.fold<int>(0, (a, b) => a + b);

    _wsServer.pushUpdate(
      cumulative: Map.unmodifiable(candidateTotals),
      candidateNames: List.unmodifiable(candidateNames),
      cuData: {
        for (final entry in cuCounts.entries)
          entry.key: Map.unmodifiable(entry.value),
      },
      cuStatus: Map.unmodifiable(cuConnected),
      totalPolled: totalPolled,
    );
  }

  // -- Public getters ----------------------------------------------------------

  /// Number of display clients connected across both channels.
  int get connectedDisplayCount => _wsServer.totalClientCount;

  /// Number of display clients on Display 1.
  int get display1ClientCount => _wsServer.display1ClientCount;

  /// Number of display clients on Display 2.
  int get display2ClientCount => _wsServer.display2ClientCount;

  int get connectedCuCount => _cuClient.connectedCuCount;

  Map<String, int> getCountsForCu(String cuId) => cuCounts[cuId] ?? {};

  int getTotalForCandidate(String candidateName) =>
      candidateTotals[candidateName] ?? 0;

  /// Stream of display log entries — subscribe in the UI to show a live log panel.
  Stream<DisplayLogEntry> get displayLogStream =>
      _legacyLogService.logStream;

  /// Full log history (for initial render of the log panel).
  List<DisplayLogEntry> get displayLogHistory =>
      _legacyLogService.logHistory;

  // -- Hard reset ---------------------------------------------------------------

  Future<void> hardReset() async {
    _log(
      DisplayLogLevel.warning,
      '[STAGE 5: HARD-RESET] Initiating full system hard reset — clearing DB and in-memory cache...',
    );

    await database.hardReset();

    cuCounts.clear();
    candidateTotals.clear();
    candidateNames.clear();
    for (final id in AppConfig.cuIds) {
      cuCounts[id] = {};
      cuConnected[id] = false;
    }

    _log(
      DisplayLogLevel.success,
      '[STAGE 5: HARD-RESET] ✓ Hard reset complete. Broadcasting reset to all display clients.',
    );

    // Broadcast reset message to all WebSocket clients.
    _wsServer.pushReset();

    if (!_updateController.isClosed) {
      _updateController.add(DataUpdate(type: UpdateType.hardReset));
    }
  }

  // -- Dispose -----------------------------------------------------------------

  Future<void> dispose() async {
    await _cuClient.stop();
    await _wsServer.stop();
    if (!_updateController.isClosed) {
      await _updateController.close();
    }
    await database.close();
  }
}

// -- Data update event ---------------------------------------------------------

enum UpdateType { countUpdate, statusChange, hardReset }

class DataUpdate {
  final UpdateType type;
  final String? cuId;
  final String? candidateName;
  final int? count;
  final bool? connected;

  DataUpdate({
    required this.type,
    this.cuId,
    this.candidateName,
    this.count,
    this.connected,
  });
}
