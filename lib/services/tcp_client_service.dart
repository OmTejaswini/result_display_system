import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

class TcpClientService {
  final String ipAddress;
  final int port;
  Socket? _socket;
  StreamController<Map<String, dynamic>>? _dataController;
  bool _isConnected = false;

  TcpClientService({
    required this.ipAddress,
    required this.port,
  });

  Stream<Map<String, dynamic>> get dataStream {
    _dataController ??= StreamController<Map<String, dynamic>>.broadcast();
    return _dataController!.stream;
  }

  bool get isConnected => _isConnected;

  Future<void> connect() async {
    if (_isConnected) return;

    try {
      _socket = await Socket.connect(ipAddress, port);
      _isConnected = true;
      
      _socket!.listen(
        (data) {
          try {
            final message = utf8.decode(data);
            final lines = message.split('\n');
            
            for (final line in lines) {
              if (line.trim().isEmpty) continue;
              
              try {
                final jsonData = json.decode(line.trim());
                _dataController?.add(jsonData);
              } catch (e) {
                debugPrint('Error parsing JSON from $ipAddress:$port - $e');
              }
            }
          } catch (e) {
            debugPrint('Error decoding data from $ipAddress:$port - $e');
          }
        },
        onError: (error) {
          debugPrint('Socket error on $ipAddress:$port - $error');
          _isConnected = false;
        },
        onDone: () {
          debugPrint('Socket closed on $ipAddress:$port');
          _isConnected = false;
        },
      );
      
      debugPrint('Connected to $ipAddress:$port');
    } catch (e) {
      debugPrint('Failed to connect to $ipAddress:$port - $e');
      _isConnected = false;
      rethrow;
    }
  }

  Future<void> disconnect() async {
    if (_socket != null) {
      await _socket!.close();
      _socket = null;
    }
    _isConnected = false;
    await _dataController?.close();
    _dataController = null;
  }

  void dispose() {
    disconnect();
  }
}