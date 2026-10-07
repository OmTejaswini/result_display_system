import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import '../app_config.dart';
import '../database/database.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class _LiveItem {
  final String primary; // big top text
  final String? secondary; // optional sub-text (votes)
  const _LiveItem(this.primary, [this.secondary]);
}

class CountingScreen extends StatefulWidget {
  const CountingScreen({super.key});

  @override
  State<CountingScreen> createState() => _CountingScreenState();
}

class _CountingScreenState extends State<CountingScreen> {
  final AppDatabase _database = AppDatabase();

  // ── CU TCP socket ─────────────────────────────────────────────────────────
  Socket? _cuSocket;
  StreamSubscription<Uint8List>? _cuSocketSub;
  String _receiveBuffer = '';

  // ── CU connection / identity ──────────────────────────────────────────────
  String? _cuId; // Currently receiving CU serial/id
  String? _cuIp;
  bool _cuConnected = false;

  // ── CU reconnect tracking: cuSerialId -> whether it is currently receiving ─
  final Map<String, bool> _cuReceiving = {};

  // ── Current CU info (received with SLNUM and pre-data lines) ─────────────
  String? _currentCuSerial;
  DateTime? _currentCuConnectedAt;
  String? _currentCuPollDate; // from POLLDATE line if present
  String? _currentCuConstituency; // from CONST/AC line if present
  String? _currentCuBoothNo; // from BOOTH line if present
  bool _currentCuDataComplete = false; // true after END received
  bool _waitingForNextCu = false;
  bool _requestingNextCu = false;

  // ── Live display data ─────────────────────────────────────────────────────
  // Left panel: all candidates received from the current CU, in the exact
  // order in which the CU sent them.
  final Map<String, int> _currentCuLiveVotes = {};
  final List<String> _candidateNames = [];
  final Map<String, int> _cumulativeData = {};

  // Right panel: only the candidate currently being received.
  String? _currentCandidateName;
  int? _currentCandidateVotes;

  final List<String> _currentCuPreDataLines = [];
  int _currentCuCandidatesCount = 0;
  int _currentCuTotalPolledVotes = 0;
  bool _currentCuTotalPolledCounted = false;
  int _totalPolledVotes = 0;

  // ── Right-panel live item queue ───────────────────────────────────────────
  final Queue<_LiveItem> _liveDisplayQueue = Queue();
  _LiveItem? _currentLiveItem;
  Timer? _liveDisplayTimer;

  // Keep socket lines strictly ordered so DB writes/cumulative reads cannot race.
  Future<void> _lineProcessing = Future<void>.value();

  // ── Auto-scroll ───────────────────────────────────────────────────────────
  DateTime? _lastDataReceivedTime;

  // ── Header ────────────────────────────────────────────────────────────────
  String _acAsNumber = AppConfig.defaultAcNumber;
  String _pcNumber = AppConfig.defaultPcNumber;

  // ── Round state (kept for DB compatibility) ───────────────────────────────
  int _pendingRound = 0;
  int _receivingRound = 0;

  // ── Theme (unchanged) ─────────────────────────────────────────────────────
  static const Color _primary = Color(0xFF1A1A42);
  static const Color _primaryLight = Color(0xFF3D3D7A);
  static const Color _primaryDark = Color(0xFF12122E);
  static const Color _primarySoft = Color(0xFFE8E8F0);
  static const Color _primarySofter = Color(0xFFF5F5F9);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _bgPrimary = Color(0xFFF8F9FC);
  static const Color _bgCard = Color(0xFFFFFFFF);
  static const Color _bgCardAlt = Color(0xFFF3F4F8);
  static const Color _textPrimary = Color(0xFF0F0F24);
  static const Color _textSecondary = Color(0xFF3A3A5C);
  static const Color _textMuted = Color(0xFF6E6E8A);
  static const Color _border = Color(0xFFDCDCE8);
  static const Color _success = Color(0xFF10B981);
  static const Color _error = Color(0xFFEF4444);
  static const Color _headerLight = Color(0xFFEEF2FF);

