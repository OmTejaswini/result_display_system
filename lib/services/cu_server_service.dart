import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../app_config.dart';
import '../database/database.dart';
import 'cu_message_parser.dart';
import 'display_server_service.dart';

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

typedef CuCandidateLineCallback =
    void Function(String cuLabel, String candidateName, int votes);

typedef CuMetaLineCallback = void Function(String cuLabel, String line);

typedef CuBlockCompleteCallback = void Function(String cuLabel);

typedef CuStatusCallback = void Function(String cuId, bool connected);

typedef CuLogCallback =
    void Function(DisplayLogLevel level, String message, [String? detail]);

class CuClientService {
  final AppDatabase _database;
  final CuBatchDataCallback onData;
  final CuCandidateLineCallback? onCandidateUpdate;
  final CuMetaLineCallback? onMetaLine;
  final CuBlockCompleteCallback? onBlockComplete;
  final CuStatusCallback onStatus;
  final CuLogCallback? onLog;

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
    this.onCandidateUpdate,
    this.onMetaLine,
    this.onBlockComplete,
    this.onLog,
  }) : _database = database;

  void _log(DisplayLogLevel level, String message, [String? detail]) {
    debugPrint('[CUClient] [${level.name.toUpperCase()}] $message');
    if (detail != null) debugPrint('  → $detail');
    onLog?.call(level, message, detail);
  }

  // -- Start: connect to all CUs ------------------------------------------------

  Future<void> start() async {
    if (_running) return;
    _running = true;

    _log(
      DisplayLogLevel.info,
      '[STAGE 2: CU-START] Starting connections to ${AppConfig.cuIds.length} Control Units...',
      'Target IPs: ${AppConfig.cuIps.join(", ")} | Port: ${AppConfig.cuListenPort}',
    );

    for (int i = 0; i < AppConfig.cuIds.length; i++) {
      final cuLabel = AppConfig.cuIds[i];
      final ip = AppConfig.cuIps[i];
      _connectToCu(cuLabel, ip);
    }
  }

  // -- Trigger all connected CUs -------------------------------------------------

  /// Sends the trigger message to ALL currently connected CUs.
  void triggerAllCus() {
    _log(
      DisplayLogLevel.info,
      '[STAGE 2: CU-TRIGGER] Triggering all ${_sockets.length} connected CUs...',
    );
    for (final entry in _sockets.entries) {
      _sendTrigger(entry.value, entry.key);
    }
  }

  // -- Outbound connection loop for one CU --------------------------------------

  void _connectToCu(String cuLabel, String ip) {
    if (!_running) return;

    _log(
      DisplayLogLevel.info,
      '[STAGE 2: CU-CONNECT] Dialing $cuLabel @ $ip:${AppConfig.cuListenPort}...',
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
          _log(
            DisplayLogLevel.success,
            '[STAGE 2: CU-CONNECT] ✓ Connected to $cuLabel @ $ip:${AppConfig.cuListenPort}',
            'Connection established. Sending trigger "${AppConfig.cuTriggerMessage}" to start poll transmission...',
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
              _log(
                DisplayLogLevel.error,
                '[STAGE 2: CU-SOCKET] Socket error with $cuLabel ($ip): $e',
              );
              _handleDisconnect(cuLabel, socket, ip);
            },
            onDone: () {
              _log(
                DisplayLogLevel.warning,
                '[STAGE 2: CU-SOCKET] Connection to $cuLabel closed by remote ($ip)',
              );
              _handleDisconnect(cuLabel, socket, ip);
            },
            cancelOnError: false,
          );
        })
        .catchError((e) {
          _log(
            DisplayLogLevel.warning,
            '[STAGE 2: CU-CONNECT] ⚠ Cannot connect to $cuLabel @ $ip:${AppConfig.cuListenPort}',
            'Waiting for $cuLabel to come online. Will retry in ${AppConfig.reconnectDelayMs}ms...',
          );
          _scheduleReconnect(cuLabel, ip);
        });
  }

  // -- Raw byte → line processing -----------------------------------------------

  void _onBytes(String cuLabel, List<int> bytes) {
    _log(
      DisplayLogLevel.data,
      '[STAGE 3: CU-RECV] ← Incoming raw stream from $cuLabel: received ${bytes.length} bytes',
    );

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
      onMetaLine?.call(cuLabel, line);
    } else if (CuMessageParser.isEndLine(line)) {
      // Block complete — finalise and process.
      final blockBuf = _blockBuffers[cuLabel];
      if (blockBuf != null && blockBuf.isNotEmpty) {
        blockBuf.writeln(line);
        _handleCompleteBlock(cuLabel, blockBuf.toString());
      }
      // Reset for next block.
      _blockBuffers[cuLabel] = StringBuffer();
    } else {
      // Mid-block line — append to accumulator if a block is open.
      final blockBuf = _blockBuffers[cuLabel];
      if (blockBuf != null && blockBuf.isNotEmpty) {
        blockBuf.writeln(line);
        final candEntry = CuMessageParser.parseCandidateLine(line);
        if (candEntry != null) {
          onCandidateUpdate?.call(cuLabel, candEntry.key, candEntry.value);
        } else {
          onMetaLine?.call(cuLabel, line);
        }
      }
    }
  }

  // -- Complete block handler ---------------------------------------------------

  Future<void> _handleCompleteBlock(String cuLabel, String block) async {
    final result = CuMessageParser.parse(block);
    if (result == null) {
      _log(
        DisplayLogLevel.error,
        '[STAGE 3: CU-PARSE] ✗ Failed to parse POLLRESULT block from $cuLabel — discarding',
        block.length > 100 ? '${block.substring(0, 100)}...' : block,
      );
      return;
    }

    _log(
      DisplayLogLevel.success,
      '[STAGE 3: CU-PARSE] ← Complete block parsed from $cuLabel: SLNUM=${result.slNum}, '
      'totalPolled=${result.totalPolled}, candidates=${result.candidateVotes.length}',
    );

    // Fast in-memory dedup check.
    if (_seenDedupKeys.contains(result.dedupKey)) {
      _log(
        DisplayLogLevel.info,
        '[STAGE 4: DB-DEDUP] Duplicate block from $cuLabel (SLNUM: ${result.slNum}) skipped by in-memory cache',
      );
      onBlockComplete?.call(cuLabel);
      return;
    }

    // Refresh CU connection record with the physical SLNUM.
    await _database.markCuConnected(cuLabel, slNum: result.slNum);

    try {
      _log(
        DisplayLogLevel.info,
        '[STAGE 4: DB-COMMIT] Committing vote block for $cuLabel to SQLite database...',
        'SLNUM: ${result.slNum} | Total: ${result.totalPolled} votes across ${result.candidateVotes.length} candidates',
      );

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
        _log(
          DisplayLogLevel.success,
          '[STAGE 4: DB-COMMIT] ✓ Committed to SQLite: ${result.candidateVotes.length} candidates for $cuLabel (isNew: true)',
        );
        // Notify coordinator — data is now in DB and in-memory update follows.
        onData(cuLabel, result);
        _stateController.add(null);
      } else {
        // DB dedup caught it (restart scenario).
        _addToDedup(result.dedupKey);
        _log(
          DisplayLogLevel.info,
          '[STAGE 4: DB-DEDUP] SQLite database deduplicated block for $cuLabel (SLNUM: ${result.slNum}) — skipping',
        );
        onBlockComplete?.call(cuLabel);
      }
    } catch (e) {
      _log(
        DisplayLogLevel.error,
        '[STAGE 4: DB-COMMIT] ✗ SQLite database error processing block for $cuLabel: $e',
      );
    }
  }

  // -- Send trigger message ------------------------------------------------------

  void _sendTrigger(Socket socket, String cuLabel) {
    try {
      socket.write('${AppConfig.cuTriggerMessage}\n');
      _log(
        DisplayLogLevel.info,
        '[STAGE 2: CU-TRIGGER] → Sent trigger "${AppConfig.cuTriggerMessage}" to $cuLabel',
        'Instructing $cuLabel to transmit poll results block.',
      );
    } catch (e) {
      _log(
        DisplayLogLevel.error,
        '[STAGE 2: CU-TRIGGER] ✗ Failed to send trigger to $cuLabel: $e',
      );
    }
  }

  // -- Disconnect handler -------------------------------------------------------

  void _handleDisconnect(String cuLabel, Socket socket, String ip) async {
    if (_sockets[cuLabel] == socket) {
      final tail = _lineBuffers[cuLabel]?.trim() ?? '';
      if (tail.isNotEmpty && CuMessageParser.isEndLine(tail)) {
        _processLine(cuLabel, tail);
      }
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

    _log(
      DisplayLogLevel.warning,
      '[STAGE 2: CU-DISCONNECT] $cuLabel disconnected ($ip). Scheduling reconnect in ${AppConfig.reconnectDelayMs}ms...',
    );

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

  void clearDedupCache() {
    _seenDedupKeys.clear();
  }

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
