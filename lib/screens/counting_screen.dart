import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import '../app_config.dart';
import '../database/database.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class CountingScreen extends StatefulWidget {
  const CountingScreen({super.key});

  @override
  State<CountingScreen> createState() => _CountingScreenState();
}

/// One candidate entry queued for animated display.
class _CandidateEntry {
  final String name;
  final int votes;
  final DateTime receivedAt;
  _CandidateEntry(this.name, this.votes, this.receivedAt);
}

class _CountingScreenState extends State<CountingScreen> {
  final AppDatabase _database = AppDatabase();

  // ── CU TCP socket ─────────────────────────────────────────────────────────
  Socket? _cuSocket;
  StreamSubscription<Uint8List>? _cuSocketSub;
  String _receiveBuffer = '';

  // ── CU connection / identity ──────────────────────────────────────────────
  String? _cuId;
  String? _cuIp;
  bool _cuConnected = false;

  // ── Round state ───────────────────────────────────────────────────────────
  int _pendingRound = 0;
  int _displayedRound = 0;
  int _receivingRound = 0;
  bool _startPressed = false;
  bool _initialStartPressed = false;

  // CU reconnect tracking: cuSerialId -> whether it is currently receiving
  final Map<String, bool> _cuReceiving = {};

  // ── Animated display state ────────────────────────────────────────────────
  final List<_CandidateEntry> _shownEntries = [];
  Map<String, int> _cumulativeData = {};
  Map<String, int> _currentRoundDisplayed = {};
  List<String> _candidateNames = [];
  bool _isPlayingQueue = false;
  Timer? _displayTimer;

  // ── Currently displayed candidate (right panel big view) ──────────────────
  String? _currentCandidateName;
  int _currentCandidateVotes = 0;

  // ── Auto-scroll ───────────────────────────────────────────────────────────
  int _candidateScrollIndex = 0;
  Timer? _candidateScrollTimer;
  DateTime? _lastDataReceivedTime;
  bool _isCandidateAutoScrolling = false;

