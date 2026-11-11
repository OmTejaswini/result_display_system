import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../display_web_config.dart';
import '../services/display_server_service.dart'; // for DisplayLogLevel / DisplayLogEntry

// ─────────────────────────────────────────────────────────────────────────────
// WebSocketDisplayServer
//
// Runs an HTTP + WebSocket server inside the existing Flutter Master process.
//
// Architecture:
//   - Listens on DisplayWebConfig.httpPort (default 8080).
//   - GET /display1          → serves display1 HTML page
//   - GET /display2          → serves display2 HTML page
//   - GET /ws/display1       → WebSocket upgrade (Display 1 channel)
//   - GET /ws/display2       → WebSocket upgrade (Display 2 channel)
//   - Any other path         → 404
//
// Data distribution:
//   Every call to pushUpdate() broadcasts to BOTH display channels.
//   Display 1 receives: cumulative (all 4 CUs) + per-CU data for CU1 & CU2.
//   Display 2 receives: cumulative (all 4 CUs) + per-CU data for CU3 & CU4.
//
// No vote counting is done here. This service is a pure broadcaster.
// ─────────────────────────────────────────────────────────────────────────────

class WebSocketDisplayServer {
  final int port;
  bool _running = false;
  HttpServer? _server;

  WebSocketDisplayServer({this.port = DisplayWebConfig.httpPort});

  int get boundPort => _server?.port ?? port;

  // Active WebSocket clients, keyed by display index (0 = display1, 1 = display2).
  final Map<int, List<WebSocket>> _clients = {0: [], 1: []};

  // Cached last-known state for snapshot-on-connect.
  Map<String, int> _cachedCumulative = {};
  List<String> _cachedCandidateNames = [];
  Map<String, Map<String, int>> _cachedCuData = {};
  Map<String, List<String>> _cachedCuMeta = {};
  Map<String, bool> _cachedCuStatus = {};
  int _cachedTotalPolled = 0;

  // ── Log system ───────────────────────────────────────────────────────────
  final List<DisplayLogEntry> logHistory = [];
  static const int _maxLogEntries = 500;
  final _logController = StreamController<DisplayLogEntry>.broadcast();
  Stream<DisplayLogEntry> get logStream => _logController.stream;

  // ── Connection counts ────────────────────────────────────────────────────
  int get display1ClientCount => _clients[0]!.length;
  int get display2ClientCount => _clients[1]!.length;
  int get totalClientCount =>
      _clients[0]!.length + _clients[1]!.length;

  // ── Start ────────────────────────────────────────────────────────────────

  Future<void> start() async {
    if (_running) return;
    _running = true;

    _log(
      DisplayLogLevel.info,
      '[WS-SERVER] Starting HTTP+WebSocket display server on '
      '${DisplayWebConfig.bindAddress}:$port',
    );

    try {
      _server = await HttpServer.bind(
        DisplayWebConfig.bindAddress == '0.0.0.0'
            ? InternetAddress.anyIPv4
            : InternetAddress(DisplayWebConfig.bindAddress),
        port,
        shared: false,
      );

      _log(
        DisplayLogLevel.success,
        '[WS-SERVER] ✓ Listening on port $boundPort',
        'Display 1: ${DisplayWebConfig.display1Url}\n'
        'Display 2: ${DisplayWebConfig.display2Url}',
      );

      _server!.listen(
        _handleRequest,
        onError: (e) {
          _log(DisplayLogLevel.error, '[WS-SERVER] Server socket error: $e');
        },
        cancelOnError: false,
      );
    } catch (e) {
      _running = false;
      _log(
        DisplayLogLevel.error,
        '[WS-SERVER] ✗ Failed to bind on port $port: $e',
        'Make sure port $port is not already in use.',
      );
      rethrow;
    }
  }

  // ── HTTP request router ───────────────────────────────────────────────────

  Future<void> _handleRequest(HttpRequest request) async {
    final path = request.uri.path;

    // WebSocket upgrade requests.
    if (WebSocketTransformer.isUpgradeRequest(request)) {
      if (path == DisplayWebConfig.wsDisplay1Route) {
        await _upgradeWebSocket(request, displayIndex: 0);
      } else if (path == DisplayWebConfig.wsDisplay2Route) {
        await _upgradeWebSocket(request, displayIndex: 1);
      } else {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('WebSocket route not found')
          ..close();
      }
      return;
    }

    // Regular HTTP requests.
    if (request.method == 'GET') {
      if (path == DisplayWebConfig.display1Route ||
          path == '${DisplayWebConfig.display1Route}/') {
        _serveHtml(request, _buildDisplayHtml(1));
      } else if (path == DisplayWebConfig.display2Route ||
          path == '${DisplayWebConfig.display2Route}/') {
        _serveHtml(request, _buildDisplayHtml(2));
      } else if (path == '/' || path.isEmpty) {
        // Root → redirect to display1 as a convenience.
        request.response
          ..statusCode = HttpStatus.movedPermanently
          ..headers.set(
            'Location',
            DisplayWebConfig.display1Route,
          )
          ..close();
      } else {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('Not found')
          ..close();
      }
    } else {
      request.response
        ..statusCode = HttpStatus.methodNotAllowed
        ..write('Method not allowed')
        ..close();
    }
  }