  // ═══════════════════════════════════════════════════════════════════════════
  // Lifecycle
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();
    // Restore the cumulative table before opening the CU socket so the table
    // is already populated when live data starts arriving.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadPersistedState();
      if (mounted) {
        await _connectToCu();
      }
    });
  }

  Future<void> _loadPersistedState() async {
    try {
      final state = await _database.getOrCreateAppState();
      final highestStored = await _database.getHighestStoredRound();
      final pending = state.pendingRound.clamp(0, highestStored).toInt();
      if (!mounted) return;
      // Restore the cumulative table immediately when the screen opens.
      // The current-CU column is intentionally initialized to zero because
      // no new CU data has been received in this session yet.
      Map<String, int> cumulative = {};
      try {
        cumulative = await _database.getCumulativeResults();
      } catch (e) {
        debugPrint('Initial cumulative load error: $e');
      }

      if (!mounted) return;
      setState(() {
        _pendingRound = pending;
        _receivingRound = pending + 1;
        _cumulativeData
          ..clear()
          ..addAll(cumulative);

        // Restore the candidate list so the table is visible immediately.
        // Map insertion order is retained; live CU data can extend it later
        // in the exact order received.
        _candidateNames
          ..clear()
          ..addAll(cumulative.keys);

        for (final candidate in _candidateNames) {
          _currentCuLiveVotes[candidate] = 0;
        }
      });
    } catch (e) {
      debugPrint('State load error: $e');
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CU TCP Connection
  // ═══════════════════════════════════════════════════════════════════════════

  Future<bool> _connectToCu() async {
    if (_cuSocket != null && _cuConnected) return true;
    try {
      await _disconnectFromCu(updateUi: false);
      debugPrint(
        '[CS] Connecting to CU ${AppConfig.cuHost}:${AppConfig.cuPort}...',
      );
      final socket = await Socket.connect(
        AppConfig.cuHost,
        AppConfig.cuPort,
        timeout: Duration(seconds: AppConfig.cuConnectTimeoutSeconds),
      );
      _cuSocket = socket;
      _cuIp = AppConfig.cuHost;
      _cuConnected = true;
      if (mounted) setState(() {});
      _cuSocketSub = socket.listen(
        _handleCuBytes,
        onError: (error) {
          debugPrint('[CS] CU socket error: $error');
          _disconnectFromCu();
        },
        onDone: () {
          debugPrint('[CS] CU disconnected.');
          _disconnectFromCu();
        },
        cancelOnError: false,
      );
      debugPrint(
        '[CS] Connected to CU ${AppConfig.cuHost}:${AppConfig.cuPort}',
      );
      try {
        debugPrint('[CS] Sending TEXT trigger to CU...');
        socket.write('TEXT\n');
        await socket.flush();
        debugPrint('[CS] TEXT trigger sent to CU.');
      } catch (e) {
        debugPrint('[CS] Failed to send TEXT trigger: $e');
      }
      return true;
    } catch (e) {
      debugPrint('[CS] CU connection failed: $e');
      _cuSocket = null;
      _cuConnected = false;
      if (mounted) setState(() {});
      return false;
    }
  }

  Future<void> _disconnectFromCu({bool updateUi = true}) async {
    await _cuSocketSub?.cancel();
    _cuSocketSub = null;
    try {
      await _cuSocket?.close();
    } catch (_) {}
    _cuSocket = null;
    _cuConnected = false;
    if (updateUi && mounted) setState(() {});
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CU data parsing
  // ═══════════════════════════════════════════════════════════════════════════

  void _handleCuBytes(Uint8List bytes) {
    _receiveBuffer += String.fromCharCodes(bytes);
    final lines = _receiveBuffer.split('\n');
    _receiveBuffer = lines.removeLast();
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      _lineProcessing = _lineProcessing.then<void>((_) => _handleCuLine(line));
    }
  }

  Future<void> _handleCuLine(String line) async {
    debugPrint('[CS] CU -> $line');
    final receivedAt = DateTime.now();
    final parts = line.split(',');
    final wsParts = line.split(RegExp(r'\s+'));

    // ── END ──────────────────────────────────────────────────────────────────
    if (line.toUpperCase().startsWith('END')) {
      if (_receivingRound <= 0) return;

      if (_receivingRound > _pendingRound) {
        final newPending = _receivingRound;

        if (mounted) {
          setState(() {
            _pendingRound = newPending;
            _currentCuDataComplete = true;
            _waitingForNextCu = true;
            _requestingNextCu = false;
          });
        }

        try {
          await _database.updateAppState(
            pendingRound: newPending,
            displayedRound: newPending,
          );
        } catch (e) {
          debugPrint('DB state update error: $e');
        }

        debugPrint('Round $newPending received and displayed live.');
      }

      _receivingRound = _pendingRound + 1;
      // Mark the CU as having cleanly finished.
      if (_cuId != null) _cuReceiving.remove(_cuId);
      return;
    }

    final upperLine = line.toUpperCase();
    if (upperLine.startsWith('POLLRESULT,') ||
        upperLine.startsWith('PST') ||
        upperLine.startsWith('PET') ||
        upperLine.startsWith('CANDIDATES,') ||
        upperLine.startsWith('TOTALPOLLED,')) {
      if (upperLine.startsWith('CANDIDATES,')) {
        final count = int.tryParse(parts.length > 1 ? parts[1].trim() : '');
        if (count != null) _currentCuCandidatesCount = count;
      }
      if (upperLine.startsWith('TOTALPOLLED,')) {
        final rawVotes = parts.length > 1 ? parts[1].trim() : '';
        final parsedVotes = int.tryParse(
          rawVotes.replaceFirst(RegExp(r'^VOTES-', caseSensitive: false), ''),
        );
        if (parsedVotes != null) {
          _currentCuTotalPolledVotes = parsedVotes;
          if (!_currentCuTotalPolledCounted) {
            _totalPolledVotes += parsedVotes;
            _currentCuTotalPolledCounted = true;
          }
        }
      }
      if (mounted) {
        setState(() => _currentCuPreDataLines.add(line));
        _enqueueLiveItem(line);
      }
      return;
    }

    String type = '';
    String key = '';
    int votes = 0;

    if (parts.length >= 2) {
      type = parts[0].trim().toUpperCase();
      key = parts[1].trim();

      if (type.startsWith('CAND-')) {
        key = type; // Keep full CAND-XX key
        if (parts.length >= 3) {
          votes = int.tryParse(parts[2].trim()) ?? 0;
        } else {
          final vm = RegExp(
            r'^VOTES-(\d+)$',
            caseSensitive: false,
          ).firstMatch(parts[1].trim());
          votes = vm == null ? 0 : int.parse(vm.group(1)!);
        }
        type = 'CAND';
      }
    } else if (wsParts.length >= 2) {
      type = wsParts[0].trim().toUpperCase();
      key = wsParts[1].trim();
      if (type.startsWith('CAND')) {
        votes =
            int.tryParse(wsParts.length >= 3 ? wsParts[2].trim() : '0') ?? 0;
        type = 'CAND';
      }
    }

    // ── Pre-data: POLLDATE ────────────────────────────────────────────────
    if (type == 'POLLDATE') {
      if (mounted) {
        setState(() {
          _currentCuPollDate = key.isNotEmpty ? key : null;
          _currentCuPreDataLines.add(line);
        });
        _enqueueLiveItem(line);
      }
      return;
    }

    // ── Pre-data: CONSTITUENCY / AC ────────────────────────────────────────
    if (type == 'CONST' || type == 'AC' || type == 'CONSTITUENCY') {
      if (mounted) {
        setState(() {
          _currentCuConstituency = key.isNotEmpty ? key : null;
          _currentCuPreDataLines.add(line);
        });
        _enqueueLiveItem(line);
      }
      return;
    }

    // ── Pre-data: BOOTH ────────────────────────────────────────────────────
    if (type == 'BOOTH') {
      if (mounted) {
        setState(() {
          _currentCuBoothNo = key.isNotEmpty ? key : null;
          _currentCuPreDataLines.add(line);
        });
        _enqueueLiveItem(line);
      }
      return;
    }

    // ── SLNUM (CU serial / reconnect detection) ────────────────────────────
    if (type == 'SLNUM') {
      if (key.isEmpty) return;
      final nextRound = _pendingRound + 1;

      // Reconnect detection: if this CU was already mid-transmission,
      // clear the in-progress UI state for the new transmission.
      final wasReceiving = _cuReceiving[key] == true;
      if (wasReceiving) {
        debugPrint('[CS] CU $key reconnected — clearing in-progress UI data.');
      }

      _cuReceiving[key] = true;
      _receivingRound = nextRound;

      if (mounted) {
        setState(() {
          _cuId = key;
          _cuIp ??= AppConfig.cuHost;
          _currentCuSerial = key;
          _currentCuConnectedAt = receivedAt;
          _currentCuDataComplete = false;
          _currentCuPollDate = null;
          _currentCuConstituency = null;
          _currentCuBoothNo = null;
          _currentCuCandidatesCount = 0;
          _currentCuTotalPolledVotes = 0;
          _currentCuTotalPolledCounted = false;

          // A new CU starts with the current-CU column at zero.
          // Candidate names and cumulative values are intentionally retained.
          for (final candidate in _candidateNames) {
            _currentCuLiveVotes[candidate] = 0;
          }
          _currentCandidateName = null;
          _currentCandidateVotes = null;
          _currentCuDataComplete = false;
          _waitingForNextCu = false;
          _requestingNextCu = false;
          // Reset live display queue for new CU session.
          _liveDisplayQueue.clear();
          _currentLiveItem = null;
          _liveDisplayTimer?.cancel();
          _liveDisplayTimer = null;
          _currentCuPreDataLines.clear();
        });
        _enqueueLiveItem(line);
      }

      debugPrint(
        'SLNUM: $key -> receiving round $nextRound (reconnect: $wasReceiving)',
      );
      return;
    }

    // ── CAND ──────────────────────────────────────────────────────────────────
    if (type == 'CAND') {
      if (key.isEmpty || _receivingRound <= 0) return;
      _lastDataReceivedTime = receivedAt;

      // Persist the received result as before. The UI does not derive its
      // display from the database; it shows the live CU transmission.
      try {
        await _database.upsertControlUnitResult(
          controlUnitIp: _cuId?.isNotEmpty == true ? _cuId! : AppConfig.cuHost,
          candidateName: key,
          voteCount: votes,
          receivedAt: receivedAt,
        );
      } catch (e) {
        debugPrint('DB upsert error: $e');
      }

      // Read the cumulative values after the DB update. The database remains
      // the source of truth for the cumulative column across control units.
      Map<String, int> updatedCumulative = {};
      try {
        updatedCumulative = await _database.getCumulativeResults();
      } catch (e) {
        debugPrint('Cumulative read error: $e');
      }

      if (!mounted) return;
      setState(() {
        // Preserve the exact order in which candidates arrive from the CU.
        if (!_candidateNames.contains(key)) {
          _candidateNames.add(key);
        }
        _currentCuLiveVotes[key] = votes;
        if (_currentCuCandidatesCount == 0) {
          _currentCuCandidatesCount = _candidateNames.length;
        }
        _cumulativeData
          ..clear()
          ..addAll(updatedCumulative);

        // The right panel shows this candidate via the live queue.
        _currentCandidateName = key;
        _currentCandidateVotes = votes;
        _currentCuDataComplete = false;
        _waitingForNextCu = false;
      });
      _enqueueLiveItem(key, 'VOTES-$votes');
      return;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Request next CU
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _requestNextCu() async {
    if (!_cuConnected ||
        _cuSocket == null ||
        !_currentCuDataComplete ||
        _requestingNextCu) {
      return;
    }

    // Do not allow another TEXT trigger until the previous request has started.
    setState(() {
      _requestingNextCu = true;
      _currentCuDataComplete = false;
      _waitingForNextCu = false;
      _currentCandidateName = null;
      _currentCandidateVotes = null;
      _currentCuPreDataLines.clear();
      _currentCuCandidatesCount = 0;
      _currentCuTotalPolledVotes = 0;
      _currentCuTotalPolledCounted = false;

      // Reset ONLY the current-CU column. Cumulative values stay untouched.
      for (final candidate in _candidateNames) {
        _currentCuLiveVotes[candidate] = 0;
      }
    });

    try {
      debugPrint('[CS] Requesting next CU with TEXT trigger...');
      _cuSocket!.write('TEXT\n');
      await _cuSocket!.flush();
      debugPrint('[CS] Next-CU TEXT trigger sent.');
    } catch (e) {
      debugPrint('[CS] Failed to request next CU: $e');
      if (mounted) {
        setState(() {
          _requestingNextCu = false;
          _currentCuDataComplete = true;
          _waitingForNextCu = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to request next CU: $e',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: _error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Hard Reset
  // ═══════════════════════════════════════════════════════════════════════════

  void _handleHardReset() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: _white,
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Hard Reset',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _error.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _error.withOpacity(0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'This will permanently erase all counting data and reset the system.',
                      style: TextStyle(
                        fontSize: 14,
                        color: _textSecondary,
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'This action will:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildBulletPoint('Delete all stored control unit data'),
                    const SizedBox(height: 4),
                    _buildBulletPoint(
                      'Reset displayed and pending counts to zero',
                    ),
                    const SizedBox(height: 4),
                    _buildBulletPoint(
                      'Allow fresh counting to begin from the first CU',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: _border),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: _textSecondary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(context);
                        await _performHardReset();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _error,
                        foregroundColor: _white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Hard Reset',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _performHardReset() async {
    try {
      await _database.hardReset();
      if (!mounted) return;
      setState(() {
        _pendingRound = 0;
        _receivingRound = 1;
        _currentCuLiveVotes.clear();
        _candidateNames.clear();
        _cumulativeData.clear();
        _currentCandidateName = null;
        _currentCandidateVotes = null;
        _currentCuPreDataLines.clear();
        _currentCuCandidatesCount = 0;
        _currentCuTotalPolledVotes = 0;
        _currentCuTotalPolledCounted = false;
        _totalPolledVotes = 0;
        _cuId = null;
        _cuIp = null;
        _currentCuSerial = null;
        _currentCuConnectedAt = null;
        _currentCuPollDate = null;
        _currentCuConstituency = null;
        _currentCuBoothNo = null;
        _currentCuDataComplete = false;
        _waitingForNextCu = false;
        _requestingNextCu = false;
        _cuConnected = false;
        _lastDataReceivedTime = null;
        _cuReceiving.clear();
      });
      _receiveBuffer = '';

      // Hard reset must return to the counting-screen selection page.
      // The CountingScreen is intentionally disposed here. When the user
      // selects it again, initState() creates a fresh socket and sends TEXT.
      await _disconnectFromCu(updateUi: false);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      debugPrint('Hard reset error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Hard reset failed: $e',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: _error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Export
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _handleExportData() async {
    try {
      final allData = await _database.getAllDataForExport();
      if (allData.isEmpty) {
        if (mounted) {
          _showExportDialog(
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFFD97706),
            iconBgColor: const Color(0xFFFEF3C7),
            title: 'No Data Available',
            description: 'There is no voting data available to export.',
          );
        }
        return;
      }

      List<List<dynamic>> csvData = [
        ['ID', 'Control Unit', 'Candidate Name', 'Vote Count', 'Received At'],
      ];
      for (final row in allData) {
        csvData.add([
          row.id,
          row.controlUnitIp,
          row.candidateName,
          row.voteCount,
          DateFormat('yyyy-MM-dd HH:mm:ss').format(row.receivedTimestamp),
        ]);
      }

      final csv = const ListToCsvConverter().convert(csvData);
      final directory =
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final filePath = p.join(directory.path, 'election_data_$timestamp.csv');
      await File(filePath).writeAsString(csv);

      if (mounted) _showExportSuccessDialog(filePath, allData.length);
    } catch (e) {
      debugPrint('Export error: $e');
      if (mounted) {
        _showExportDialog(
          icon: Icons.error_rounded,
          iconColor: _error,
          iconBgColor: _error.withOpacity(0.15),
          title: 'Export Failed',
          description: 'An error occurred while exporting the data.',
          errorDetails: '$e',
        );
      }
    }
  }

  void _showExportDialog({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String description,
    String? errorDetails,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: _white,
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 32),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: _textSecondary,
                  height: 1.5,
                ),
              ),
              if (errorDetails != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _error.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _error.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Error Details:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _error,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        errorDetails,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _error.withOpacity(0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: _white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'OK',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showExportSuccessDialog(String filePath, int recordCount) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: _white,
        child: Container(
          width: 450,
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: _success.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_circle_rounded,
                  color: _success,
                  size: 36,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Export Successful',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Your election data has been successfully exported to a CSV file.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: _textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _primarySofter,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'File Location:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      filePath,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _primarySofter,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Records Exported:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                    Text(
                      '$recordCount',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: _white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'OK',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Shared helpers
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildBulletPoint(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 7),
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: _primary.withOpacity(0.5),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              color: _textSecondary,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  void _enqueueLiveItem(String primary, [String? secondary]) {
    if (!mounted) return;
    _liveDisplayQueue.add(_LiveItem(primary, secondary));
    // Start advancing only when the timer is idle.
    if (_liveDisplayTimer == null || !_liveDisplayTimer!.isActive) {
      _advanceLiveDisplay();
    }
  }

  void _advanceLiveDisplay() {
    _liveDisplayTimer?.cancel();
    if (!mounted) return;
    if (_liveDisplayQueue.isNotEmpty) {
      setState(() => _currentLiveItem = _liveDisplayQueue.removeFirst());
      // Show each item for 2.5 seconds then move to the next.
      _liveDisplayTimer = Timer(
        const Duration(milliseconds: 2500),
        _advanceLiveDisplay,
      );
    }
    // If queue is empty the last item stays visible — no clearing.
  }

  @override
  void dispose() {
    _liveDisplayTimer?.cancel();
    _cuSocketSub?.cancel();
    _cuSocket?.destroy();
    _database.close();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Build
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgPrimary,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              _buildHeaderPanel(),
              const SizedBox(height: 12),
              Expanded(child: _buildMainContent()),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Header panel
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildHeaderPanel() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_primary, _primaryDark],
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          const Text(
            'Result Display System',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(width: 12),
          // LIVE/OFFLINE indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _success.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _success.withOpacity(0.5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _cuConnected ? _success : _error,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (_cuConnected ? _success : _error).withOpacity(
                          0.6,
                        ),
                        blurRadius: 5,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  _cuConnected ? 'LIVE' : 'OFFLINE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _cuConnected ? _success : _error,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 16),
          _buildLabeledValue('AC/AS No.', _acAsNumber),
          const SizedBox(width: 16),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 16),
          _buildLabeledValue('PC No.', _pcNumber),
          const Spacer(),
          if (_currentCuSerial != null) ...[
            _buildStatChip('CU', _currentCuSerial!),
            const SizedBox(width: 8),
          ],
          _buildStatChip('Total Polled Votes', '$_totalPolledVotes'),
          const SizedBox(width: 8),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 12),
          if (_currentCuDataComplete) ...[
            _buildActionButton(
              'Receive Next CU Data',
              Icons.skip_next_rounded,
              _requestNextCu,
              color: _primaryLight.withOpacity(0.85),
            ),
            const SizedBox(width: 8),
          ],
          _buildActionButton(
            'Hard Reset',
            Icons.restart_alt_rounded,
            _handleHardReset,
            color: _error.withOpacity(0.7),
          ),
          const SizedBox(width: 8),
          _buildIconButton(Icons.download_rounded, _handleExportData),
        ],
      ),
    );
  }

  Widget _buildLabeledValue(String label, String value) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: _white.withOpacity(0.6),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: _white,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }

  Widget _buildStatChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label:',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: _textSecondary,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: _primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(
    String label,
    IconData icon,
    VoidCallback onPressed, {
    Color? color,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: color ?? _white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _white.withOpacity(0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: _white, size: 15),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton(IconData icon, VoidCallback onPressed) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: _white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _white.withOpacity(0.25)),
          ),
          child: Icon(icon, color: _white, size: 18),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Main content — 50/50 split
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildMainContent() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _buildCandidateListCard(),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: _buildCuResultCard(),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // LEFT panel: all candidates received from the CU, in CU transmission order
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCandidateListCard() {
    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primary, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
            spreadRadius: 2,
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'Candidate Results',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _white,
                    letterSpacing: 0.2,
                  ),
                ),
                if (_currentCuSerial != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'CU: $_currentCuSerial',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: _headerLight,
              border: Border(bottom: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 40,
                  child: Text(
                    '#',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Candidate',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
                const SizedBox(
                  width: 110,
                  child: Text(
                    'Current CU',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
                const SizedBox(
                  width: 130,
                  child: Text(
                    'Cumulative',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _candidateNames.isEmpty
                ? _buildEmptyState(
                    'Waiting for CU data...',
                    Icons.hourglass_empty_rounded,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 8,
                    ),
                    itemCount: _candidateNames.length,
                    itemBuilder: (context, index) {
                      final name = _candidateNames[index];
                      return _buildCandidateListRow(
                        name,
                        _currentCuLiveVotes[name] ?? 0,
                        _cumulativeData[name] ?? 0,
                        index,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateListRow(
    String name,
    int currentVotes,
    int cumulativeVotes,
    int index,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.6) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              '${index + 1}.',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 110,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$currentVotes',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: _primary,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 130,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _primaryLight.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _primaryLight.withOpacity(0.22)),
                ),
                child: Text(
                  '$cumulativeVotes',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: _primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // RIGHT panel: ONLY the candidate currently being received
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCuResultCard() {
    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _cuConnected ? _primary.withOpacity(0.6) : _border,
          width: _cuConnected ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _cuConnected
                ? _primary.withOpacity(0.12)
                : Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: _cuConnected ? _primary : _primarySoft,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.device_hub_rounded,
                  size: 15,
                  color: _cuConnected
                      ? _white.withOpacity(0.8)
                      : _textSecondary,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _currentCuSerial != null
                        ? 'Control Unit: $_currentCuSerial'
                        : 'Control Unit: Waiting...',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _cuConnected ? _white : _textSecondary,
                      letterSpacing: 0.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_currentCuDataComplete)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'COMPLETE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: _success,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _currentLiveItem == null
                ? _buildWaitingState()
                : _buildLiveItemDisplay(_currentLiveItem!),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveItemDisplay(_LiveItem item) {
    final bool isVoteItem = item.secondary != null;

    // Vote items already arrive as two separately styled values:
    // candidate name on top and vote count below.
    if (isVoteItem) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                item.primary,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  color: _textPrimary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 36,
                  vertical: 20,
                ),
                decoration: BoxDecoration(
                  color: _primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _primary.withOpacity(0.25),
                    width: 2,
                  ),
                ),
                child: Text(
                  item.secondary!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 46,
                    fontWeight: FontWeight.w900,
                    color: _primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Metadata is received in the form:
    //   KEY,VALUE
    //
    // Display it as:
    //   KEY
    //   VALUE
    //
    // Both lines intentionally use exactly the same typography and alignment.
    final commaIndex = item.primary.indexOf(',');
    final bool hasMetadataValue =
        commaIndex > 0 && commaIndex < item.primary.length - 1;

    if (hasMetadataValue) {
      final String topValue = item.primary.substring(0, commaIndex).trim();
      final String bottomValue = item.primary.substring(commaIndex + 1).trim();

      const metadataStyle = TextStyle(
        fontSize: 36,
        fontWeight: FontWeight.w900,
        color: _textPrimary,
        letterSpacing: 0.5,
        height: 1.15,
      );

      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(topValue, textAlign: TextAlign.center, style: metadataStyle),
              const SizedBox(height: 8),
              Text(
                bottomValue,
                textAlign: TextAlign.center,
                style: metadataStyle,
              ),
            ],
          ),
        ),
      );
    }

    // Fallback for a normal single-line live item.
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          item.primary,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            color: _textPrimary,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildWaitingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _cuConnected
                ? Icons.hourglass_top_rounded
                : Icons.device_hub_rounded,
            size: 52,
            color: _textMuted.withOpacity(0.35),
          ),
          const SizedBox(height: 16),
          Text(
            _cuConnected
                ? (_waitingForNextCu
                      ? 'Current CU data complete. Press Receive Next CU Data.'
                      : (_currentCuSerial != null
                            ? 'Waiting for current CU data...'
                            : 'Connected. Waiting for CU to send data...'))
                : 'Connecting to CU...',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: _textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 36, color: _textMuted.withOpacity(0.5)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: _textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
