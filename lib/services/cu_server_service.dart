import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../app_config.dart';
import '../database/database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CU Client Service
//
// Architecture (MASTER → CU):
//   The MASTER is the initiator. Each CU (Raspberry Pi) listens forever on
//   AppConfig.cuListenPort. On start(), the master connects to every CU IP
//   defined in AppConfig.cuIps, retrying indefinitely until successful.
//
//   Once connected, the master immediately sends the trigger message
//   AppConfig.cuTriggerMessage ("TEXT") so the CU knows to start counting.
//
//   Incoming data from CUs (newline-delimited JSON) is processed here.
//
// Message protocol (JSON over TCP, newline-delimited):
//
//  CU → Master (incoming):
//  { "msg_id": "<uuid>", "cu_id": "CU1", "type": "COUNT_UPDATE",
//    "candidate": "CandidateName", "count": 42, "ts": 1700000000000 }
//
//  { "msg_id": "<uuid>", "cu_id": "CU1", "type": "PING", "ts": ... }
//
//  { "msg_id": "<uuid>", "cu_id": "CU1", "type": "BATCH",
//    "candidates": [{"name":"A","count":10},{"name":"B","count":20}], "ts": ... }
//
//  Master → CU (outgoing, after connect):
//  TEXT\n                              <- trigger to start counting
//  { "msg_id": "<uuid>", "status": "ACK" }\n
//  { "msg_id": "<uuid>", "status": "DUP" }\n
//  { "msg_id": "<uuid>", "status": "ERR", "reason": "..." }\n
// ─────────────────────────────────────────────────────────────────────────────

typedef CuDataCallback = void Function(
  String cuId,
  String candidateName,
  int count,
  String messageId,
);

typedef CuStatusCallback = void Function(String cuId, bool connected);

class CuClientService {
  final AppDatabase _database;
  final CuDataCallback onData;
  final CuStatusCallback onStatus;

  bool _running = false;

  // Active outbound sockets keyed by cuId.
  final Map<String, Socket> _sockets = {};

  // Reconnect timers keyed by cuId.
  final Map<String, Timer> _reconnectTimers = {};