  // ── WebSocket upgrade ─────────────────────────────────────────────────────

  Future<void> _upgradeWebSocket(
    HttpRequest request, {
    required int displayIndex,
  }) async {
    try {
      final ws = await WebSocketTransformer.upgrade(request);

      // Add CORS-like header for browser compatibility if needed.
      if (_clients[displayIndex]!.length >=
          DisplayWebConfig.maxClientsPerDisplay) {
        await ws.close(1008, 'Max clients reached for this display');
        _log(
          DisplayLogLevel.warning,
          '[WS-SERVER] Display ${displayIndex + 1}: max client limit reached, '
          'connection rejected',
        );
        return;
      }

      _clients[displayIndex]!.add(ws);

      _log(
        DisplayLogLevel.success,
        '[WS-SERVER] ✓ Display ${displayIndex + 1} client connected '
        '(${_clients[displayIndex]!.length} total on this channel)',
        'Remote: ${request.connectionInfo?.remoteAddress.address ?? "unknown"}',
      );

      // Send current snapshot immediately so new client gets up-to-date data.
      _sendSnapshotToClient(ws, displayIndex);

      ws.listen(
        (message) {
          // Display clients are read-only; ignore any incoming messages.
        },
        onDone: () {
          _clients[displayIndex]!.remove(ws);
          _log(
            DisplayLogLevel.warning,
            '[WS-SERVER] Display ${displayIndex + 1} client disconnected '
            '(${_clients[displayIndex]!.length} remaining on this channel)',
          );
        },
        onError: (e) {
          _clients[displayIndex]!.remove(ws);
          _log(
            DisplayLogLevel.error,
            '[WS-SERVER] Display ${displayIndex + 1} client error: $e',
          );
        },
        cancelOnError: false,
      );
    } catch (e) {
      _log(
        DisplayLogLevel.error,
        '[WS-SERVER] Failed to upgrade WebSocket for display ${displayIndex + 1}: $e',
      );
    }
  }

  // ── Snapshot builder ──────────────────────────────────────────────────────

