import 'dart:async';
import '../database/database.dart';
import '../services/cu_server_service.dart';
import '../services/display_server_service.dart';
import '../app_config.dart';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DataCoordinator
//
// Ties together the CU client, display client, and database.
// Acts as the single source of truth for in-memory state.
// All UI state reads from this coordinator.
//
// Connection flow:
//   1. start() is called when CountingScreen opens.
//   2. CuClientService dials each CU IP (from config) and sends "TEXT" trigger.
//   3. DisplayClientService dials each display IP and sends "START_DISPLAY".
//   4. Both services reconnect automatically on failure — the remote ends
//      (CUs and displays) simply listen/wait forever.
// ─────────────────────────────────────────────────────────────────────────────

class DataCoordinator {
  final AppDatabase database;
  late final CuClientService _cuClient;
  late final DisplayClientService _displayClient;

  // In-memory state — mirrors the database for fast UI reads.
  final Map<String, Map<String, int>> cuCounts = {};   // cuId -> {candidate -> count}
  final Map<String, int> candidateTotals = {};          // candidate -> total across all CUs
  final Map<String, bool> cuConnected = {};             // cuId -> connected?
  final List<String> candidateNames = [];               // ordered list of all known candidates

  // Broadcast stream — UI rebuilds on every event.
  final _updateController = StreamController<DataUpdate>.broadcast();
  Stream<DataUpdate> get updates => _updateController.stream;

  bool _started = false;

  DataCoordinator({required this.database}) {
    _cuClient = CuClientService(
      database: database,
      onData: _onCuData,
      onStatus: _onCuStatus,
    );
    _displayClient = DisplayClientService();

    // Initialize connectivity state for all CUs.
    for (final id in AppConfig.cuIds) {
      cuConnected[id] = false;
      cuCounts[id] = {};
    }
  }

  // -- Start -------------------------------------------------------------------

  Future<void> start() async {
    if (_started) return;
    _started = true;

    // Load persisted state from DB.
    await _loadPersistedState();

    // Connect outbound to all CUs and displays.
    // Each service will:
    //   - retry forever until it can connect
    //   - send the trigger immediately on connection
    await _cuClient.start();
    await _displayClient.start();

    // Push initial snapshot to any display that connects before data arrives.
    _displayClient.pushFullSnapshot(
      cuCounts: cuCounts,
      totals: candidateTotals,
      cuStatus: cuConnected,
    );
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

      candidateNames
        ..clear()
        ..addAll(totals.keys.toSet()
            .union(allCounts.values.expand((m) => m.keys).toSet()));

      for (final cu in cus) {
        cuConnected[cu.cuId] = false; // start disconnected; live status comes from client
      }
    } catch (e) {
      debugPrint('[Coordinator] Failed to load persisted state: $e');
    }
  }

  // -- CU data callback (called from CuClientService) --------------------------

  void _onCuData(
    String cuId,
    String candidateName,
    int count,
    String messageId,
  ) async {
    // Update in-memory state.
    if (!cuCounts.containsKey(cuId)) cuCounts[cuId] = {};
    cuCounts[cuId]![candidateName] = count;

    // Recompute total for this candidate across all CUs.
    final newTotal = cuCounts.values.fold<int>(
      0,
      (sum, m) => sum + (m[candidateName] ?? 0),
    );
    candidateTotals[candidateName] = newTotal;

    // Add candidate to ordered list if new.
    if (!candidateNames.contains(candidateName)) {
      candidateNames.add(candidateName);
    }

    // Push partial update to all connected displays.
    _displayClient.pushPartialUpdate(
      cuId: cuId,
      candidateName: candidateName,
      count: count,
      updatedTotals: Map.from(candidateTotals),
      updatedCuCounts: Map.from(cuCounts[cuId] ?? {}),
    );

    // Notify UI.
    if (!_updateController.isClosed) {
      _updateController.add(
        DataUpdate(
          type: UpdateType.countUpdate,
          cuId: cuId,
          candidateName: candidateName,
          count: count,
        ),
      );
    }
  }

  // -- CU status callback -------------------------------------------------------

  void _onCuStatus(String cuId, bool connected) {
    cuConnected[cuId] = connected;
    _displayClient.updateCuStatus(cuId, connected);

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

  // -- Public getters ----------------------------------------------------------

  int get connectedDisplayCount => _displayClient.connectedDisplayCount;
  int get connectedCuCount => _cuClient.connectedCuCount;

  Map<String, int> getCountsForCu(String cuId) => cuCounts[cuId] ?? {};

  int getTotalForCandidate(String candidateName) =>
      candidateTotals[candidateName] ?? 0;

  // -- Hard reset ---------------------------------------------------------------

  Future<void> hardReset() async {
    await database.hardReset();

    cuCounts.clear();
    candidateTotals.clear();
    candidateNames.clear();
    for (final id in AppConfig.cuIds) {
      cuCounts[id] = {};
      cuConnected[id] = false;
    }

    _displayClient.pushFullSnapshot(
      cuCounts: cuCounts,
      totals: candidateTotals,
      cuStatus: cuConnected,
    );

    if (!_updateController.isClosed) {
      _updateController.add(DataUpdate(type: UpdateType.hardReset));
    }
  }

  // -- Dispose -----------------------------------------------------------------

  Future<void> dispose() async {
    await _cuClient.stop();
    await _displayClient.stop();
    await _updateController.close();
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
