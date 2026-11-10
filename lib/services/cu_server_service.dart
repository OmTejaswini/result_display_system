import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../app_config.dart';
import '../database/database.dart';
import 'cu_message_parser.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CU Client Service
//
// Architecture (MASTER → CU):
//   The MASTER is the initiator. Each CU (Raspberry Pi) listens forever on
//   AppConfig.cuListenPort. On start(), the master connects to every CU IP
//   defined in AppConfig.cuIps, retrying indefinitely until successful.
//
//   On connect, the master immediately sends AppConfig.cuTriggerMessage ('TEXT')
//   to signal the CU to start sending poll results.
//
// Protocol (plain-text, newline-delimited):
//
//   Master → CU (trigger on connect):
//     TEXT\n
//
//   CU → Master (incoming POLLRESULT block, ends with 'END'):
//     POLLRESULT,PDT27-07-2S PST11-17-15,
//     PET11-17-40
//     SLNUM,BCUEI41061
//     CANDIDATES,16
//     TOTALPOLLED,VOTES-2
//     CAND-1,VOTES-0
//     CAND-2,VOTES-0
//     ...
//     CAND-16,VOTES-1
//     END
//
// The CU hardware does NOT expect JSON ACK/NACK responses.
// ─────────────────────────────────────────────────────────────────────────────

/// Called when a complete, new (non-duplicate) POLLRESULT block has been
/// received, parsed, and successfully committed to the database.
///
/// [cuLabel] : AppConfig label for the connection (e.g. 'CU1').
/// [result]  : Parsed poll result containing SLNUM, votes, etc.
typedef CuBatchDataCallback =
    void Function(String cuLabel, CuPollResult result);

typedef CuStatusCallback = void Function(String cuId, bool connected);

class CuClientService {
  final AppDatabase _database;
  final CuBatchDataCallback onData;
  final CuStatusCallback onStatus;

  bool _running = false;

  // Active outbound sockets keyed by cuLabel (e.g. 'CU1').
  final Map<String, Socket> _sockets = {};

  // Reconnect timers keyed by cuLabel.
  final Map<String, Timer> _reconnectTimers = {};

  // Per-CU raw byte accumulation buffers (tail of last incomplete line).
  final Map<String, String> _lineBuffers = {};

  // Per-CU POLLRESULT block accumulators.
  // Starts accumulating on 'POLLRESULT' line, finalised on 'END' line.
  final Map<String, StringBuffer> _blockBuffers = {};

  // Dedup cache: dedupKeys seen in-memory to fast-reject before DB check.
  final Set<String> _seenDedupKeys = {};

  // Notify listeners of any state change (for UI rebuild).
  final _stateController = StreamController<void>.broadcast();
  Stream<void> get stateStream => _stateController.stream;

  CuClientService({
    required AppDatabase database,
    required this.onData,
    required this.onStatus,
  }) : _database = database;

  // -- Start: connect to all CUs ------------------------------------------------

  Future<void> start() async {
    if (_running) return;
    _running = true;

    for (int i = 0; i < AppConfig.cuIds.length; i++) {
      final cuLabel = AppConfig.cuIds[i];
      final ip = AppConfig.cuIps[i];
      _connectToCu(cuLabel, ip);
    }
  }

  // -- Trigger all connected CUs -------------------------------------------------

  /// Sends the trigger message to ALL currently connected CUs.
  void triggerAllCus() {
    for (final entry in _sockets.entries) {
      _sendTrigger(entry.value, entry.key);
    }
  }

  // -- Outbound connection loop for one CU --------------------------------------

  void _connectToCu(String cuLabel, String ip) {
    if (!_running) return;

    debugPrint(
      '[CUClient] Connecting to $cuLabel @ $ip:${AppConfig.cuListenPort}...',
    );
    Socket.connect(
          ip,
          AppConfig.cuListenPort,
          timeout: const Duration(seconds: 5),
        )
        .then((socket) {
          if (!_running) {
            socket.destroy();
            return;
          }
          debugPrint(
            '[CUClient] Connected to $cuLabel @ $ip:${AppConfig.cuListenPort}',
          );
          _sockets[cuLabel] = socket;

          // Initialise per-CU buffers.
          _lineBuffers[cuLabel] = '';
          _blockBuffers[cuLabel] = StringBuffer();

          // Update DB and notify UI.
          _database.markCuConnected(cuLabel, ip: ip);
          onStatus(cuLabel, true);
          _stateController.add(null);

          // Send 'TEXT' trigger so the CU starts sending poll results.
          _sendTrigger(socket, cuLabel);

          // Listen for incoming data from this CU.
          socket.listen(
            (bytes) => _onBytes(cuLabel, bytes),
            onError: (e) {
              debugPrint('[CUClient] Socket error with $cuLabel: $e');
              _handleDisconnect(cuLabel, socket, ip);
            },
            onDone: () {
              debugPrint('[CUClient] Connection to $cuLabel closed');
              _handleDisconnect(cuLabel, socket, ip);
            },
            cancelOnError: false,
          );
        })
        .catchError((e) {
          debugPrint('[CUClient] Failed to connect to $cuLabel @ $ip: $e');
          _scheduleReconnect(cuLabel, ip);
        });
  }

  // -- Raw byte → line processing -----------------------------------------------

