import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'dart:convert';
import '../database/database.dart';
import '../services/counting_service.dart';
import 'package:drift/drift.dart' hide Column;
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

  // ── Service ───────────────────────────────────────────────────────────────
  final CountingService _countingService = CountingService();
  StreamSubscription<List<String>>? _connectionSub;
  StreamSubscription<CountDataEvent>? _dataSub;

  // ── State that was previously driven by raw sockets ───────────────────────
  // Control unit IPs are now discovered dynamically when units connect.
  final List<String> _controlUnitIps = [];

  final Map<String, String> _controlUnitSerialNumbers = {};
  final Map<String, List<String>> _controlUnitCandidateOrder = {};
  final Map<String, Map<String, int>> _controlUnitCandidateVotes = {};
  List<String> _aggregateCandidateOrder = [];
  final Map<String, bool> _connectionStatus = {};

  int _currentRound = 1;
  String _acAsNumber = "001";
  String _pcNumber = "001";

  Timer? _uiRefreshTimer;

  // ── Auto-scroll state (unchanged) ────────────────────────────────────────
  int _candidateTableScrollIndex = 0;
  Timer? _candidateTableScrollTimer;
  DateTime? _lastDataReceivedTime;
  bool _isCandidateTableAutoScrolling = false;

  final Map<String, DateTime?> _controlUnitLastDataTime = {};
  final Map<String, int> _controlUnitScrollIndex = {};
  final Map<String, Timer?> _controlUnitScrollTimers = {};
  final Map<String, bool> _isControlUnitAutoScrolling = {};

  static const int _controlUnitDisplayLimit = 10;
  static const int _candidateTableDisplayLimit = 16;
  static const int _candidatesPerColumn = 8;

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

  // ─────────────────────────────────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _startService();
    _startUiRefreshTimer();
    _startAutoScrollMonitoring();
  }

  Future<void> _startService() async {
    // Subscribe BEFORE starting so the first connection is never missed
    _connectionSub =
        _countingService.connectionStream.listen(_onConnectionChanged);
    _dataSub = _countingService.dataStream.listen(_onDataEvent);

    await _countingService.startServer();
  }

  // ── Called when a unit connects or disconnects ────────────────────────────
  void _onConnectionChanged(List<String> connectedIps) {
    if (!mounted) return;
    setState(() {
      // Add new IPs
      for (final ip in connectedIps) {
        if (!_controlUnitIps.contains(ip)) {
          _controlUnitIps.add(ip);
          _connectionStatus[ip] = true;
          _controlUnitCandidateOrder[ip] = [];
          _controlUnitCandidateVotes[ip] = {};
          _controlUnitLastDataTime[ip] = null;
          _controlUnitScrollIndex[ip] = 0;
          _isControlUnitAutoScrolling[ip] = false;
        } else {
          _connectionStatus[ip] = true;
        }
      }
      // Mark disconnected IPs (keep slot stable, last frame frozen)
      for (final ip in _controlUnitIps) {
        if (!connectedIps.contains(ip)) {
          _connectionStatus[ip] = false;
        }
      }
    });
  }

  // ── Called for every parsed data line from any control unit ──────────────
  Future<void> _onDataEvent(CountDataEvent event) async {
    if (!mounted) return;

    _lastDataReceivedTime = DateTime.now();
    _controlUnitLastDataTime[event.ip] = DateTime.now();

    _stopCandidateTableAutoScroll();
    _stopControlUnitAutoScroll(event.ip);

    switch (event.type) {
      // ── SLNUM ─────────────────────────────────────────────────────────
      case CountDataType.serialNumber:
        if (mounted) {
          setState(() => _controlUnitSerialNumbers[event.ip] = event.key);
        }
        debugPrint('✅ SLNUM [${event.ip}]: ${event.key}');

      // ── Vote ──────────────────────────────────────────────────────────
      case CountDataType.vote:
        if (mounted) {
          setState(() {
            final ip = event.ip;
            _controlUnitCandidateOrder[ip] ??= [];
            _controlUnitCandidateVotes[ip] ??= {};

            _controlUnitCandidateOrder[ip]!.remove(event.key);
            _controlUnitCandidateOrder[ip]!.insert(0, event.key);
            _controlUnitCandidateVotes[ip]![event.key] = event.value;

            _aggregateCandidateOrder.remove(event.key);
            _aggregateCandidateOrder.insert(0, event.key);
          });
        }

        // Persist to database
        try {
          await _database.insertControlUnitResult(
            ControlUnitResultsCompanion.insert(
              controlUnitIp: event.ip,
              roundNumber: _currentRound,
              candidateName: event.key,
              voteCount: event.value,
              timestamp: DateTime.now(),
            ),
          );
          debugPrint('💾 Saved: ${event.ip} → ${event.key}: ${event.value}');
        } catch (e) {
          debugPrint('❌ Database error: $e');
        }

      // ── END ───────────────────────────────────────────────────────────
      case CountDataType.end:
        debugPrint('🔌 END received from ${event.ip}');
        // No action needed — service already cleaned up the socket
        break;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Timers (unchanged from original)
  // ─────────────────────────────────────────────────────────────────────────

  void _startUiRefreshTimer() {
    _uiRefreshTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _refreshDataFromDatabase();
    });
  }

  void _startAutoScrollMonitoring() {
    Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final now = DateTime.now();

      if (_lastDataReceivedTime != null) {
        final elapsed = now.difference(_lastDataReceivedTime!).inSeconds;
        elapsed > 10
            ? _startCandidateTableAutoScroll()
            : _stopCandidateTableAutoScroll();
      }

      for (final ip in _controlUnitIps) {
        final last = _controlUnitLastDataTime[ip];
        if (last != null) {
          final elapsed = now.difference(last).inSeconds;
          elapsed > 10
              ? _startControlUnitAutoScroll(ip)
              : _stopControlUnitAutoScroll(ip);
        }
      }
    });
  }

  void _startCandidateTableAutoScroll() {
    if (_candidateTableScrollTimer?.isActive ?? false) return;
    _candidateTableScrollIndex = 0;
    _isCandidateTableAutoScrolling = true;
    _candidateTableScrollTimer =
        Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final total = _aggregateCandidateOrder.length;
      if (total > _candidateTableDisplayLimit) {
        setState(() {
          int next = _candidateTableScrollIndex + _candidateTableDisplayLimit;
          _candidateTableScrollIndex = next >= total ? 0 : next;
        });
      }
    });
  }

  void _stopCandidateTableAutoScroll() {
    _candidateTableScrollTimer?.cancel();
    _candidateTableScrollTimer = null;
    _isCandidateTableAutoScrolling = false;
    if (mounted) setState(() => _candidateTableScrollIndex = 0);
  }

  void _startControlUnitAutoScroll(String ip) {
    if (_controlUnitScrollTimers[ip]?.isActive ?? false) return;
    _controlUnitScrollIndex[ip] = 0;
    _isControlUnitAutoScrolling[ip] = true;
    _controlUnitScrollTimers[ip] =
        Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final order = _controlUnitCandidateOrder[ip] ?? [];
      if (order.length > _controlUnitDisplayLimit) {
        setState(() {
          int next =
              (_controlUnitScrollIndex[ip] ?? 0) + _controlUnitDisplayLimit;
          _controlUnitScrollIndex[ip] = next >= order.length ? 0 : next;
        });
      }
    });
  }

  void _stopControlUnitAutoScroll(String ip) {
    _controlUnitScrollTimers[ip]?.cancel();
    _controlUnitScrollTimers[ip] = null;
    _isControlUnitAutoScrolling[ip] = false;
    if (mounted) setState(() => _controlUnitScrollIndex[ip] = 0);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Database refresh (unchanged)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _refreshDataFromDatabase() async {
    try {
      final allResults = await (_database.select(_database.controlUnitResults)
            ..orderBy([(t) => OrderingTerm.desc(t.timestamp)]))
          .get();

      final currentRoundResults =
          await (_database.select(_database.controlUnitResults)
                ..where((tbl) => tbl.roundNumber.equals(_currentRound))
                ..orderBy([(t) => OrderingTerm.desc(t.timestamp)]))
              .get();

      final Map<String, List<String>> orderedCandidatesPerCU = {};
      final Map<String, Set<String>> seenCandidatesPerCU = {};
      final List<String> aggregateOrder = [];

      for (final result in allResults) {
        final ip = result.controlUnitIp;
        seenCandidatesPerCU[ip] ??= {};
        orderedCandidatesPerCU[ip] ??= [];
        if (!seenCandidatesPerCU[ip]!.contains(result.candidateName)) {
          seenCandidatesPerCU[ip]!.add(result.candidateName);
          orderedCandidatesPerCU[ip]!.add(result.candidateName);
        }
        if (!aggregateOrder.contains(result.candidateName)) {
          aggregateOrder.add(result.candidateName);
        }
      }

      final Map<String, Map<String, int>> currentRoundVotesPerCU = {};
      for (final result in currentRoundResults) {
        final ip = result.controlUnitIp;
        currentRoundVotesPerCU[ip] ??= {};
        if (!currentRoundVotesPerCU[ip]!.containsKey(result.candidateName)) {
          currentRoundVotesPerCU[ip]![result.candidateName] = result.voteCount;
        }
      }

      if (mounted) {
        setState(() {
          for (final ip in _controlUnitIps) {
            _controlUnitCandidateOrder[ip] = orderedCandidatesPerCU[ip] ?? [];
            _controlUnitCandidateVotes[ip] = {
              for (final c in (_controlUnitCandidateOrder[ip] ?? []))
                c: currentRoundVotesPerCU[ip]?[c] ?? 0
            };
          }
          _aggregateCandidateOrder = aggregateOrder;
        });
      }
    } catch (e) {
      debugPrint('❌ Refresh error: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Dialogs / actions (unchanged)
  // ─────────────────────────────────────────────────────────────────────────

  void _handleProceedToNextRound() {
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
              const Text('Proceed to Next Round',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.3)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: _primarySofter,
                    borderRadius: BorderRadius.circular(10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(
                            fontSize: 15,
                            color: _textSecondary,
                            height: 1.5,
                            fontWeight: FontWeight.w500),
                        children: [
                          const TextSpan(text: 'You are about to proceed from '),
                          TextSpan(
                              text: 'Round $_currentRound',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _primary)),
                          const TextSpan(text: ' to '),
                          TextSpan(
                              text: 'Round ${_currentRound + 1}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _primary)),
                          const TextSpan(text: '.'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('This action will:',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary)),
                    const SizedBox(height: 8),
                    _buildBulletPoint(
                        'Reset all vote counts to zero for the new round'),
                    const SizedBox(height: 4),
                    _buildBulletPoint(
                        'Preserve all historical data from previous rounds'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: _border))),
                    child: const Text('Cancel',
                        style: TextStyle(
                            color: _textSecondary,
                            fontWeight: FontWeight.w600,
                            fontSize: 15)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      final newRound = _currentRound + 1;
                      setState(() => _currentRound = newRound);
                      await _refreshDataFromDatabase();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text('Proceeded to Round $newRound',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600)),
                          backgroundColor: _primary,
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ));
                      }
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        foregroundColor: _white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10))),
                    child: const Text('Proceed',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  void _handleRecount() {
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
              const Text('Recount All Control Units',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.3)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: _primarySofter,
                    borderRadius: BorderRadius.circular(10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(
                            fontSize: 15,
                            color: _textSecondary,
                            height: 1.5,
                            fontWeight: FontWeight.w500),
                        children: [
                          const TextSpan(text: 'You are about to reset all '),
                          const TextSpan(
                              text: '14 Control Units',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _primary)),
                          const TextSpan(text: ' for '),
                          TextSpan(
                              text: 'Round $_currentRound',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _primary)),
                          const TextSpan(text: '.'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('This action will:',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary)),
                    const SizedBox(height: 8),
                    _buildBulletPoint(
                        'Reset current round votes to zero for all units'),
                    const SizedBox(height: 4),
                    _buildBulletPoint(
                        'Keep total accumulated votes unchanged'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: _border))),
                    child: const Text('Cancel',
                        style: TextStyle(
                            color: _textSecondary,
                            fontWeight: FontWeight.w600,
                            fontSize: 15)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      try {
                        await _database.resetCurrentRoundVotes(_currentRound);
                        await _refreshDataFromDatabase();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: const Text(
                                'All Control Units have been reset',
                                style:
                                    TextStyle(fontWeight: FontWeight.w600)),
                            backgroundColor: _primary,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ));
                        }
                      } catch (e) {
                        debugPrint('❌ Recount error: $e');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        foregroundColor: _white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10))),
                    child: const Text('Recount All',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  void _handleControlUnitRecount(String ip) {
    final serialNumber = _controlUnitSerialNumbers[ip] ?? ip;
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
              Text('Recount $serialNumber',
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.3)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: _primarySofter,
                    borderRadius: BorderRadius.circular(10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(
                            fontSize: 15,
                            color: _textSecondary,
                            height: 1.5,
                            fontWeight: FontWeight.w500),
                        children: [
                          const TextSpan(text: 'You are about to reset '),
                          TextSpan(
                              text: serialNumber,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _primary)),
                          const TextSpan(text: ' for '),
                          TextSpan(
                              text: 'Round $_currentRound',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _primary)),
                          const TextSpan(text: '.'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('This action will:',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary)),
                    const SizedBox(height: 8),
                    _buildBulletPoint(
                        'Reset current round votes for this unit only'),
                    const SizedBox(height: 4),
                    _buildBulletPoint(
                        'Other control units will remain unchanged'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: _border))),
                    child: const Text('Cancel',
                        style: TextStyle(
                            color: _textSecondary,
                            fontWeight: FontWeight.w600,
                            fontSize: 15)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      try {
                        await _database.resetControlUnitVotes(
                            ip, _currentRound);
                        await _refreshDataFromDatabase();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('$serialNumber has been reset',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            backgroundColor: _primary,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ));
                        }
                      } catch (e) {
                        debugPrint('❌ Control Unit recount error: $e');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        foregroundColor: _white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10))),
                    child: const Text('Recount',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBulletPoint(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 7),
          width: 5,
          height: 5,
          decoration: BoxDecoration(
              color: _primary.withOpacity(0.5), shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: const TextStyle(
                  fontSize: 14, color: _textSecondary, height: 1.4)),
        ),
      ],
    );
  }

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
            description:
                'There is no voting data available to export. Please ensure that vote counting has been performed before attempting to export.',
          );
        }
        return;
      }

      List<List<dynamic>> csvData = [
        [
          'ID',
          'Control Unit IP',
          'Round Number',
          'Candidate Name',
          'Vote Count',
          'Timestamp'
        ],
      ];
      for (final row in allData) {
        csvData.add([
          row.id,
          row.controlUnitIp,
          row.roundNumber,
          row.candidateName,
          row.voteCount,
          DateFormat('yyyy-MM-dd HH:mm:ss').format(row.timestamp),
        ]);
      }

      final csv = const ListToCsvConverter().convert(csvData);
      final directory = await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final filePath =
          p.join(directory.path, 'election_data_$timestamp.csv');
      await File(filePath).writeAsString(csv);

      if (mounted) _showExportSuccessDialog(filePath, allData.length);
    } catch (e) {
      debugPrint('❌ Export error: $e');
      if (mounted) {
        _showExportDialog(
          icon: Icons.error_rounded,
          iconColor: _error,
          iconBgColor: _error.withOpacity(0.15),
          title: 'Export Failed',
          description:
              'An error occurred while exporting the data. Please try again.',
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
                decoration:
                    BoxDecoration(color: iconBgColor, shape: BoxShape.circle),
                child: Icon(icon, color: iconColor, size: 32),
              ),
              const SizedBox(height: 20),
              Text(title,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.3)),
              const SizedBox(height: 12),
              Text(description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 14, color: _textSecondary, height: 1.5)),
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
                      const Text('Error Details:',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _error)),
                      const SizedBox(height: 6),
                      Text(errorDetails,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _error.withOpacity(0.8))),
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
                          borderRadius: BorderRadius.circular(10))),
                  child: const Text('OK',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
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
                    shape: BoxShape.circle),
                child: Icon(Icons.check_circle_rounded,
                    color: _success, size: 36),
              ),
              const SizedBox(height: 20),
              const Text('Export Successful',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.3)),
              const SizedBox(height: 12),
              const Text(
                  'Your election data has been successfully exported to a CSV file.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14, color: _textSecondary, height: 1.5)),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: _primarySofter,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('File Location:',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _textMuted)),
                    const SizedBox(height: 6),
                    Text(filePath,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _primary)),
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
                    border: Border.all(color: _border)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Records Exported:',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary)),
                    Text('$recordCount',
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _primary)),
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
                          borderRadius: BorderRadius.circular(10))),
                  child: const Text('OK',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Dispose
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _uiRefreshTimer?.cancel();
    _candidateTableScrollTimer?.cancel();
    _connectionSub?.cancel();
    _dataSub?.cancel();
    for (final t in _controlUnitScrollTimers.values) t?.cancel();
    _countingService.dispose();
    _database.close();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build (entirely unchanged)
  // ─────────────────────────────────────────────────────────────────────────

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
              Expanded(child: _buildMainGrid()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderPanel() {
    return FutureBuilder<List<RoundWiseResult>>(
      future: _database.getRoundWiseResults(),
      builder: (context, roundSnapshot) {
        int currentRoundVotes = 0;
        if (roundSnapshot.hasData) {
          for (final r in roundSnapshot.data!) {
            if (r.roundNumber == _currentRound) currentRoundVotes += r.totalVotes;
          }
        }
        return FutureBuilder<List<TotalResult>>(
          future: _database.getTotalResults(),
          builder: (context, totalSnapshot) {
            int totalVotes = 0;
            if (totalSnapshot.hasData) {
              for (final r in totalSnapshot.data!) totalVotes += r.totalVotes;
            }
            return Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [_primary, _primaryDark]),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                      color: _primary.withOpacity(0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 8))
                ],
              ),
              child: Row(
                children: [
                  const Text('Result Display System',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _white,
                          letterSpacing: -0.5)),
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        color: _success.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border:
                            Border.all(color: _success.withOpacity(0.5))),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              color: _success,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                    color: _success.withOpacity(0.6),
                                    blurRadius: 6,
                                    spreadRadius: 2)
                              ]),
                        ),
                        const SizedBox(width: 6),
                        const Text('LIVE',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: _success,
                                letterSpacing: 0.5)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 32),
                  Container(
                      width: 1,
                      height: 40,
                      color: _white.withOpacity(0.2)),
                  const SizedBox(width: 28),
                  _buildLabeledValue('AC/AS No.', _acAsNumber),
                  const SizedBox(width: 24),
                  Container(
                      width: 1,
                      height: 40,
                      color: _white.withOpacity(0.2)),
                  const SizedBox(width: 24),
                  _buildLabeledValue('PC No.', _pcNumber),
                  const Spacer(),
                  _buildStatChip('Current Round', '$_currentRound'),
                  const SizedBox(width: 10),
                  _buildStatChip(
                      'Round $_currentRound Votes', '$currentRoundVotes'),
                  const SizedBox(width: 10),
                  _buildStatChip('Total', '$totalVotes'),
                  const SizedBox(width: 24),
                  Container(
                      width: 1,
                      height: 40,
                      color: _white.withOpacity(0.2)),
                  const SizedBox(width: 24),
                  _buildActionButton('Next Round', Icons.skip_next_rounded,
                      _handleProceedToNextRound),
                  const SizedBox(width: 10),
                  _buildActionButton(
                      'Recount', Icons.refresh_rounded, _handleRecount),
                  const SizedBox(width: 10),
                  _buildIconButton(
                      Icons.download_rounded, _handleExportData),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLabeledValue(String label, String value) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _white.withOpacity(0.6))),
        const SizedBox(height: 3),
        Text(value,
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: _white,
                letterSpacing: 0.5)),
      ],
    );
  }

  Widget _buildStatChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ]),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label:',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _textSecondary)),
          const SizedBox(width: 6),
          Text(value,
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: _primary)),
        ],
      ),
    );
  }

  Widget _buildActionButton(
      String label, IconData icon, VoidCallback onPressed) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
              color: _white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _white.withOpacity(0.25))),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: _white, size: 18),
              const SizedBox(width: 8),
              Text(label,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _white)),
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
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: _white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _white.withOpacity(0.25))),
          child: Icon(icon, color: _white, size: 20),
        ),
      ),
    );
  }

  Widget _buildMainGrid() {
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8, bottom: 8),
                  child: _buildCandidateSummaryCard(),
                ),
              ),
              for (int i = 0; i < 5; i++)
                Expanded(
                  child: Padding(
                    padding:
                        EdgeInsets.only(right: i < 4 ? 8 : 0, bottom: 8),
                    child: i < _controlUnitIps.length
                        ? _buildControlUnitCard(_controlUnitIps[i], i + 1)
                        : _buildEmptyUnitSlot(i + 1),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: [
              for (int i = 5; i < 14; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i < 13 ? 8 : 0),
                    child: i < _controlUnitIps.length
                        ? _buildControlUnitCard(_controlUnitIps[i], i + 1)
                        : _buildEmptyUnitSlot(i + 1),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyUnitSlot(int unitNumber) {
    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border, width: 1),
      ),
      child: Column(
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _primarySoft,
              borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(9), topRight: Radius.circular(9)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'CU-${unitNumber.toString().padLeft(2, '0')}',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _textSecondary),
                  ),
                ),
                Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                        color: _error, shape: BoxShape.circle)),
              ],
            ),
          ),
          const Expanded(
            child: Center(
              child: Text('Waiting...',
                  style: TextStyle(
                      fontSize: 12,
                      color: _textMuted,
                      fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlUnitCard(String ip, int unitNumber) {
    final isConnected = _connectionStatus[ip] ?? false;
    final serialNumber = _controlUnitSerialNumbers[ip] ??
        'CU-${unitNumber.toString().padLeft(2, '0')}';
    final candidateOrder = _controlUnitCandidateOrder[ip] ?? [];
    final candidateVotes = _controlUnitCandidateVotes[ip] ?? {};
    final isAutoScrolling = _isControlUnitAutoScrolling[ip] ?? false;
    final scrollIndex = _controlUnitScrollIndex[ip] ?? 0;

    List<String> displayOrder =
        isAutoScrolling ? candidateOrder.reversed.toList() : candidateOrder;

    List<MapEntry<String, int>> visibleCandidates;
    if (displayOrder.length > _controlUnitDisplayLimit) {
      final start = scrollIndex.clamp(0, displayOrder.length - 1);
      final end =
          (start + _controlUnitDisplayLimit).clamp(0, displayOrder.length);
      visibleCandidates = displayOrder
          .sublist(start, end)
          .map((n) => MapEntry(n, candidateVotes[n] ?? 0))
          .toList();
    } else {
      visibleCandidates = displayOrder
          .map((n) => MapEntry(n, candidateVotes[n] ?? 0))
          .toList();
    }

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: isConnected ? _primary.withOpacity(0.5) : _border,
            width: isConnected ? 1.5 : 1),
        boxShadow: [
          BoxShadow(
              color: isConnected
                  ? _primary.withOpacity(0.08)
                  : Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isConnected ? _primary : _primarySoft,
              borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(9),
                  topRight: Radius.circular(9)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    serialNumber,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isConnected ? _white : _textSecondary,
                        letterSpacing: 0.2),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () => _handleControlUnitRecount(ip),
                  child: Icon(Icons.refresh_rounded,
                      size: 14,
                      color:
                          isConnected ? _white.withOpacity(0.8) : _textMuted),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isConnected ? _success : _error,
                    shape: BoxShape.circle,
                    boxShadow: isConnected
                        ? [
                            BoxShadow(
                                color: _success.withOpacity(0.5),
                                blurRadius: 4,
                                spreadRadius: 1)
                          ]
                        : null,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: visibleCandidates.isEmpty
                ? Center(
                    child: Text(
                        isConnected ? 'Waiting...' : 'Offline',
                        style: TextStyle(
                            fontSize: 12,
                            color: _textMuted.withOpacity(0.7),
                            fontWeight: FontWeight.w600)),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 4),
                    child: Column(
                      children: List.generate(_controlUnitDisplayLimit,
                          (index) {
                        if (index >= visibleCandidates.length) {
                          return const Expanded(child: SizedBox());
                        }
                        return Expanded(
                          child: Container(
                            margin:
                                const EdgeInsets.symmetric(vertical: 1),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8),
                            decoration: BoxDecoration(
                              color: index.isEven
                                  ? _bgCardAlt
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    visibleCandidates[index].key,
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: _textPrimary),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '${visibleCandidates[index].value}',
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: _primary),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateSummaryCard() {
    return FutureBuilder<List<RoundWiseResult>>(
      future: _database.getRoundWiseResults(),
      builder: (context, roundSnapshot) {
        final Map<String, int> currentRoundVotes = {};
        if (roundSnapshot.hasData) {
          for (final r in roundSnapshot.data!) {
            if (r.roundNumber == _currentRound) {
              currentRoundVotes[r.candidateName] = r.totalVotes;
            }
          }
        }
        return FutureBuilder<List<TotalResult>>(
          future: _database.getTotalResults(),
          builder: (context, totalSnapshot) {
            final Map<String, int> totalVotesMap = {};
            if (totalSnapshot.hasData) {
              for (final r in totalSnapshot.data!) {
                totalVotesMap[r.candidateName] = r.totalVotes;
              }
            }

            List<String> orderedCandidates = _isCandidateTableAutoScrolling
                ? _aggregateCandidateOrder.reversed.toList()
                : _aggregateCandidateOrder;

            final total = orderedCandidates.length;
            final start =
                _candidateTableScrollIndex.clamp(0, total > 0 ? total - 1 : 0);
            final end =
                (start + _candidateTableDisplayLimit).clamp(0, total);
            final visibleCandidates =
                start < total ? orderedCandidates.sublist(start, end) : [];

            final col1 = visibleCandidates.take(_candidatesPerColumn).toList();
            final col2 = visibleCandidates
                .skip(_candidatesPerColumn)
                .take(_candidatesPerColumn)
                .toList();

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
                      spreadRadius: 2),
                  BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4)),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: const BoxDecoration(
                        color: _primary,
                        borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(9),
                            topRight: Radius.circular(9))),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Total Votes Polled – Candidate-wise',
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: _white,
                                letterSpacing: 0.2)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: const BoxDecoration(
                        color: _headerLight,
                        border: Border(
                            bottom: BorderSide(color: _border, width: 1))),
                    child: Row(
                      children: [
                        Expanded(child: _buildColumnHeader()),
                        Container(
                            width: 1,
                            height: 18,
                            margin:
                                const EdgeInsets.symmetric(horizontal: 8),
                            color: _primaryLight.withOpacity(0.3)),
                        Expanded(child: _buildColumnHeader()),
                      ],
                    ),
                  ),
                  Expanded(
                    child: visibleCandidates.isEmpty
                        ? const Center(
                            child: Text('No votes yet',
                                style: TextStyle(
                                    fontSize: 14,
                                    color: _textMuted,
                                    fontWeight: FontWeight.w600)),
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: _buildCandidateColumn(
                                    col1.cast<String>(),
                                    currentRoundVotes,
                                    totalVotesMap,
                                    start),
                              ),
                              Container(width: 1, color: _border),
                              Expanded(
                                child: _buildCandidateColumn(
                                    col2.cast<String>(),
                                    currentRoundVotes,
                                    totalVotesMap,
                                    start + _candidatesPerColumn),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildColumnHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text('#',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _primary.withOpacity(0.7))),
          ),
          Expanded(
            child: Text('Name',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _primary.withOpacity(0.9))),
          ),
          Expanded(
            child: Text('Round $_currentRound',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _primary.withOpacity(0.7))),
          ),
          Expanded(
            child: Text('Total',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _primary.withOpacity(0.9))),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateColumn(
    List<String> candidates,
    Map<String, int> currentRoundVotes,
    Map<String, int> totalVotesMap,
    int startIndex,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final rowHeight = constraints.maxHeight / _candidatesPerColumn;
          return Column(
            children: List.generate(_candidatesPerColumn, (index) {
              if (index >= candidates.length) {
                return SizedBox(
                  height: rowHeight,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 1.5),
                    decoration: BoxDecoration(
                      color: index.isEven
                          ? _bgCardAlt.withOpacity(0.5)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }

              final name = candidates[index];
              final roundVotes = currentRoundVotes[name] ?? 0;
              final totalVotes = totalVotesMap[name] ?? 0;
              final displayIndex = startIndex + index + 1;

              return SizedBox(
                height: rowHeight,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 1.5),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: index.isEven
                        ? _bgCardAlt.withOpacity(0.6)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text('$displayIndex.',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _textMuted)),
                      ),
                      Expanded(
                        child: Text(name,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _textPrimary),
                            overflow: TextOverflow.ellipsis),
                      ),
                      Expanded(
                        child: Text('$roundVotes',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _primaryLight)),
                      ),
                      Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                                color: _primary.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(6)),
                            child: Text('$totalVotes',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: _primary)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
