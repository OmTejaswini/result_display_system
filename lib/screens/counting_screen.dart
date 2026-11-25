import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import '../app_config.dart';
import '../database/database.dart';
import '../services/cu_connection_service.dart';
import '../services/constituency_service.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class CountingScreen extends StatefulWidget {
  const CountingScreen({super.key});

  @override
  State<CountingScreen> createState() => _CountingScreenState();
}

class _CountingScreenState extends State<CountingScreen> {
  final AppDatabase _database = AppDatabase();

  // ── CU services (one per CU) ───────────────────────────────────────────────
  late final List<CuConnectionService> _cuServices;
  final List<StreamSubscription<CuEvent>> _cuSubs = [];

  // ── Per-CU state (index 0..3 for CU-01..CU-04) ────────────────────────────
  final List<Map<String, int>> _cuVotes = [{}, {}, {}, {}];
  final List<List<String>> _cuLiveLines = [[], [], [], []];
  final List<String?> _cuCurrentCandidate = [null, null, null, null];
  final List<int?> _cuCurrentVotes = [null, null, null, null];
  final List<bool> _cuConnected = [false, false, false, false];
  final List<String?> _cuSlnum = [null, null, null, null];
  final List<List<String>> _cuPreDataLines = [[], [], [], []];
  final List<int> _cuTotalPolled = [0, 0, 0, 0];
  final List<int> _cuCandidateCount = [0, 0, 0, 0];

  // ── Cumulative (from DB) ───────────────────────────────────────────────────
  Map<String, int> _cumulativeData = {};
  List<String> _candidateOrder = [];

  // ── Candidates from Constituency.dat ──────────────────────────────────────
  List<CandidateInfo> _constituencyCandidates = [];

  // ── Total polled (sum of all CUs) ─────────────────────────────────────────
  int _totalPolledVotes = 0;

  // ── Header ────────────────────────────────────────────────────────────────
  String _acAsNumber = AppConfig.defaultAcNumber;
  String _pcNumber = AppConfig.defaultPcNumber;

  // ── Theme ─────────────────────────────────────────────────────────────────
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

