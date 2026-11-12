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
      {}; // cuLabel → {candName → count} (current round)
  final Map<String, List<String>> cuMeta =
      {}; // cuLabel → pre-candidate metadata lines
  final Map<String, Map<String, dynamic>> cuCurrentCandidate =
      {}; // cuLabel → {'name': candName, 'votes': count} while streaming
  final Map<String, bool> cuCompleted =
      {}; // cuLabel → true once END is received for current round
  final Map<String, int> committedTotals =
      {}; // candName → DB-committed cumulative total across completed rounds
  final Map<String, Map<String, int>> serialVotes =
      {}; // slNum → {candName → last committed votes for that CU serial}
  final Map<String, String> cuStreamingSerial =
      {}; // cuLabel → slNum currently being streamed (before END)
  final Map<String, Map<String, int>> cuStreamingVotes =
      {}; // cuLabel → {candName → count} for an active round before END
  final Map<String, int> candidateTotals =
      {}; // candName → committedTotals + active streaming votes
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
      onCandidateUpdate: _onCandidateLine,
      onMetaLine: _onMetaLine,
      onBlockComplete: _onBlockComplete,
      onStatus: _onCuStatus,
      onLog: _log,
    );

    // Initialise connectivity state for all configured CU labels.
    for (final id in AppConfig.cuIds) {
      cuConnected[id] = false;
      cuCounts[id] = {};
      cuMeta[id] = [];
      cuCompleted[id] = false;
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

    // Seed the display cache immediately so connecting browsers see restored state.
    _pushDisplayUpdate();

    // Connect outbound to all CUs (retries forever on failure).
    await _cuClient.start();
  }

  // -- Load persisted state ----------------------------------------------------

  Future<void> _loadPersistedState() async {
    try {
      final allCounts = await database.getAllCuCounts();
      final totals = await database.getCandidateTotals();
      final allSerialVotes = await database.getAllSerialVotes();
      final cus = await database.getAllControlUnits();

      cuCounts.clear();
      cuStreamingVotes.clear();
      cuStreamingSerial.clear();
      serialVotes
        ..clear()
        ..addAll(allSerialVotes);
      for (final id in AppConfig.cuIds) {
        cuCounts[id] = Map<String, int>.from(allCounts[id] ?? {});
        cuCompleted[id] = cuCounts[id]!.isNotEmpty;
      }

      committedTotals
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
        ..addAll(allCandidates)
        ..sort(_compareCandidateNames);

      _recomputeTotals();

      // All CUs start as disconnected on load; live status comes from the client.
      for (final cu in cus) {
        if (cuConnected.containsKey(cu.cuId)) {
          cuConnected[cu.cuId] = false;
        }
        if (cuMeta.containsKey(cu.cuId) &&
            cuMeta[cu.cuId]!.isEmpty &&
            cu.cuSlNum.isNotEmpty) {
          cuMeta[cu.cuId] = ['SLNUM,${cu.cuSlNum}'];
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

  // -- Live line-level callbacks (streaming before END) ------------------------

  void _onMetaLine(String cuLabel, String line) {
    final list = cuMeta.putIfAbsent(cuLabel, () => []);
    if (line.startsWith('POLLRESULT')) {
      list
        ..clear()
        ..add(line);
      // Start of a new round for this CU: retain previous cumulative totals,
      // reset this CU's column values to 0, and mark stream in progress.
      cuCounts[cuLabel] = {
        for (final cand in candidateNames) cand: 0,
      };
      cuStreamingVotes[cuLabel] = {};
      cuStreamingSerial.remove(cuLabel);
      cuCurrentCandidate.remove(cuLabel);
      cuCompleted[cuLabel] = false;
      _recomputeTotals();
      if (!_updateController.isClosed) {
        _updateController.add(
          DataUpdate(type: UpdateType.countUpdate, cuId: cuLabel),
        );
      }
    } else {
      list.add(line);
      if (line.startsWith('SLNUM,')) {
        final slNum = line.substring('SLNUM,'.length).trim();
        if (slNum.isNotEmpty) {
          cuStreamingSerial[cuLabel] = slNum;
          _recomputeTotals();
        }
      }
    }
    _pushDisplayUpdate();
  }

  void _recomputeTotals() {
    candidateTotals.clear();
    for (final cand in candidateNames) {
      var total = committedTotals[cand] ?? 0;
      for (final entry in cuStreamingVotes.entries) {
        final cuLabel = entry.key;
        final streaming = entry.value;
        if (!streaming.containsKey(cand)) continue;
        final slNum = cuStreamingSerial[cuLabel];
        final oldForSerial =
            (slNum != null) ? (serialVotes[slNum]?[cand] ?? 0) : 0;
        total += (streaming[cand] ?? 0) - oldForSerial;
      }
      candidateTotals[cand] = total < 0 ? 0 : total;
    }
  }

  void _onCandidateLine(String cuLabel, String candName, int count) {
    cuCounts.putIfAbsent(cuLabel, () => {});
    cuCounts[cuLabel]![candName] = count;
    cuStreamingVotes.putIfAbsent(cuLabel, () => {});
    cuStreamingVotes[cuLabel]![candName] = count;
    cuCurrentCandidate[cuLabel] = {'name': candName, 'votes': count};
    cuCompleted[cuLabel] = false;

    if (!candidateNames.contains(candName)) {
      candidateNames.add(candName);
      candidateNames.sort(_compareCandidateNames);
    }

    _recomputeTotals();

    _pushDisplayUpdate();

    if (!_updateController.isClosed) {
      _updateController.add(
        DataUpdate(
          type: UpdateType.countUpdate,
          cuId: cuLabel,
          candidateName: candName,
          count: count,
        ),
      );
    }
  }

  // -- CU batch data callback (called from CuClientService) --------------------

  /// Called once per complete POLLRESULT block after it has been validated
  /// and committed/overridden in the database. Updates in-memory state and
  /// notifies UI + displays.
  Future<void> _onCuData(
    String cuLabel,
    CuPollResult result, [
    PollCommitResult? commitResult,
  ]) async {
    // Reset this CU's round map to 0 for known candidates, then apply new votes.
    final updatedCuMap = <String, int>{
      for (final cand in candidateNames) cand: 0,
    };

    final previousForSerial =
        commitResult?.previousVotes ?? serialVotes[result.slNum] ?? const {};

    var addedCandidate = false;
    for (final entry in result.candidateVotes.entries) {
      final candName = entry.key;
      final count = entry.value;

      updatedCuMap[candName] = count;

      // Track candidate in ordered list if newly seen.
      if (!candidateNames.contains(candName)) {
        candidateNames.add(candName);
        addedCandidate = true;
      }
    }
    cuCounts[cuLabel] = updatedCuMap;
    cuStreamingVotes.remove(cuLabel);
    cuStreamingSerial.remove(cuLabel);
    serialVotes[result.slNum] = Map<String, int>.from(result.candidateVotes);

    if (commitResult != null) {
      committedTotals
        ..clear()
        ..addAll(commitResult.updatedTotals);
      for (final candName in commitResult.updatedTotals.keys) {
        if (!candidateNames.contains(candName)) {
          candidateNames.add(candName);
          addedCandidate = true;
        }
      }
    } else {
      final allCands = <String>{
        ...previousForSerial.keys,
        ...result.candidateVotes.keys,
      };
      for (final candName in allCands) {
        final oldCount = previousForSerial[candName] ?? 0;
        final newCount = result.candidateVotes[candName] ?? 0;
        final next = (committedTotals[candName] ?? 0) + (newCount - oldCount);
        committedTotals[candName] = next < 0 ? 0 : next;
      }
    }

    if (addedCandidate) {
      candidateNames.sort(_compareCandidateNames);
    }

    _recomputeTotals();

    final grandTotal = candidateTotals.values.fold<int>(0, (a, b) => a + b);
    final actionTag = (commitResult?.wasOverride ?? false)
        ? 'override'
        : 'new';
    _log(
      DisplayLogLevel.data,
      '[STAGE 5: AGGREGATE] $cuLabel block processed ($actionTag, SLNUM=${result.slNum}): '
      '${result.totalPolled} votes polled. Recalculated Grand Total: $grandTotal votes '
      '(${candidateNames.length} candidates)',
    );

    cuCompleted[cuLabel] = true;
    cuCurrentCandidate.remove(cuLabel);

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

  /// Called when END arrives without a commit so streaming state is cleared.
  void _onBlockComplete(String cuLabel) {
    cuStreamingVotes.remove(cuLabel);
    cuStreamingSerial.remove(cuLabel);
    _recomputeTotals();
    cuCompleted[cuLabel] = true;
    cuCurrentCandidate.remove(cuLabel);
    _pushDisplayUpdate();

    if (!_updateController.isClosed) {
      _updateController.add(
        DataUpdate(type: UpdateType.countUpdate, cuId: cuLabel),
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
    final totalPolled = candidateTotals.values.fold<int>(0, (a, b) => a + b);

    _wsServer.pushUpdate(
      cumulative: Map.unmodifiable(candidateTotals),
      candidateNames: List.unmodifiable(candidateNames),
      cuData: {
        for (final entry in cuCounts.entries)
          entry.key: Map.unmodifiable(entry.value),
      },
      cuMeta: {
        for (final entry in cuMeta.entries)
          entry.key: List.unmodifiable(entry.value),
      },
      cuCurrentCandidate: {
        for (final entry in cuCurrentCandidate.entries)
          entry.key: Map.unmodifiable(entry.value),
      },
      cuCompleted: Map.unmodifiable(cuCompleted),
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
  Stream<DisplayLogEntry> get displayLogStream => _legacyLogService.logStream;

  /// Full log history (for initial render of the log panel).
  List<DisplayLogEntry> get displayLogHistory => _legacyLogService.logHistory;

  // -- Hard reset ---------------------------------------------------------------

  Future<void> hardReset() async {
    _log(
      DisplayLogLevel.warning,
      '[STAGE 5: HARD-RESET] Initiating full system hard reset — clearing DB and in-memory cache...',
    );

    await database.hardReset();
    _cuClient.clearDedupCache();

    cuCounts.clear();
    cuMeta.clear();
    cuCurrentCandidate.clear();
    cuCompleted.clear();
    committedTotals.clear();
    serialVotes.clear();
    cuStreamingSerial.clear();
    cuStreamingVotes.clear();
    candidateTotals.clear();
    candidateNames.clear();
    for (final id in AppConfig.cuIds) {
      cuCounts[id] = {};
      cuMeta[id] = [];
      cuCompleted[id] = false;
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

  // -- Candidate sorting helper -------------------------------------------------

  static int _compareCandidateNames(String a, String b) {
    final numA = _extractTrailingInt(a);
    final numB = _extractTrailingInt(b);
    if (numA != null && numB != null) {
      final cmp = numA.compareTo(numB);
      if (cmp != 0) return cmp;
    }
    return a.compareTo(b);
  }

  static int? _extractTrailingInt(String s) {
    final match = RegExp(r'(\d+)$').firstMatch(s.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  // -- Test hooks --------------------------------------------------------------

  @visibleForTesting
  Future<void> loadPersistedStateForTest() => _loadPersistedState();

  @visibleForTesting
  void handleMetaLineForTest(String cuLabel, String line) =>
      _onMetaLine(cuLabel, line);

  @visibleForTesting
  void handleCandidateLineForTest(String cuLabel, String candName, int count) =>
      _onCandidateLine(cuLabel, candName, count);

  @visibleForTesting
  Future<void> handleCuDataForTest(
    String cuLabel,
    CuPollResult result, [
    PollCommitResult? commitResult,
  ]) =>
      _onCuData(cuLabel, result, commitResult);

  @visibleForTesting
  void handleBlockCompleteForTest(String cuLabel) => _onBlockComplete(cuLabel);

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