  void _onBytes(String cuLabel, List<int> bytes) {
    // Append decoded bytes to the per-CU line buffer.
    _lineBuffers[cuLabel] =
        (_lineBuffers[cuLabel] ?? '') + String.fromCharCodes(bytes);

    // Split on newlines; keep the incomplete tail.
    final buf = _lineBuffers[cuLabel]!;
    final parts = buf.split('\n');
    _lineBuffers[cuLabel] = parts
        .removeLast(); // last element is incomplete tail

    for (final raw in parts) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      _processLine(cuLabel, line);
    }
  }

  // -- Line-level state machine -------------------------------------------------

  void _processLine(String cuLabel, String line) {
    if (line.startsWith('POLLRESULT')) {
      // New block starts — reset the block buffer and start fresh.
      _blockBuffers[cuLabel] = StringBuffer();
      _blockBuffers[cuLabel]!.writeln(line);
    } else if (line == 'END') {
      // Block complete — finalise and process.
      final blockBuf = _blockBuffers[cuLabel];
      if (blockBuf != null && blockBuf.isNotEmpty) {
        blockBuf.writeln('END');
        _handleCompleteBlock(cuLabel, blockBuf.toString());
      }
      // Reset for next block.
      _blockBuffers[cuLabel] = StringBuffer();
    } else {
      // Mid-block line — append to accumulator if a block is open.
      final blockBuf = _blockBuffers[cuLabel];
      if (blockBuf != null && blockBuf.isNotEmpty) {
        blockBuf.writeln(line);
      }
    }
  }

  // -- Complete block handler ---------------------------------------------------

  Future<void> _handleCompleteBlock(String cuLabel, String block) async {
    debugPrint('[CUClient] [$cuLabel] Complete block received');

    final result = CuMessageParser.parse(block);
    if (result == null) {
      debugPrint('[CUClient] [$cuLabel] Failed to parse block — discarding');
      return;
    }

    debugPrint(
      '[CUClient] [$cuLabel] SLNUM=${result.slNum} '
      'totalPolled=${result.totalPolled} '
      'candidates=${result.candidateVotes.length}',
    );

    // Fast in-memory dedup check.
    if (_seenDedupKeys.contains(result.dedupKey)) {
      debugPrint(
        '[CUClient] [$cuLabel] Duplicate block '
        '(SLNUM: ${result.slNum}) — skipping',
      );
      return;
    }

    // Refresh CU connection record with the physical SLNUM.
    await _database.markCuConnected(cuLabel, slNum: result.slNum);

    try {
      // Commit the full block atomically to the database.
      final isNew = await _database.processFullPollResult(
        cuLabel: cuLabel,
        slNum: result.slNum,
        dedupKey: result.dedupKey,
        candidateVotes: result.candidateVotes,
        totalPolled: result.totalPolled,
        receivedAt: DateTime.now(),
      );

      if (isNew) {
        _addToDedup(result.dedupKey);
        // Notify coordinator — data is now in DB and in-memory update follows.
        onData(cuLabel, result);
        _stateController.add(null);
        debugPrint(
          '[CUClient] [$cuLabel] Processed and saved '
          '${result.candidateVotes.length} candidates',
        );
      } else {
        // DB dedup caught it (restart scenario).
        _addToDedup(result.dedupKey);
        debugPrint('[CUClient] [$cuLabel] DB deduplicated block — skipping');
      }
    } catch (e) {
      debugPrint('[CUClient] [$cuLabel] DB error processing block: $e');
    }
  }

  // -- Send trigger message ------------------------------------------------------

  void _sendTrigger(Socket socket, String cuLabel) {
    try {
      socket.write('${AppConfig.cuTriggerMessage}\n');
      debugPrint(
        '[CUClient] Sent trigger "${AppConfig.cuTriggerMessage}" to $cuLabel',
      );
    } catch (e) {
      debugPrint('[CUClient] Failed to send trigger to $cuLabel: $e');
    }
  }

  // -- Disconnect handler -------------------------------------------------------

  void _handleDisconnect(String cuLabel, Socket socket, String ip) async {
    if (_sockets[cuLabel] == socket) {
      _sockets.remove(cuLabel);
      _lineBuffers.remove(cuLabel);
      _blockBuffers.remove(cuLabel);
      await _database.markCuDisconnected(cuLabel);
      onStatus(cuLabel, false);
      _stateController.add(null);
    }
    try {
      socket.destroy();
    } catch (_) {}

    // Re-attempt connection after delay.
    _scheduleReconnect(cuLabel, ip);
  }

  // -- Reconnect scheduling -----------------------------------------------------

  void _scheduleReconnect(String cuLabel, String ip) {
    if (!_running) return;
    _reconnectTimers[cuLabel]?.cancel();
    _reconnectTimers[cuLabel] = Timer(
      Duration(milliseconds: AppConfig.reconnectDelayMs),
      () {
        _reconnectTimers.remove(cuLabel);
        _connectToCu(cuLabel, ip);
      },
    );
  }

  // -- Dedup cache management ---------------------------------------------------

  void _addToDedup(String key) {
    _seenDedupKeys.add(key);
    if (_seenDedupKeys.length > AppConfig.dedupCacheSize) {
      _seenDedupKeys.remove(_seenDedupKeys.first);
    }
  }

  // -- Status queries -----------------------------------------------------------

  bool isCuConnected(String cuId) => _sockets.containsKey(cuId);

  int get connectedCuCount => _sockets.length;

  // -- Shutdown -----------------------------------------------------------------

  Future<void> stop() async {
    _running = false;
    for (final t in _reconnectTimers.values) {
      t.cancel();
    }
    _reconnectTimers.clear();
    for (final s in _sockets.values) {
      try {
        s.destroy();
      } catch (_) {}
    }
    _sockets.clear();
    _lineBuffers.clear();
    _blockBuffers.clear();
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }
}