  // Dedup cache: messageIds seen in-memory to fast-reject before DB check.
  final Set<String> _seenMessageIds = {};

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
      final cuId = AppConfig.cuIds[i];
      final ip = AppConfig.cuIps[i];
      _connectToCu(cuId, ip);
    }
  }

  // -- Trigger all connected CUs -------------------------------------------------

  /// Sends the trigger message (AppConfig.cuTriggerMessage) to ALL connected CUs.
  void triggerAllCus() {
    for (final entry in _sockets.entries) {
      _sendTrigger(entry.value, entry.key);
    }
  }

  // -- Outbound connection loop for one CU --------------------------------------

  void _connectToCu(String cuId, String ip) {
    if (!_running) return;

    debugPrint('[CUClient] Connecting to $cuId @ $ip:${AppConfig.cuListenPort}...');
    Socket.connect(
      ip,
      AppConfig.cuListenPort,
      timeout: const Duration(seconds: 5),
    ).then((socket) {
      if (!_running) {
        socket.destroy();
        return;
      }
      debugPrint('[CUClient] Connected to $cuId @ $ip:${AppConfig.cuListenPort}');
      _sockets[cuId] = socket;

      // Update DB and notify UI.
      _database.markCuConnected(cuId, ip: ip);
      onStatus(cuId, true);
      _stateController.add(null);

      // Send the trigger immediately on connect.
      _sendTrigger(socket, cuId);

      // Listen for incoming data from this CU.
      String buffer = '';
      socket.listen(
        (bytes) {
          buffer += utf8.decode(bytes, allowMalformed: true);
          final lines = buffer.split('\n');
          buffer = lines.removeLast(); // keep incomplete tail

          for (final raw in lines) {
            final line = raw.trim();
            if (line.isEmpty) continue;
            _processMessage(socket, line, cuId, ip);
          }
        },
        onError: (e) {
          debugPrint('[CUClient] Socket error with $cuId: $e');
          _handleDisconnect(cuId, socket, ip);
        },
        onDone: () {
          debugPrint('[CUClient] Connection to $cuId closed');
          _handleDisconnect(cuId, socket, ip);
        },
        cancelOnError: false,
      );
    }).catchError((e) {
      debugPrint('[CUClient] Failed to connect to $cuId @ $ip: $e');
      _scheduleReconnect(cuId, ip);
    });
  }

  // -- Send trigger message ------------------------------------------------------

  void _sendTrigger(Socket socket, String cuId) {
    try {
      socket.write('${AppConfig.cuTriggerMessage}\n');
      debugPrint('[CUClient] Sent trigger "${AppConfig.cuTriggerMessage}" to $cuId');
    } catch (e) {
      debugPrint('[CUClient] Failed to send trigger to $cuId: $e');
    }
  }

  // -- Process a single incoming JSON message from a CU -------------------------

  void _processMessage(
    Socket socket,
    String line,
    String cuId,
    String ip,
  ) async {
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(line) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[CUClient] Bad JSON from $cuId: $line');
      _sendResponse(socket, {'status': 'ERR', 'reason': 'invalid_json'});
      return;
    }

    final msgId = (msg['msg_id'] ?? '').toString();
    final type = (msg['type'] ?? '').toString().toUpperCase();

    if (msgId.isEmpty) {
      _sendResponse(socket, {
        'msg_id': msgId,
        'status': 'ERR',
        'reason': 'missing_msg_id',
      });
      return;
    }

    // Refresh connection record in DB on any message.
    await _database.markCuConnected(cuId, ip: ip);

    // Fast dedup check (in-memory).
    if (_seenMessageIds.contains(msgId)) {
      _sendResponse(socket, {'msg_id': msgId, 'status': 'DUP'});
      return;
    }

    switch (type) {
      case 'PING':
        _sendResponse(socket, {'msg_id': msgId, 'status': 'ACK'});
        _stateController.add(null);
        break;

      case 'COUNT_UPDATE':
        await _handleCountUpdate(socket, msg, msgId, cuId);
        break;

      case 'BATCH':
        await _handleBatch(socket, msg, msgId, cuId);
        break;

      default:
        _sendResponse(socket, {
          'msg_id': msgId,
          'status': 'ERR',
          'reason': 'unknown_type',
        });
    }
  }

  // -- Handle COUNT_UPDATE -------------------------------------------------------

  Future<void> _handleCountUpdate(
    Socket socket,
    Map<String, dynamic> msg,
    String msgId,
    String cuId,
  ) async {
    final candidate = (msg['candidate'] ?? '').toString().trim();
    final count = _parseInt(msg['count']);

    if (candidate.isEmpty) {
      _sendResponse(socket, {
        'msg_id': msgId,
        'status': 'ERR',
        'reason': 'missing_candidate',
      });
      return;
    }

    try {
      final isNew = await _database.processCandidateCountMessage(
        messageId: msgId,
        cuId: cuId,
        candidateName: candidate,
        voteCount: count,
        receivedAt: DateTime.now(),
      );

      _addToDedup(msgId);

      if (isNew) {
        onData(cuId, candidate, count, msgId);
        _sendResponse(socket, {'msg_id': msgId, 'status': 'ACK'});
      } else {
        _sendResponse(socket, {'msg_id': msgId, 'status': 'DUP'});
      }
      _stateController.add(null);
    } catch (e) {
      debugPrint('[CUClient] DB error for $msgId: $e');
      _sendResponse(socket, {
        'msg_id': msgId,
        'status': 'ERR',
        'reason': e.toString(),
      });
    }
  }

  // -- Handle BATCH -------------------------------------------------------------

  Future<void> _handleBatch(
    Socket socket,
    Map<String, dynamic> msg,
    String msgId,
    String cuId,
  ) async {
    final candidates = msg['candidates'];
    if (candidates is! List) {
      _sendResponse(socket, {
        'msg_id': msgId,
        'status': 'ERR',
        'reason': 'invalid_batch',
      });
      return;
    }

    // Check dedup at batch level.
    if (_seenMessageIds.contains(msgId)) {
      _sendResponse(socket, {'msg_id': msgId, 'status': 'DUP'});
      return;
    }

    try {
      for (final item in candidates) {
        if (item is! Map<String, dynamic>) continue;
        final name = (item['name'] ?? '').toString().trim();
        final count = _parseInt(item['count']);
        if (name.isEmpty) continue;

        final subMsgId = '${msgId}_$name';
        await _database.processCandidateCountMessage(
          messageId: subMsgId,
          cuId: cuId,
          candidateName: name,
          voteCount: count,
          receivedAt: DateTime.now(),
        );
        onData(cuId, name, count, subMsgId);
      }

      _addToDedup(msgId);
      _sendResponse(socket, {'msg_id': msgId, 'status': 'ACK'});
      _stateController.add(null);
    } catch (e) {
      debugPrint('[CUClient] Batch DB error for $msgId: $e');
      _sendResponse(socket, {
        'msg_id': msgId,
        'status': 'ERR',
        'reason': e.toString(),
      });
    }
  }

  // -- Disconnect handler -------------------------------------------------------

  void _handleDisconnect(String cuId, Socket socket, String ip) async {
    if (_sockets[cuId] == socket) {
      _sockets.remove(cuId);
      await _database.markCuDisconnected(cuId);
      onStatus(cuId, false);
      _stateController.add(null);
    }
    try {
      socket.destroy();
    } catch (_) {}

    // Re-attempt connection after delay.
    _scheduleReconnect(cuId, ip);
  }

  // -- Reconnect scheduling -----------------------------------------------------

  void _scheduleReconnect(String cuId, String ip) {
    if (!_running) return;
    _reconnectTimers[cuId]?.cancel();
    _reconnectTimers[cuId] = Timer(
      Duration(milliseconds: AppConfig.reconnectDelayMs),
      () {
        _reconnectTimers.remove(cuId);
        _connectToCu(cuId, ip);
      },
    );
  }

  // -- Utilities ----------------------------------------------------------------

  void _sendResponse(Socket socket, Map<String, dynamic> response) {
    try {
      socket.write(jsonEncode(response) + '\n');
    } catch (e) {
      debugPrint('[CUClient] Failed to send response: $e');
    }
  }

  void _addToDedup(String msgId) {
    _seenMessageIds.add(msgId);
    if (_seenMessageIds.length > AppConfig.dedupCacheSize) {
      _seenMessageIds.remove(_seenMessageIds.first);
    }
  }

  int _parseInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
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
    await _stateController.close();
  }
}