  // ── Header ────────────────────────────────────────────────────────────────
  String _acAsNumber = AppConfig.defaultAcNumber;
  String _pcNumber = AppConfig.defaultPcNumber;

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
    _loadPersistedState();
    _startAutoScrollMonitoring();
  }

  Future<void> _loadPersistedState() async {
    try {
      final state = await _database.getOrCreateAppState();
      final highestStored = await _database.getHighestStoredRound();
      final pending = state.pendingRound.clamp(0, highestStored).toInt();
      final displayed = state.displayedRound.clamp(0, pending).toInt();
      if (!mounted) return;
      _receivingRound = pending + 1;
      setState(() {
        _pendingRound = pending;
        _displayedRound = displayed;
      });
      if (displayed > 0) await _refreshCumulativeOnly();
    } catch (e) {
      debugPrint('❌ State load error: $e');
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
      return true;
    } catch (e) {
      debugPrint('[CS] CU connection failed: $e');
      _cuSocket = null;
      _cuConnected = false;
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Cannot connect to CU ${AppConfig.cuHost}:${AppConfig.cuPort}',
            ),
            backgroundColor: _error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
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
      if (line.isNotEmpty) _handleCuLine(line);
    }
  }

  Future<void> _handleCuLine(String line) async {
    debugPrint('[CS] CU -> $line');
    final receivedAt = DateTime.now();
    final parts = line.split(',');
    final wsParts = line.split(RegExp(r'\s+'));

    if (line.toUpperCase() == 'END') {
      if (_receivingRound <= 0) return;

      if (_receivingRound > _pendingRound) {
        final newPending = _receivingRound;

        if (mounted) {
          setState(() {
            _pendingRound = newPending;

            // IMPORTANT:
            // The round has finished receiving.
            // Return the UI to START state.
            _startPressed = false;
            _initialStartPressed = false;

            // Do not show the newly received round yet.
            _shownEntries.clear();
            _currentRoundDisplayed.clear();
            _isPlayingQueue = false;
          });
        }

        try {
          await _database.updateAppState(pendingRound: newPending);
        } catch (e) {
          debugPrint('DB state update error: $e');
        }

        debugPrint(
          'Round $newPending received and stored. '
          'START button is now ready.',
        );
      }

      _receivingRound = _pendingRound + 1;
      return;
    }

    String type = '';
    String key = '';
    int votes = 0;

    if (parts.length >= 2) {
      type = parts[0].trim().toUpperCase();
      key = parts[1].trim();

      if (type.startsWith('CAND-')) {
        // Keep the full value, including CAND-
        key = type;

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

    // ── SLNUM (CU serial / reconnect detection) ───────────────────────────
    if (type == 'SLNUM') {
      if (key.isEmpty) return;
      final nextRound = _pendingRound + 1;
      // Reconnect detection: if this CU was already receiving, its prior data
      // will be overwritten in-place by subsequent upserts (delta logic handles
      // the cumulative correction automatically).
      final wasReceiving = _cuReceiving[key] == true;
      if (wasReceiving) {
        debugPrint(
          '[CS] CU $key reconnected for round $nextRound — upsert will override.',
        );
      }
      _cuReceiving[key] = true;
      _receivingRound = nextRound;
      if (mounted) {
        setState(() {
          _cuId = key;
          _cuIp ??= AppConfig.cuHost;
        });
      }
      debugPrint('SLNUM: $key -> receiving round $nextRound');
      return;
    }

    // ── CAND ─────────────────────────────────────────────────────────────────
    if (type == 'CAND') {
      if (key.isEmpty || _receivingRound <= 0) return;
      _lastDataReceivedTime = receivedAt;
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
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // START button handler
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _handleStartClicked() async {
    if (_startPressed || _initialStartPressed) return;

    final connected = await _connectToCu();
    if (!connected || _cuSocket == null) return;

    // ============================================================
    // FIRST START
    // No round has been received yet.
    // This START only triggers Round 1.
    // Round 1 will be stored but NOT displayed.
    // ============================================================
    if (_pendingRound == 0 && _displayedRound == 0) {
      setState(() {
        _initialStartPressed = true;
        _startPressed = true;
      });

      try {
        _cuSocket!.write('TEXT\n');
        await _cuSocket!.flush();

        debugPrint(
          '[CS] INITIAL START -> TEXT sent. '
          'Waiting for Round 1.',
        );
      } catch (e) {
        debugPrint('[CS] Failed to send initial TEXT: $e');

        if (mounted) {
          setState(() {
            _initialStartPressed = false;
            _startPressed = false;
          });
        }

        await _disconnectFromCu();
      }

      return;
    }

    // ============================================================
    // NORMAL START
    //
    // A round has already been received and stored.
    // Display that round now.
    // ============================================================
    if (_pendingRound > _displayedRound) {
      final newDisplayed = _displayedRound + 1;

      setState(() {
        _displayedRound = newDisplayed;
        _startPressed = true;
        _initialStartPressed = false;

        _shownEntries.clear();
        _currentRoundDisplayed.clear();
        _currentCandidateName = null;
        _currentCandidateVotes = 0;
      });

      try {
        await _database.updateAppState(displayedRound: newDisplayed);
      } catch (e) {
        debugPrint('DB state update error: $e');
      }

      await _startAnimatedDisplay(newDisplayed);

      // ============================================================
      // IMPORTANT:
      // After displaying Round N, trigger Round N+1.
      // Round N+1 will remain hidden until the next START.
      // ============================================================
      try {
        _cuSocket!.write('TEXT\n');
        await _cuSocket!.flush();

        debugPrint(
          '[CS] Round $newDisplayed displayed. '
          'TEXT sent for next round.',
        );
      } catch (e) {
        debugPrint('[CS] Failed to send TEXT for next round: $e');
        await _disconnectFromCu();
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Animated one-by-one display (right panel + simultaneous cumulative update)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _startAnimatedDisplay(int round) async {
    _displayTimer?.cancel();
    _isPlayingQueue = false;

    // Use the active CU IP to load its latest results ordered by receipt time.
    final cuIp = _cuId?.isNotEmpty == true ? _cuId! : AppConfig.cuHost;
    List<CuCandidateResult> results;
    try {
      results = await _database.getLatestResultsOrderedByReceived(cuIp);
    } catch (e) {
      debugPrint('❌ Failed to load round data: $e');
      return;
    }

    if (results.isEmpty) return;

    final entries = results
        .map(
          (r) => _CandidateEntry(
            r.candidateName,
            r.voteCount,
            DateTime.fromMillisecondsSinceEpoch(r.receivedTimestamp),
          ),
        )
        .toList();

    // Load the current cumulative from the DB (already up-to-date via delta).
    Map<String, int> cumulativeFromDb = {};
    try {
      cumulativeFromDb = await _database.getCumulativeResults();
    } catch (_) {}

    // Build a "pre-this-round" cumulative base for the animation:
    // cumulative[candidate] - voteCount[candidate] for each entry.
    final Map<String, int> cumulativeBase = {};
    for (final e in entries) {
      cumulativeBase[e.name] =
          ((cumulativeFromDb[e.name] ?? 0) - e.votes).clamp(0, 999999999);
    }
    // Also include any candidates in cumulative not in this batch.
    for (final k in cumulativeFromDb.keys) {
      cumulativeBase.putIfAbsent(k, () => cumulativeFromDb[k]!);
    }

    if (!mounted) return;
    setState(() {
      _shownEntries.clear();
      _currentRoundDisplayed.clear();
      _currentCandidateName = null;
      _currentCandidateVotes = 0;
      _cumulativeData = Map.from(cumulativeBase);
      final allNames = <String>{
        ...cumulativeBase.keys,
        ...entries.map((e) => e.name),
      };
      _candidateNames = allNames.toList()..sort();
    });

    _playNextEntry(entries, 0, cumulativeBase);
  }

  void _playNextEntry(
    List<_CandidateEntry> entries,
    int index,
    Map<String, int> base,
  ) {
    if (!mounted || index >= entries.length) {
      setState(() => _isPlayingQueue = false);
      return;
    }
    _isPlayingQueue = true;

    // Delay = real inter-candidate gap from stored receivedTimestamp.
    // For the first entry: show immediately.
    int delayMs = 0;
    if (index > 0) {
      final gap = entries[index].receivedAt
          .difference(entries[index - 1].receivedAt)
          .inMilliseconds;
      delayMs = gap >= AppConfig.minRealGapThresholdMs
          ? gap
          : AppConfig.minCandidateDisplayDelayMs;
    }

    _displayTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted) return;
      final entry = entries[index];
      setState(() {
        // 1) Track all shown entries and current round map (left panel).
        _shownEntries.add(entry);
        _currentRoundDisplayed[entry.name] = entry.votes;
        // 2) Update cumulative simultaneously (base + this candidate's votes).
        _cumulativeData[entry.name] = (base[entry.name] ?? 0) + entry.votes;
        if (!_candidateNames.contains(entry.name)) {
          _candidateNames = [..._candidateNames, entry.name]..sort();
        }
        // 3) Set the current big-view candidate for the right panel.
        _currentCandidateName = entry.name;
        _currentCandidateVotes = entry.votes;
      });
      _playNextEntry(entries, index + 1, base);
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Next Round button
  // ═══════════════════════════════════════════════════════════════════════════

  void _handleNextRound() {
    _displayTimer?.cancel();

    setState(() {
      _startPressed = false;
      _initialStartPressed = false;

      _shownEntries.clear();
      _currentRoundDisplayed.clear();
      _isPlayingQueue = false;
      _currentCandidateName = null;
      _currentCandidateVotes = 0;

      // Clear current-round display.
      _cumulativeData = {};
      _candidateNames = [];
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Cumulative-only refresh (used on startup when session restores)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _refreshCumulativeOnly() async {
    try {
      final cumulative = await _database.getCumulativeResults();
      final names = cumulative.keys.toList()..sort();
      if (mounted) {
        setState(() {
          _cumulativeData = cumulative;
          _candidateNames = names;
        });
      }
    } catch (e) {
      debugPrint('❌ Cumulative refresh error: $e');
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
                    _buildBulletPoint('Delete all stored round data'),
                    const SizedBox(height: 4),
                    _buildBulletPoint(
                      'Reset displayed and pending rounds to zero',
                    ),
                    const SizedBox(height: 4),
                    _buildBulletPoint(
                      'Allow fresh counting to begin from Round 1',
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
    _displayTimer?.cancel();
    try {
      await _database.hardReset();
      if (!mounted) return;
      setState(() {
        _pendingRound = 0;
        _displayedRound = 0;
        _receivingRound = 1;
        _shownEntries.clear();
        _currentRoundDisplayed.clear();
        _cumulativeData = {};
        _candidateNames = [];
        _cuId = null;
        _cuIp = null;
        _cuConnected = false;
        _lastDataReceivedTime = null;
        _candidateScrollIndex = 0;
        _startPressed = false;
        _isPlayingQueue = false;
        _currentCandidateName = null;
        _currentCandidateVotes = 0;
        _cuReceiving.clear();
      });
      _receiveBuffer = '';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Hard reset complete. Ready for Round 1.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: _success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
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
  // Auto-scroll
  // ═══════════════════════════════════════════════════════════════════════════

  void _startAutoScrollMonitoring() {
    Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lastDataReceivedTime != null) {
        final elapsed = DateTime.now()
            .difference(_lastDataReceivedTime!)
            .inSeconds;
        elapsed > AppConfig.autoScrollInactivitySeconds
            ? _startCandidateAutoScroll()
            : _stopCandidateAutoScroll();
      }
    });
  }

  void _startCandidateAutoScroll() {
    if (_candidateScrollTimer?.isActive ?? false) return;
    _candidateScrollIndex = 0;
    _isCandidateAutoScrolling = true;
    _candidateScrollTimer = Timer.periodic(
      Duration(seconds: AppConfig.autoScrollPeriodSeconds),
      (_) {
        if (!mounted) return;
        final total = _candidateNames.length;
        if (total > AppConfig.candidateDisplayLimit) {
          setState(() {
            int next = _candidateScrollIndex + AppConfig.candidateDisplayLimit;
            _candidateScrollIndex = next >= total ? 0 : next;
          });
        }
      },
    );
  }

  void _stopCandidateAutoScroll() {
    _candidateScrollTimer?.cancel();
    _candidateScrollTimer = null;
    _isCandidateAutoScrolling = false;
    if (mounted) setState(() => _candidateScrollIndex = 0);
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
        [
          'ID',
          'Control Unit',
          'Candidate Name',
          'Vote Count',
          'Received At',
        ],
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

  @override
  void dispose() {
    _displayTimer?.cancel();
    _candidateScrollTimer?.cancel();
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
    final int totalVotes = _cumulativeData.values.fold(0, (a, b) => a + b);
    final roundVotes = _currentRoundDisplayed.values.fold(0, (a, b) => a + b);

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
          if (_cuId != null) ...[
            _buildStatChip('CU', _cuId!),
            const SizedBox(width: 8),
          ],
          _buildStatChip(
            'Received',
            _pendingRound > 0 ? 'R$_pendingRound' : '0',
          ),
          const SizedBox(width: 8),
          _buildStatChip(
            'Displaying',
            _displayedRound > 0 ? 'R$_displayedRound' : '0',
          ),
          const SizedBox(width: 8),
          _buildStatChip('Rnd', _displayedRound > 0 ? '$roundVotes' : '0'),
          const SizedBox(width: 8),
          _buildStatChip('Cumul.', '$totalVotes'),
          const SizedBox(width: 16),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 12),
          // "Next Round" button — clears current round data & resets START button
          if (_startPressed || _displayedRound > 0) ...[
            _buildActionButton(
              'Next Round',
              Icons.skip_next_rounded,
              _handleNextRound,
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
      children: [
        // Left 50%: Cumulative results
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _buildCumulativeResultsCard(),
          ),
        ),
        // Right 50%: CU round result (animated)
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
  // LEFT panel: Cumulative — Candidate | Round Votes | Cumulative
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCumulativeResultsCard() {
    final total = _candidateNames.length;
    final start = _candidateScrollIndex.clamp(0, total > 0 ? total - 1 : 0);
    final end = (start + AppConfig.candidateDisplayLimit).clamp(0, total);
    final visible = start < total
        ? _candidateNames.sublist(start, end)
        : <String>[];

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
          // Panel header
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
                  'Cumulative Results — Candidate-wise',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _white,
                    letterSpacing: 0.2,
                  ),
                ),
                if (_displayedRound > 0) ...[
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
                      'Rounds 1\u2013$_displayedRound',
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
          // Column headers: # | Candidate | Round Votes | Cumulative
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: const BoxDecoration(
              color: _headerLight,
              border: Border(bottom: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '#',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary.withOpacity(0.7),
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Candidate',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary.withOpacity(0.9),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Round Votes',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary.withOpacity(0.7),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Cumulative',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary.withOpacity(0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Data rows
          Expanded(
            child: _displayedRound <= 0 && _shownEntries.isEmpty
                ? _buildEmptyState(
                    'Press START to display results',
                    Icons.play_circle_outline_rounded,
                  )
                : visible.isEmpty
                ? _buildEmptyState('No data available', Icons.inbox_rounded)
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 8,
                    ),
                    itemCount: visible.length,
                    itemBuilder: (context, idx) {
                      final name = visible[idx];
                      return _buildCumulativeRow(
                        name,
                        _currentRoundDisplayed[name] ?? 0,
                        _cumulativeData[name] ?? 0,
                        start + idx + 1,
                        idx,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCumulativeRow(
    String name,
    int roundVotes,
    int cumVotes,
    int displayIndex,
    int index,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.6) : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$displayIndex.',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _textMuted,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 2,
            child: Center(
              child: Text(
                '$roundVotes',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: roundVotes > 0 ? _primaryLight : _textMuted,
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$cumVotes',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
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
  // RIGHT panel: CU round result (animated) + START button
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
        children: [
          // Panel header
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
                    _cuId != null
                        ? 'Control Unit: $_cuId'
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
                if (_displayedRound > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _cuConnected
                          ? _white.withOpacity(0.15)
                          : _primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Round $_displayedRound',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _cuConnected ? _white : _primary,
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _cuConnected ? _success : _error,
                    shape: BoxShape.circle,
                    boxShadow: _cuConnected
                        ? [
                            BoxShadow(
                              color: _success.withOpacity(0.5),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                ),
              ],
            ),
          ),
          // Body: either START state or big current-candidate view
          Expanded(
            child: _pendingRound > _displayedRound
                ? _buildStartButtonState()
                : _startPressed
                ? _currentCandidateName == null
                      ? _buildEmptyState(
                          'Loading...',
                          Icons.hourglass_top_rounded,
                        )
                      : _buildCurrentCandidateBigView()
                : _buildStartButtonState(),
          ),
        ],
      ),
    );
  }

  Widget _buildStartButtonState() {
    // ------------------------------------------------------------
    // State 1: Nothing has been received yet.
    // ------------------------------------------------------------
    final bool firstStart =
        _pendingRound == 0 && _displayedRound == 0 && !_initialStartPressed;

    // ------------------------------------------------------------
    // State 2: A round has been received and is waiting
    // for the operator to press START.
    // ------------------------------------------------------------
    final bool roundWaiting = _pendingRound > _displayedRound;

    // ------------------------------------------------------------
    // State 3: Initial TEXT has been sent and Round 1
    // is currently being received.
    // ------------------------------------------------------------
    final bool receivingFirstRound = _initialStartPressed && _pendingRound == 0;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            firstStart
                ? Icons.play_circle_outline_rounded
                : receivingFirstRound
                ? Icons.hourglass_top_rounded
                : Icons.play_circle_outline_rounded,
            size: 52,
            color: _textMuted.withOpacity(0.35),
          ),

          const SizedBox(height: 16),

          Text(
            firstStart
                ? 'Ready to begin counting.\nPress START to receive Round 1.'
                : receivingFirstRound
                ? 'Receiving Round 1...\nPlease wait.'
                : roundWaiting
                ? 'Round $_pendingRound received.\nPress START to display results.'
                : 'Ready for next round.\nPress START to continue.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: _textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 32),

          // --------------------------------------------------------
          // SHOW START:
          //
          // 1. Initial START
          // 2. Any received-but-not-displayed round
          // --------------------------------------------------------
          if (firstStart || roundWaiting)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _handleStartClicked,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 44,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_primary, _primaryDark],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: _primary.withOpacity(0.4),
                        blurRadius: 18,
                        offset: const Offset(0, 7),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.play_arrow_rounded, color: _white, size: 28),
                      SizedBox(width: 10),
                      Text(
                        'START',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: _white,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Right panel: big current candidate view ──────────────────────────────

  Widget _buildCurrentCandidateBigView() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        // Responsive font sizes based on available space.
        final nameFontSize = (w * 0.09).clamp(22.0, 56.0);
        final votesFontSize = (w * 0.18).clamp(48.0, 120.0);
        final labelFontSize = (w * 0.04).clamp(12.0, 22.0);

        return Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF5F6FF), Color(0xFFEEEFF9)],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Round label
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                decoration: BoxDecoration(
                  color: _primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _primary.withOpacity(0.2)),
                ),
                child: Text(
                  _displayedRound > 0 ? 'Round $_displayedRound' : 'Current',
                  style: TextStyle(
                    fontSize: labelFontSize,
                    fontWeight: FontWeight.w700,
                    color: _primary.withOpacity(0.7),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              SizedBox(height: h * 0.05),
              // Candidate name
              Padding(
                padding: EdgeInsets.symmetric(horizontal: w * 0.05),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _currentCandidateName ?? '',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: nameFontSize,
                      fontWeight: FontWeight.w900,
                      color: _textPrimary,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
              SizedBox(height: h * 0.03),
              // Divider
              Container(
                width: w * 0.5,
                height: 3,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_primary, _primaryLight],
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              SizedBox(height: h * 0.04),
              // Votes label
              Text(
                'VOTES',
                style: TextStyle(
                  fontSize: labelFontSize,
                  fontWeight: FontWeight.w700,
                  color: _textMuted,
                  letterSpacing: 3,
                ),
              ),
              SizedBox(height: h * 0.01),
              // Votes count — BIG
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$_currentCandidateVotes',
                  style: TextStyle(
                    fontSize: votesFontSize,
                    fontWeight: FontWeight.w900,
                    color: _primary,
                    letterSpacing: -2,
                    height: 1.0,
                  ),
                ),
              ),
              SizedBox(height: h * 0.06),
              // Progress indicator: X of N candidates shown
              Text(
                '${_shownEntries.length} of ${_shownEntries.length + (_isPlayingQueue ? 1 : 0)} candidates revealed',
                style: TextStyle(
                  fontSize: labelFontSize * 0.85,
                  color: _textMuted.withOpacity(0.6),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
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
