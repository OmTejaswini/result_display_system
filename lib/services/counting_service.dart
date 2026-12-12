import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum CountDataType { serialNumber, vote, end }

class CountDataEvent {
  final String ip;
  final CountDataType type;
  final String key;
  final int value;

  const CountDataEvent({
    required this.ip,
    required this.type,
    required this.key,
    this.value = 0,
  });

  @override
  String toString() {
    return 'CountDataEvent($ip, $type, key=$key, value=$value)';
  }
}

class CountingService {
  CountingService._internal();

  static final CountingService instance = CountingService._internal();

  factory CountingService() => instance;

  static const String _controlUnitIp = '127.0.0.1';
  static const int _controlUnitPort = 65432;

  Socket? _socket;
  bool _isConnected = false;

  final StringBuffer _lineBuffer = StringBuffer();

  final Map<String, int> _latestResults = {};

  final StreamController<List<String>> _connectionController =
      StreamController<List<String>>.broadcast();

  Stream<List<String>> get connectionStream => _connectionController.stream;

  final StreamController<CountDataEvent> _dataController =
      StreamController<CountDataEvent>.broadcast();

  Stream<CountDataEvent> get dataStream => _dataController.stream;

  final StreamController<Map<String, Map<String, int>>> _resultsController =
      StreamController<Map<String, Map<String, int>>>.broadcast();

  Stream<Map<String, Map<String, int>>> get controlUnitResultsStream =>
      _resultsController.stream;

  bool get isConnected => _isConnected;

  List<String> getConnectedUnits() {
    if (_isConnected) {
      return [_controlUnitIp];
    }

    return [];
  }

  Map<String, Map<String, int>> getCurrentResults() {
    return {_controlUnitIp: Map<String, int>.from(_latestResults)};
  }

  Map<String, int>? getControlUnitResult(String ip) {
    if (ip != _controlUnitIp) {
      return null;
    }

    return Map<String, int>.from(_latestResults);
  }

  Future<void> connectToControlUnit() async {
    if (_isConnected) {
      return;
    }

    try {
      debugPrint(
        '[CountingService] Connecting to CU '
        '$_controlUnitIp:$_controlUnitPort',
      );

      _socket = await Socket.connect(_controlUnitIp, _controlUnitPort);

      _isConnected = true;

      debugPrint(
        '[CountingService] Connected to CU '
        '$_controlUnitIp:$_controlUnitPort',
      );

      _connectionController.add([_controlUnitIp]);

      // _socket!.listen(
      //   (data) {
      //     _handleRawData(data);
      //   },
      //   onError: (error) {
      //     debugPrint('[CountingService] Socket error: $error');

      //     _handleDisconnect();
      //   },
      //   onDone: () {
      //     debugPrint('[CountingService] CU disconnected');

      //     _handleDisconnect();
      //   },
      //   cancelOnError: false,
      // );
      // await sendTextTrigger();
      _socket!.listen(
        (data) {
          _handleRawData(data);
        },
        onError: (error) {
          debugPrint('[CountingService] Socket error: $error');
          _handleDisconnect();
        },
        onDone: () {
          debugPrint('[CountingService] CU disconnected');
          _handleDisconnect();
        },
        cancelOnError: false,
      );

      // Trigger CU after connection is established
      debugPrint('[CountingService] Sending TEXT trigger to CU');
      await sendTextTrigger();
    } catch (e) {
      debugPrint('[CountingService] Failed to connect to CU: $e');

      _isConnected = false;
      _socket = null;

      rethrow;
    }
  }

  Future<void> sendTextTrigger() async {
    if (!_isConnected || _socket == null) {
      debugPrint('[CountingService] Cannot send TEXT - CU not connected');

      return;
    }

    try {
      _socket!.write('TEXT\n');
      await _socket!.flush();

      debugPrint('[CountingService] TEXT trigger sent to CU');
    } catch (e) {
      debugPrint('[CountingService] Failed to send TEXT: $e');
    }
  }

  void _handleRawData(List<int> data) {
    final text = utf8.decode(data);

    _lineBuffer.write(text);

    final buffer = _lineBuffer.toString();
    final lines = buffer.split('\n');

    _lineBuffer.clear();

    if (lines.isNotEmpty) {
      _lineBuffer.write(lines.last);
    }

    for (int i = 0; i < lines.length - 1; i++) {
      final line = lines[i].trim();

      if (line.isEmpty) {
        continue;
      }

      _parseLine(line);
    }
  }

  void _parseLine(String line) {
    debugPrint('[CountingService] CU: $line');

    if (line == 'END') {
      _dataController.add(
        const CountDataEvent(
          ip: _controlUnitIp,
          type: CountDataType.end,
          key: '',
        ),
      );

      return;
    }

    if (line.startsWith('SLNUM')) {
      final parts = line.split(',');

      if (parts.length >= 2) {
        _dataController.add(
          CountDataEvent(
            ip: _controlUnitIp,
            type: CountDataType.serialNumber,
            key: parts[1].trim(),
          ),
        );
      }

      return;
    }

    final parts = line.split(',');

    if (parts.length >= 2) {
      final candidateName = parts[0].trim();

      String voteText = parts[1].trim();

      voteText = voteText.replaceFirst(RegExp(r'^VOTES-'), '');

      final votes = int.tryParse(voteText);

      if (votes != null) {
        _latestResults[candidateName] = votes;

        _dataController.add(
          CountDataEvent(
            ip: _controlUnitIp,
            type: CountDataType.vote,
            key: candidateName,
            value: votes,
          ),
        );

        _resultsController.add({
          _controlUnitIp: Map<String, int>.from(_latestResults),
        });
      }
    }
  }

  void _handleDisconnect() {
    _isConnected = false;
    _socket = null;

    _connectionController.add([]);
  }

  Future<void> disconnect() async {
    try {
      await _socket?.close();
    } catch (_) {}

    _socket = null;
    _isConnected = false;

    _connectionController.add([]);
  }

  void resetInMemoryState() {
    _latestResults.clear();
    _lineBuffer.clear();
  }

  Future<void> dispose() async {
    await disconnect();

    await _connectionController.close();
    await _dataController.close();
    await _resultsController.close();
  }
}