    // Create one CuConnectionService per CU.
    _cuServices = List.generate(4, (i) {
      return CuConnectionService(
        cuId: 'CU-0${i + 1}',
        cuIp: AppConfig.cuHosts[i],
        cuPort: AppConfig.cuPorts[i],
        connectTimeout: Duration(seconds: AppConfig.cuConnectTimeoutSeconds),
        reconnectInterval: Duration(
          seconds: AppConfig.cuReconnectIntervalSeconds,
        ),
      );
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadPersistedState();
      await _loadConstituencyCandidates();
      if (mounted) {
        _startAllCuServices();
      }
    });
  }

  Future<void> _loadPersistedState() async {
    try {
      Map<String, int> cumulative = {};
      try {
        cumulative = await _database.getCumulativeResults();
      } catch (e) {
        debugPrint('Initial cumulative load error: $e');
      }
      if (!mounted) return;
      setState(() {
        _cumulativeData = Map.from(cumulative);
        for (final key in cumulative.keys) {
          if (!_candidateOrder.contains(key)) {
            _candidateOrder.add(key);
          }
        }
      });
    } catch (e) {
      debugPrint('State load error: $e');
    }
  }

  Future<void> _loadConstituencyCandidates() async {
    try {
      final candidates = await ConstituencyService.instance.loadCandidates();
      if (!mounted) return;
      setState(() {
        _constituencyCandidates = candidates;
        // Prime candidate order from Constituency.dat
        for (final c in candidates) {
          final key = 'CAND-${c.number}';
          if (!_candidateOrder.contains(key)) {
            _candidateOrder.add(key);
          }
        }
      });
    } catch (e) {
      debugPrint('Constituency load error: $e');
    }
  }

  void _startAllCuServices() {
    for (int i = 0; i < 4; i++) {
      final cuIndex = i;
      final sub = _cuServices[cuIndex].events.listen((event) {
        _handleCuEvent(cuIndex, event);
      });
      _cuSubs.add(sub);
      _cuServices[cuIndex].start();
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CU Event Handling
  // ═══════════════════════════════════════════════════════════════════════════

  void _handleCuEvent(int cuIndex, CuEvent event) {
    switch (event.type) {
      case CuEventType.connected:
        if (mounted) {
          setState(() => _cuConnected[cuIndex] = true);
        }
        break;

      case CuEventType.disconnected:
        if (mounted) {
          setState(() => _cuConnected[cuIndex] = false);
        }
        break;

      case CuEventType.preData:
        if (!mounted) return;
        setState(() {
          _cuPreDataLines[cuIndex].add(event.raw);
          if (event.slnum != null && event.slnum!.isNotEmpty) {
            _cuSlnum[cuIndex] = event.slnum;
            // Reset per-CU display state on new SLNUM
            _cuCurrentCandidate[cuIndex] = null;
            _cuCurrentVotes[cuIndex] = null;
            _cuVotes[cuIndex].clear();
          }
          if (event.totalPolled != null) {
            _cuTotalPolled[cuIndex] = event.totalPolled!;
            _totalPolledVotes = _cuTotalPolled.fold(0, (a, b) => a + b);
          }
          if (event.candidateCount != null) {
            _cuCandidateCount[cuIndex] = event.candidateCount!;
          }
        });
        break;

      case CuEventType.candidate:
        _handleCandidateEvent(cuIndex, event);
        break;

      case CuEventType.end:
        // CU is done — nothing special needed in multi-CU mode
        if (mounted) {
          setState(() {
            // Keep displaying last candidate, just note completion via livelines
            _cuLiveLines[cuIndex].add('END');
          });
        }
        break;
    }
  }

  Future<void> _handleCandidateEvent(int cuIndex, CuEvent event) async {
    if (event.candKey == null) return;
    final key = event.candKey!;
    final votes = event.candVotes ?? 0;
    final cuIp = AppConfig.cuHosts[cuIndex];
    final slnum = _cuSlnum[cuIndex] ?? '';
    final msgId = '$cuIp|$slnum|$key|$votes';

    bool dbSuccess = false;
    try {
      await _database.upsertControlUnitResult(
        controlUnitIp: cuIp,
        candidateName: key,
        voteCount: votes,
        messageId: msgId,
      );
      dbSuccess = true;
    } catch (e) {
      debugPrint('DB upsert error (CU-0${cuIndex + 1}): $e');
    }

    Map<String, int> updatedCumulative = {};
    if (dbSuccess) {
      try {
        updatedCumulative = await _database.getCumulativeResults();
      } catch (e) {
        debugPrint('Cumulative read error: $e');
        dbSuccess = false;
      }
    }

    if (!mounted) return;
    setState(() {
      _cuVotes[cuIndex][key] = votes;
      _cuCurrentCandidate[cuIndex] = key;
      _cuCurrentVotes[cuIndex] = votes;

      // Update candidate order
      if (!_candidateOrder.contains(key)) {
        _candidateOrder.add(key);
      }

      if (dbSuccess) {
        // DB is healthy — use the authoritative DB cumulative
        _cumulativeData = updatedCumulative;
      } else {
        // DB unavailable — recompute cumulative in-memory from all CU vote maps.
        // Sum each CU's latest vote for this candidate and every other candidate
        // seen so far, to avoid double-counting within a single CU.
        final inMemCum = <String, int>{};
        for (final cuVoteMap in _cuVotes) {
          for (final entry in cuVoteMap.entries) {
            inMemCum[entry.key] = (inMemCum[entry.key] ?? 0) + entry.value;
          }
        }
        _cumulativeData = inMemCum;
      }
    });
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
        for (int i = 0; i < 4; i++) {
          _cuVotes[i].clear();
          _cuLiveLines[i].clear();
          _cuCurrentCandidate[i] = null;
          _cuCurrentVotes[i] = null;
          _cuSlnum[i] = null;
          _cuPreDataLines[i].clear();
          _cuTotalPolled[i] = 0;
          _cuCandidateCount[i] = 0;
        }
        _cumulativeData.clear();
        _candidateOrder.clear();
        _totalPolledVotes = 0;
      });
      ConstituencyService.instance.clearCache();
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

  @override
  void dispose() {
    for (final sub in _cuSubs) {
      sub.cancel();
    }
    for (final svc in _cuServices) {
      svc.dispose();
    }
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
    final anyConnected = _cuConnected.any((c) => c);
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
          // Overall LIVE/OFFLINE indicator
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
                    color: anyConnected ? _success : _error,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (anyConnected ? _success : _error).withOpacity(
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
                  anyConnected ? 'LIVE' : 'OFFLINE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: anyConnected ? _success : _error,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Per-CU connection indicators
          ...List.generate(4, (i) => _buildCuIndicator(i)),
          const SizedBox(width: 8),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 16),
          _buildLabeledValue('AC/AS No.', _acAsNumber),
          const SizedBox(width: 16),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 16),
          _buildLabeledValue('PC No.', _pcNumber),
          const Spacer(),
          _buildStatChip('Total Polled Votes', '$_totalPolledVotes'),
          const SizedBox(width: 8),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 12),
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

  Widget _buildCuIndicator(int cuIndex) {
    final connected = _cuConnected[cuIndex];
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: connected
              ? _success.withOpacity(0.18)
              : _white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: connected
                ? _success.withOpacity(0.5)
                : _white.withOpacity(0.2),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: connected ? _success : _textMuted,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              'CU-0${cuIndex + 1}',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: connected ? _success : _white.withOpacity(0.5),
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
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
  // Main content — 50/50 split with LayoutBuilder
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildMainContent() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.maxHeight;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // LEFT HALF — two equal SIDE-BY-SIDE vertical sections
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // LEFT-LEFT: Candidate Information
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: _buildCandidateInfoPanel(availableHeight),
                      ),
                    ),
                    // LEFT-RIGHT: Cumulative Results
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _buildCumulativeResultsPanel(availableHeight),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // RIGHT HALF: 2×2 CU grid
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: _buildCuGrid(availableHeight),
              ),
            ),
          ],
        );
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TOP-LEFT: Candidate Information Panel
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCandidateInfoPanel(double availableHeight) {
    final fontSize = (availableHeight * 0.015).clamp(10.0, 14.0);
    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primary, width: 2),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: const BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.how_to_vote_rounded, size: 15, color: _white),
                const SizedBox(width: 7),
                const Text(
                  'Candidate Information',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _white,
                    letterSpacing: 0.2,
                  ),
                ),
                if (_constituencyCandidates.isNotEmpty) ...[
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_constituencyCandidates.length} candidates',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Body
          Expanded(
            child: _constituencyCandidates.isEmpty
                ? _buildEmptyState(
                    'Waiting for Constituency data...',
                    Icons.hourglass_empty_rounded,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 8,
                    ),
                    itemCount: _constituencyCandidates.length,
                    itemBuilder: (context, index) {
                      final c = _constituencyCandidates[index];
                      return _buildCandidateInfoRow(c, index, fontSize);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateInfoRow(
    CandidateInfo candidate,
    int index,
    double fontSize,
  ) {
    Widget symbolWidget;
    if (candidate.symbolPath.isNotEmpty) {
      try {
        symbolWidget = ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Image.file(
            File(candidate.symbolPath),
            width: 36,
            height: 36,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.image_not_supported_rounded,
              size: 28,
              color: _textMuted,
            ),
          ),
        );
      } catch (_) {
        symbolWidget = const Icon(
          Icons.image_not_supported_rounded,
          size: 28,
          color: _textMuted,
        );
      }
    } else {
      symbolWidget = const Icon(
        Icons.how_to_vote_outlined,
        size: 28,
        color: _textMuted,
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.6) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            alignment: Alignment.centerLeft,
            child: Text(
              '${candidate.number}',
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: _primary,
              ),
            ),
          ),
          const SizedBox(width: 6),
          symbolWidget,
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              candidate.name,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BOTTOM-LEFT: Cumulative Results Table
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCumulativeResultsPanel(double availableHeight) {
    final rowHeight = (availableHeight * 0.03).clamp(28.0, 42.0);

    // Build ordered candidate list
    final List<String> orderedKeys = [];
    // First add from constituency (using CAND-X key ordering)
    for (final c in _constituencyCandidates) {
      final key = 'CAND-${c.number}';
      if (!orderedKeys.contains(key)) orderedKeys.add(key);
    }
    // Then add any from _candidateOrder that aren't already included
    for (final key in _candidateOrder) {
      if (!orderedKeys.contains(key)) orderedKeys.add(key);
    }

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primaryLight, width: 2),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: const BoxDecoration(
              color: _primaryLight,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.bar_chart_rounded, size: 15, color: _white),
                SizedBox(width: 7),
                Text(
                  'Cumulative Results',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _white,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          // Table header row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: _headerLight,
              border: Border(bottom: BorderSide(color: _border, width: 1)),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 90,
                  child: Text(
                    'CANDIDATE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'VOTES',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Table rows
          Expanded(
            child: orderedKeys.isEmpty
                ? _buildEmptyState(
                    'No results yet...',
                    Icons.hourglass_empty_rounded,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    itemCount: orderedKeys.length,
                    itemBuilder: (context, index) {
                      final key = orderedKeys[index];
                      // Extract number from CAND-X
                      final numStr = key.startsWith('CAND-')
                          ? key.substring(5)
                          : key;
                      final votes = _cumulativeData[key] ?? 0;
                      return _buildCumulativeRow(
                        numStr,
                        votes,
                        index,
                        rowHeight,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCumulativeRow(
    String candNum,
    int votes,
    int index,
    double rowHeight,
  ) {
    return Container(
      height: rowHeight,
      margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.5) : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              candNum,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$votes',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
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
  // RIGHT HALF: 2×2 CU Grid
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCuGrid(double availableHeight) {
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 4, bottom: 4),
                  child: _buildCuPanel(0, 'CU-01', availableHeight),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: _buildCuPanel(1, 'CU-02', availableHeight),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 4, top: 4),
                  child: _buildCuPanel(2, 'CU-03', availableHeight),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, top: 4),
                  child: _buildCuPanel(3, 'CU-04', availableHeight),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCuPanel(int cuIndex, String label, double availableHeight) {
    final connected = _cuConnected[cuIndex];
    final candKey = _cuCurrentCandidate[cuIndex];
    final votes = _cuCurrentVotes[cuIndex];
    final preLines = _cuPreDataLines[cuIndex];

    final candFontSize = (availableHeight * 0.055).clamp(28.0, 52.0);
    final votesFontSize = (availableHeight * 0.045).clamp(24.0, 46.0);

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: connected ? _success : _border,
          width: connected ? 2.5 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: connected
                ? _success.withOpacity(0.12)
                : Colors.black.withOpacity(0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: connected ? _primary : _primarySoft,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.device_hub_rounded,
                  size: 13,
                  color: connected ? _white.withOpacity(0.8) : _textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: connected ? _white : _textSecondary,
                    letterSpacing: 0.3,
                  ),
                ),
                const Spacer(),
                // Connection dot
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: connected ? _success : _textMuted.withOpacity(0.5),
                    shape: BoxShape.circle,
                    boxShadow: connected
                        ? [
                            BoxShadow(
                              color: _success.withOpacity(0.6),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  connected ? 'Connected' : 'Disconnected',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: connected ? _success : _textMuted.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
          // Body
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: candKey != null
                    ? _buildCuPanelCandidateDisplay(
                        candKey,
                        votes,
                        candFontSize,
                        votesFontSize,
                      )
                    : preLines.isNotEmpty
                    ? _buildCuPanelPreDataDisplay(preLines)
                    : _buildCuPanelWaiting(connected),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCuPanelCandidateDisplay(
    String candKey,
    int? votes,
    double candFontSize,
    double votesFontSize,
  ) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          candKey,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: candFontSize,
            fontWeight: FontWeight.w900,
            color: _textPrimary,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          decoration: BoxDecoration(
            color: _primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _primary.withOpacity(0.25), width: 2),
          ),
          child: Text(
            '${votes ?? 0}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: votesFontSize,
              fontWeight: FontWeight.w900,
              color: _primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCuPanelPreDataDisplay(List<String> lines) {
    final lastLine = lines.last;
    return Text(
      lastLine,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: _textSecondary,
      ),
    );
  }

  Widget _buildCuPanelWaiting(bool connected) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          connected ? Icons.hourglass_top_rounded : Icons.device_hub_rounded,
          size: 36,
          color: _textMuted.withOpacity(0.35),
        ),
        const SizedBox(height: 10),
        Text(
          connected ? 'Waiting...' : 'Connecting...',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            color: _textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