  /// Build the JSON payload for a given display index.
  /// Both displays receive full cumulative data; only the per-CU slice differs.
  String _buildSnapshotPayload(int displayIndex) {
    final assignedCUs = displayIndex == 0
        ? DisplayWebConfig.display1CUs
        : DisplayWebConfig.display2CUs;

    // Only include per-CU data for the CUs assigned to this display.
    final cuDataSlice = <String, Map<String, int>>{};
    final cuMetaSlice = <String, List<String>>{};
    for (final cuId in assignedCUs) {
      cuDataSlice[cuId] = _cachedCuData[cuId] ?? {};
      cuMetaSlice[cuId] = _cachedCuMeta[cuId] ?? [];
    }

    return jsonEncode({
      'type': 'SNAPSHOT',
      'cumulative': _cachedCumulative,
      'candidate_names': _cachedCandidateNames,
      'cu_data': cuDataSlice,
      'cu_meta': cuMetaSlice,
      'cu_status': _cachedCuStatus,
      'total_polled': _cachedTotalPolled,
      'assigned_cus': assignedCUs,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Send a snapshot to a single WebSocket client.
  void _sendSnapshotToClient(WebSocket ws, int displayIndex) {
    try {
      ws.add(_buildSnapshotPayload(displayIndex));
    } catch (e) {
      _log(
        DisplayLogLevel.error,
        '[WS-SERVER] Failed to send snapshot to display ${displayIndex + 1} client: $e',
      );
    }
  }

  // ── Public update API ─────────────────────────────────────────────────────

  /// Called by DataCoordinator after every vote update and after hard reset.
  /// Updates the internal cache and broadcasts to all connected clients.
  void pushUpdate({
    required Map<String, int> cumulative,
    required List<String> candidateNames,
    required Map<String, Map<String, int>> cuData,
    Map<String, List<String>> cuMeta = const {},
    required Map<String, bool> cuStatus,
    required int totalPolled,
  }) {
    // Update cache (always, regardless of whether clients are connected,
    // so reconnecting clients immediately receive fresh state).
    _cachedCumulative = Map.from(cumulative);
    _cachedCandidateNames = List.from(candidateNames);
    _cachedCuData = {
      for (final e in cuData.entries) e.key: Map.from(e.value),
    };
    _cachedCuMeta = {
      for (final e in cuMeta.entries) e.key: List.from(e.value),
    };
    _cachedCuStatus = Map.from(cuStatus);
    _cachedTotalPolled = totalPolled;

    _broadcastToAll();
  }

  /// Called when the Master performs a hard reset.
  /// Clears the cache and broadcasts a RESET message to all clients.
  void pushReset() {
    _cachedCumulative = {};
    _cachedCandidateNames = [];
    _cachedCuData = {};
    _cachedCuMeta = {};
    _cachedCuStatus = {};
    _cachedTotalPolled = 0;

    final payload = jsonEncode({
      'type': 'RESET',
      'ts': DateTime.now().millisecondsSinceEpoch,
    });

    _broadcastRaw(payload);

    _log(
      DisplayLogLevel.warning,
      '[WS-SERVER] Hard-reset broadcast sent to all display clients',
    );
  }

  /// Push a CU connection-status change to all clients (lightweight message).
  void pushCuStatus(String cuId, bool connected) {
    _cachedCuStatus[cuId] = connected;

    final payload = jsonEncode({
      'type': 'CU_STATUS',
      'cu_id': cuId,
      'connected': connected,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });

    _broadcastRaw(payload);
  }

  // ── Broadcast helpers ─────────────────────────────────────────────────────

  void _broadcastToAll() {
    int total = 0;
    for (final displayIndex in [0, 1]) {
      final clients = _clients[displayIndex]!;
      if (clients.isEmpty) continue;

      final payload = _buildSnapshotPayload(displayIndex);
      final dead = <WebSocket>[];
      for (final ws in clients) {
        try {
          ws.add(payload);
          total++;
        } catch (_) {
          dead.add(ws);
        }
      }
      for (final ws in dead) {
        clients.remove(ws);
      }
    }

    if (total > 0) {
      _log(
        DisplayLogLevel.data,
        '[WS-SERVER] Snapshot pushed to $total client(s) '
        '(D1: ${_clients[0]!.length}, D2: ${_clients[1]!.length})',
      );
    }
  }

  void _broadcastRaw(String payload) {
    for (final clients in _clients.values) {
      final dead = <WebSocket>[];
      for (final ws in clients) {
        try {
          ws.add(payload);
        } catch (_) {
          dead.add(ws);
        }
      }
      for (final ws in dead) {
        clients.remove(ws);
      }
    }
  }

  // ── HTML serving ──────────────────────────────────────────────────────────

  void _serveHtml(HttpRequest request, String html) {
    request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.html
      ..write(html)
      ..close();
  }

  /// Builds the complete standalone HTML page for a given display number.
  /// All CSS and JS are embedded — no external dependencies needed.
  String _buildDisplayHtml(int displayNumber) {
    final assignedCUs = displayNumber == 1
        ? DisplayWebConfig.display1CUs
        : DisplayWebConfig.display2CUs;

    final cuALabel = assignedCUs.isNotEmpty ? assignedCUs[0] : 'CU-A';
    final cuBLabel = assignedCUs.length > 1 ? assignedCUs[1] : 'CU-B';

    // The WebSocket URL is relative so it works on any host/IP.
    final wsRoute = displayNumber == 1
        ? DisplayWebConfig.wsDisplay1Route
        : DisplayWebConfig.wsDisplay2Route;

    return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Display $displayNumber — Election Result Display System</title>
  <style>
    /* ── Reset & base ─────────────────────────────────────────────────── */
    *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
    :root {
      --primary:       #1A1A42;
      --primary-light: #3D3D7A;
      --primary-dark:  #12122E;
      --white:         #FFFFFF;
      --bg:            #F8F9FC;
      --bg-card:       #FFFFFF;
      --bg-alt:        #F3F4F8;
      --text:          #0F0F24;
      --text-sec:      #3A3A5C;
      --text-muted:    #6E6E8A;
      --border:        #DCDCE8;
      --success:       #10B981;
      --error:         #EF4444;
      --warning:       #F59E0B;
      --header-light:  #EEF2FF;
      --cu-a:          ${displayNumber == 1 ? '#6366F1' : '#10B981'};
      --cu-b:          ${displayNumber == 1 ? '#0EA5E9' : '#F59E0B'};
    }
    html, body { height: 100%; font-family: 'Segoe UI', system-ui, sans-serif; }
    body {
      display: flex;
      flex-direction: column;
      background: var(--bg);
      color: var(--text);
      overflow: hidden;
      height: 100vh;
    }

    /* ── Header ──────────────────────────────────────────────────────── */
    .header {
      background: linear-gradient(135deg, var(--primary), var(--primary-dark));
      color: var(--white);
      padding: 10px 20px;
      display: flex;
      align-items: center;
      gap: 14px;
      flex-shrink: 0;
      min-height: 52px;
    }
    .header-title {
      font-size: 18px;
      font-weight: 800;
      letter-spacing: -0.3px;
    }
    .header-sub {
      font-size: 13px;
      opacity: 0.7;
      flex: 1;
    }
    .badge {
      padding: 3px 10px;
      border-radius: 20px;
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 0.5px;
      text-transform: uppercase;
    }
    .badge-green  { background: rgba(16,185,129,0.25); color: #6EE7B7; }
    .badge-red    { background: rgba(239, 68, 68,0.25); color: #FCA5A5; }
    .badge-yellow { background: rgba(245,158,11,0.25); color: #FCD34D; }
    .cu-dot {
      width: 10px; height: 10px; border-radius: 50%;
      display: inline-block;
      margin-right: 4px;
    }
    .cu-dot.on  { background: #10B981; box-shadow: 0 0 6px #10B981; }
    .cu-dot.off { background: #6E6E8A; }
    .ts { font-size: 11px; opacity: 0.6; white-space: nowrap; }

    /* ── Main layout ─────────────────────────────────────────────────── */
    .main {
      display: flex;
      flex: 1;
      overflow: hidden;
      gap: 0;
    }

    /* ── Left panel (cumulative, 50%) ────────────────────────────────── */
    .panel-left {
      width: 50%;
      display: flex;
      flex-direction: column;
      border-right: 2px solid var(--border);
      overflow: hidden;
    }

    /* ── Right panel (CU-A + CU-B, 50%) ─────────────────────────────── */
    .panel-right {
      width: 50%;
      display: flex;
      flex-direction: column;
      overflow: hidden;
    }

    .cu-panel {
      flex: 1;
      display: flex;
      flex-direction: column;
      overflow: hidden;
      border-bottom: 2px solid var(--border);
    }
    .cu-panel:last-child { border-bottom: none; }

    /* ── Panel header ────────────────────────────────────────────────── */
    .panel-header {
      padding: 8px 16px;
      display: flex;
      align-items: center;
      gap: 10px;
      flex-shrink: 0;
      border-bottom: 1px solid var(--border);
    }
    .panel-header.cumulative {
      background: linear-gradient(135deg, #EEF2FF, #E8F4FD);
    }
    .panel-header.cu-a-header { background: linear-gradient(135deg, #EEF2FF, #F5F3FF); }
    .panel-header.cu-b-header { background: linear-gradient(135deg, #E0F2FE, #EFF6FF); }
    .panel-title {
      font-size: 14px;
      font-weight: 700;
      color: var(--primary);
    }
    .panel-subtitle {
      font-size: 11px;
      color: var(--text-muted);
    }
    .panel-badge {
      margin-left: auto;
      padding: 2px 10px;
      border-radius: 12px;
      font-size: 11px;
      font-weight: 700;
    }
    .badge-indigo { background: #EEF2FF; color: #6366F1; }
    .badge-sky    { background: #E0F2FE; color: #0EA5E9; }
    .badge-green2 { background: #D1FAE5; color: #059669; }
    .badge-amber  { background: #FEF3C7; color: #D97706; }
    .badge-blue   { background: #DBEAFE; color: #2563EB; }

    /* ── Scrollable table area ───────────────────────────────────────── */
    .table-scroll {
      flex: 1;
      overflow-y: auto;
      padding: 4px 0;
    }
    .table-scroll::-webkit-scrollbar { width: 6px; }
    .table-scroll::-webkit-scrollbar-track { background: transparent; }
    .table-scroll::-webkit-scrollbar-thumb { background: var(--border); border-radius: 3px; }

    table {
      width: 100%;
      border-collapse: collapse;
      font-size: 13px;
    }
    thead th {
      position: sticky; top: 0;
      background: var(--bg-alt);
      padding: 6px 12px;
      text-align: left;
      font-size: 11px;
      font-weight: 700;
      color: var(--text-muted);
      text-transform: uppercase;
      letter-spacing: 0.5px;
      border-bottom: 1px solid var(--border);
      z-index: 1;
    }
    thead th.num { text-align: right; }
    tbody tr { border-bottom: 1px solid var(--border); transition: background 0.15s; }
    tbody tr:hover { background: var(--bg-alt); }
    tbody tr.even { background: var(--bg-alt); }
    tbody tr.flash { background: rgba(99,102,241,0.08); }
    td {
      padding: 6px 12px;
      color: var(--text);
      white-space: nowrap;
    }
    td.num  { text-align: right; font-variant-numeric: tabular-nums; }
    td.name { font-weight: 600; max-width: 180px; overflow: hidden; text-overflow: ellipsis; }
    td.rank { color: var(--text-muted); font-size: 11px; width: 30px; }
    .vote-cell { font-weight: 700; }
    .total-row td { font-weight: 800; border-top: 2px solid var(--border); background: var(--header-light); }

    /* ── CU live panel ───────────────────────────────────────────────── */
    .cu-live-content {
      flex: 1;
      display: flex;
      flex-direction: column;
      overflow: hidden;
    }
    .cu-predata {
      padding: 8px 16px;
      background: #FAFAFA;
      border-bottom: 1px solid var(--border);
      flex-shrink: 0;
    }
    .cu-predata-line {
      font-size: 11px;
      color: var(--text-muted);
      font-family: 'Cascadia Code', 'Consolas', monospace;
      line-height: 1.6;
    }
    .cu-predata-line.highlight { color: var(--primary); font-weight: 600; }

    /* ── Status / empty states ───────────────────────────────────────── */
    .empty-state {
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      height: 100%;
      gap: 8px;
      color: var(--text-muted);
    }
    .empty-icon { font-size: 32px; opacity: 0.5; }
    .empty-label { font-size: 13px; font-weight: 600; }
    .empty-sub { font-size: 11px; }

    /* ── Connection status bar (bottom) ──────────────────────────────── */
    .status-bar {
      height: 28px;
      background: var(--primary-dark);
      color: rgba(255,255,255,0.6);
      display: flex;
      align-items: center;
      padding: 0 16px;
      gap: 16px;
      font-size: 11px;
      flex-shrink: 0;
    }
    .status-bar .dot {
      width: 8px; height: 8px; border-radius: 50%; display: inline-block;
      margin-right: 5px;
    }
    .status-bar .dot.green { background: #10B981; }
    .status-bar .dot.red   { background: #EF4444; }
    .status-bar .dot.yellow { background: #F59E0B; animation: pulse 1.5s infinite; }

    @keyframes pulse { 0%,100%{opacity:1} 50%{opacity:0.4} }
    @keyframes flash-row { 0%{background:rgba(99,102,241,0.2)} 100%{background:transparent} }
    .flash-anim { animation: flash-row 0.8s ease-out forwards; }
  </style>
</head>
<body>

  <!-- ── Header ─────────────────────────────────────────────────────────── -->
  <div class="header">
    <span style="font-size:22px">🗳️</span>
    <div>
      <div class="header-title">Election Result Display — Display $displayNumber</div>
      <div class="header-sub">Central 4-CU Counting System</div>
    </div>
    <span class="badge badge-yellow" id="connBadge">CONNECTING…</span>
    <span style="display:flex;align-items:center;gap:6px;font-size:12px;">
      <span class="cu-dot" id="dot-CU1"></span>CU1
      <span class="cu-dot" id="dot-CU2"></span>CU2
      <span class="cu-dot" id="dot-CU3"></span>CU3
      <span class="cu-dot" id="dot-CU4"></span>CU4
    </span>
    <span class="ts" id="lastUpdate">No data</span>
  </div>

  <!-- ── Main content ───────────────────────────────────────────────────── -->
  <div class="main">

    <!-- ── Left: Cumulative (all 4 CUs) ─────────────────────────────────── -->
    <div class="panel-left">
      <div class="panel-header cumulative">
        <div>
          <div class="panel-title">📊 Cumulative Results — All 4 Control Units</div>
          <div class="panel-subtitle">CU1 + CU2 + CU3 + CU4 combined totals</div>
        </div>
        <span class="panel-badge badge-blue" id="totalPolledBadge">Total: 0</span>
      </div>
      <div class="table-scroll" id="cumulativeScroll">
        <div class="empty-state" id="cumulativeEmpty">
          <div class="empty-icon">📋</div>
          <div class="empty-label">Waiting for data</div>
          <div class="empty-sub">Cumulative results will appear here</div>
        </div>
        <table id="cumulativeTable" style="display:none">
          <thead>
            <tr>
              <th class="rank">#</th>
              <th>Candidate</th>
              <th class="num">Total Votes</th>
            </tr>
          </thead>
          <tbody id="cumulativeTbody"></tbody>
        </table>
      </div>
    </div>

    <!-- ── Right: CU-A and CU-B ──────────────────────────────────────────── -->
    <div class="panel-right">

      <!-- CU-A panel -->
      <div class="cu-panel">
        <div class="panel-header cu-a-header">
          <div>
            <div class="panel-title">📡 $cuALabel — Live Data</div>
            <div class="panel-subtitle">Individual CU results</div>
          </div>
          <span class="panel-badge badge-indigo" id="cuA-totalBadge">0 votes</span>
        </div>
        <div class="cu-live-content">
          <div class="cu-predata" id="cuA-predata" style="display:none"></div>
          <div class="table-scroll">
            <div class="empty-state" id="cuA-empty">
              <div class="empty-icon">📡</div>
              <div class="empty-label">$cuALabel not connected</div>
              <div class="empty-sub">Waiting for data from $cuALabel</div>
            </div>
            <table id="cuA-table" style="display:none">
              <thead>
                <tr>
                  <th class="rank">#</th>
                  <th>Candidate</th>
                  <th class="num">Votes</th>
                </tr>
              </thead>
              <tbody id="cuA-tbody"></tbody>
            </table>
          </div>
        </div>
      </div>

      <!-- CU-B panel -->
      <div class="cu-panel">
        <div class="panel-header cu-b-header">
          <div>
            <div class="panel-title">📡 $cuBLabel — Live Data</div>
            <div class="panel-subtitle">Individual CU results</div>
          </div>
          <span class="panel-badge badge-sky" id="cuB-totalBadge">0 votes</span>
        </div>
        <div class="cu-live-content">
          <div class="cu-predata" id="cuB-predata" style="display:none"></div>
          <div class="table-scroll">
            <div class="empty-state" id="cuB-empty">
              <div class="empty-icon">📡</div>
              <div class="empty-label">$cuBLabel not connected</div>
              <div class="empty-sub">Waiting for data from $cuBLabel</div>
            </div>
            <table id="cuB-table" style="display:none">
              <thead>
                <tr>
                  <th class="rank">#</th>
                  <th>Candidate</th>
                  <th class="num">Votes</th>
                </tr>
              </thead>
              <tbody id="cuB-tbody"></tbody>
            </table>
          </div>
        </div>
      </div>

    </div><!-- end panel-right -->

  </div><!-- end main -->

  <!-- ── Status bar ─────────────────────────────────────────────────────── -->
  <div class="status-bar">
    <span><span class="dot yellow" id="wsDot"></span>WebSocket</span>
    <span id="wsStatus">Connecting…</span>
    <span style="margin-left:auto">Display $displayNumber | Port ${DisplayWebConfig.httpPort} | CUs: $cuALabel + $cuBLabel</span>
  </div>

<script>
(function() {
  'use strict';

  // ── Configuration ──────────────────────────────────────────────────────
  const WS_ROUTE = '$wsRoute';
  const CU_A = '$cuALabel';
  const CU_B = '$cuBLabel';
  const RECONNECT_DELAY_MS = 3000;
  const DISPLAY_NUM = $displayNumber;

  // ── State ──────────────────────────────────────────────────────────────
  let ws = null;
  let reconnectTimer = null;
  let lastSnapshot = null;

  // ── WebSocket connection ───────────────────────────────────────────────
  function connect() {
    const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
    const url = proto + '//' + location.host + WS_ROUTE;

    setStatus('connecting');
    ws = new WebSocket(url);

    ws.onopen = function() {
      setStatus('connected');
      clearTimeout(reconnectTimer);
    };

    ws.onmessage = function(evt) {
      try {
        const msg = JSON.parse(evt.data);
        handleMessage(msg);
      } catch(e) {
        console.error('Parse error:', e, evt.data);
      }
    };

    ws.onclose = function() {
      setStatus('disconnected');
      scheduleReconnect();
    };

    ws.onerror = function(err) {
      console.error('WebSocket error:', err);
      setStatus('disconnected');
    };
  }

  function scheduleReconnect() {
    clearTimeout(reconnectTimer);
    reconnectTimer = setTimeout(connect, RECONNECT_DELAY_MS);
  }

  // ── Message handler ────────────────────────────────────────────────────
  function handleMessage(msg) {
    if (msg.type === 'SNAPSHOT') {
      lastSnapshot = msg;
      renderSnapshot(msg);
    } else if (msg.type === 'RESET') {
      clearAll();
    } else if (msg.type === 'CU_STATUS') {
      updateCuDot(msg.cu_id, msg.connected);
    }
  }

  // ── Render full snapshot ───────────────────────────────────────────────
  function renderSnapshot(msg) {
    const candidateNames = msg.candidate_names || [];
    const cumulative     = msg.cumulative || {};
    const cuData         = msg.cu_data || {};
    const cuMeta         = msg.cu_meta || {};
    const cuStatus       = msg.cu_status || {};
    const totalPolled    = msg.total_polled || 0;

    // Update CU status dots.
    Object.entries(cuStatus).forEach(([id, connected]) => updateCuDot(id, connected));

    // Update total polled badge.
    document.getElementById('totalPolledBadge').textContent = 'Total: ' + totalPolled.toLocaleString();

    // Render cumulative table.
    renderCumulativeTable(candidateNames, cumulative);

    // Render CU-A panel.
    renderCuPanel('cuA', CU_A, cuData[CU_A] || {}, candidateNames, cuStatus[CU_A], cuMeta[CU_A] || []);

    // Render CU-B panel.
    renderCuPanel('cuB', CU_B, cuData[CU_B] || {}, candidateNames, cuStatus[CU_B], cuMeta[CU_B] || []);

    // Update last-update timestamp.
    const now = new Date(msg.ts || Date.now());
    document.getElementById('lastUpdate').textContent =
      'Updated: ' + now.toLocaleTimeString();
  }

  function renderCumulativeTable(candidateNames, cumulative) {
    const tbody = document.getElementById('cumulativeTbody');
    const table = document.getElementById('cumulativeTable');
    const empty = document.getElementById('cumulativeEmpty');

    if (!candidateNames || candidateNames.length === 0) {
      table.style.display = 'none';
      empty.style.display = 'flex';
      return;
    }

    empty.style.display = 'none';
    table.style.display = '';

    const grandTotal = candidateNames.reduce((s, n) => s + (cumulative[n] || 0), 0);
    let html = '';
    candidateNames.forEach((name, i) => {
      const votes = cumulative[name] || 0;
      const even  = i % 2 === 1 ? 'even' : '';
      html += '<tr class="' + even + '">'
        + '<td class="rank">' + (i + 1) + '</td>'
        + '<td class="name vote-cell">' + escHtml(name) + '</td>'
        + '<td class="num vote-cell">' + votes.toLocaleString() + '</td>'
        + '</tr>';
    });
    // Grand total row.
    html += '<tr class="total-row">'
      + '<td></td>'
      + '<td class="name">GRAND TOTAL</td>'
      + '<td class="num">' + grandTotal.toLocaleString() + '</td>'
      + '</tr>';
    tbody.innerHTML = html;
  }

  function renderCuPanel(prefix, cuId, votes, candidateNames, isConnected, metaLines) {
    const tbody   = document.getElementById(prefix + '-tbody');
    const table   = document.getElementById(prefix + '-table');
    const empty   = document.getElementById(prefix + '-empty');
    const badge   = document.getElementById(prefix + '-totalBadge');
    const predata = document.getElementById(prefix + '-predata');

    if (predata) {
      if (metaLines && metaLines.length > 0) {
        predata.style.display = 'block';
        predata.innerHTML = metaLines.map(function(line, idx) {
          const cls = idx === 0 || line.startsWith('SLNUM') || line.startsWith('TOTALPOLLED')
            ? 'cu-predata-line highlight'
            : 'cu-predata-line';
          return '<div class="' + cls + '">' + escHtml(line) + '</div>';
        }).join('');
      } else {
        predata.style.display = 'none';
        predata.innerHTML = '';
      }
    }

    const voteKeys = Object.keys(votes);
    const hasData = candidateNames && candidateNames.length > 0 && voteKeys.length > 0;

    // Update connection state in empty label.
    if (empty) {
      const lbl = empty.querySelector('.empty-label');
      const sub = empty.querySelector('.empty-sub');
      if (isConnected) {
        if (lbl) lbl.textContent = cuId + ' connected';
        if (sub) sub.textContent = (metaLines && metaLines.length > 0)
          ? 'Receiving header metadata — waiting for candidate votes'
          : (hasData ? 'Displaying data' : 'Waiting for first result block');
      } else {
        if (lbl) lbl.textContent = cuId + ' not connected';
        if (sub) sub.textContent = 'Waiting for connection from ' + cuId;
      }
    }

    if (!hasData) {
      if (table) table.style.display = 'none';
      if (empty) empty.style.display = 'flex';
      if (badge) badge.textContent = '0 votes';
      return;
    }

    if (empty) empty.style.display = 'none';
    if (table) table.style.display = '';

    let cuTotal = 0;
    let html = '';
    if (candidateNames && candidateNames.length > 0) {
      candidateNames.forEach((name, i) => {
        const hasVal = Object.prototype.hasOwnProperty.call(votes, name);
        const v = hasVal ? (votes[name] || 0) : 0;
        cuTotal += v;
        const even = i % 2 === 1 ? 'even' : '';
        html += '<tr class="' + even + '">'
          + '<td class="rank">' + (i + 1) + '</td>'
          + '<td class="name">' + escHtml(name) + '</td>'
          + '<td class="num vote-cell">' + (hasVal ? v.toLocaleString() : '—') + '</td>'
          + '</tr>';
      });
    }
    if (tbody) tbody.innerHTML = html;
    if (badge) badge.textContent = cuTotal.toLocaleString() + ' votes';
  }

  // ── CU dot helpers ─────────────────────────────────────────────────────
  function updateCuDot(cuId, connected) {
    const dot = document.getElementById('dot-' + cuId);
    if (!dot) return;
    dot.className = 'cu-dot ' + (connected ? 'on' : 'off');
  }

  // ── Status helpers ─────────────────────────────────────────────────────
  function setStatus(state) {
    const badge  = document.getElementById('connBadge');
    const dot    = document.getElementById('wsDot');
    const status = document.getElementById('wsStatus');
    if (state === 'connected') {
      badge.className  = 'badge badge-green';
      badge.textContent = 'LIVE';
      dot.className    = 'dot green';
      status.textContent = 'Connected to master';
    } else if (state === 'connecting') {
      badge.className  = 'badge badge-yellow';
      badge.textContent = 'CONNECTING…';
      dot.className    = 'dot yellow';
      status.textContent = 'Connecting…';
    } else {
      badge.className  = 'badge badge-red';
      badge.textContent = 'OFFLINE';
      dot.className    = 'dot red';
      status.textContent = 'Disconnected — retrying in 3s';
    }
  }

  // ── Clear all state on hard reset ──────────────────────────────────────
  function clearAll() {
    ['cumulativeTbody', 'cuA-tbody', 'cuB-tbody'].forEach(id => {
      const el = document.getElementById(id);
      if (el) el.innerHTML = '';
    });
    ['cuA-predata', 'cuB-predata'].forEach(id => {
      const el = document.getElementById(id);
      if (el) { el.innerHTML = ''; el.style.display = 'none'; }
    });
    ['cumulativeTable', 'cuA-table', 'cuB-table'].forEach(id => {
      const el = document.getElementById(id);
      if (el) el.style.display = 'none';
    });
    ['cumulativeEmpty', 'cuA-empty', 'cuB-empty'].forEach(id => {
      const el = document.getElementById(id);
      if (el) el.style.display = 'flex';
    });
    document.getElementById('totalPolledBadge').textContent = 'Total: 0';
    document.getElementById('lastUpdate').textContent = 'Hard reset';
    lastSnapshot = null;
  }

  // ── Utility ────────────────────────────────────────────────────────────
  function escHtml(str) {
    return String(str)
      .replace(/&/g,'&amp;')
      .replace(/</g,'&lt;')
      .replace(/>/g,'&gt;')
      .replace(/"/g,'&quot;');
  }

  // ── Boot ───────────────────────────────────────────────────────────────
  connect();
})();
</script>
</body>
</html>''';
  }

  // ── Log helpers ───────────────────────────────────────────────────────────

  void log(DisplayLogLevel level, String message, [String? detail]) {
    _log(level, message, detail);
  }

  void _log(DisplayLogLevel level, String message, [String? detail]) {
    final entry = DisplayLogEntry(level: level, message: message, detail: detail);
    logHistory.add(entry);
    if (logHistory.length > _maxLogEntries) {
      logHistory.removeAt(0);
    }
    if (!_logController.isClosed) {
      _logController.add(entry);
    }
    debugPrint('[WsDisplayServer] [${entry.levelTag}] $message');
    if (detail != null) debugPrint('  → $detail');
  }

  // ── Stop ─────────────────────────────────────────────────────────────────

  Future<void> stop() async {
    _running = false;

    // Close all WebSocket connections gracefully.
    for (final clients in _clients.values) {
      for (final ws in clients) {
        try {
          await ws.close(1001, 'Server shutting down');
        } catch (_) {}
      }
      clients.clear();
    }

    try {
      await _server?.close(force: true);
    } catch (_) {}
    _server = null;

    if (!_logController.isClosed) {
      await _logController.close();
    }

    _log(DisplayLogLevel.info, '[WS-SERVER] Server stopped');
  }
}

