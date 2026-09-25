import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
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

  //  Service 
  final CountingService _countingService = CountingService();
  StreamSubscription<List<String>>? _connectionSub;
  StreamSubscription<CountDataEvent>? _dataSub;

  //  CU connection state 
  String? _cuId;          // CU ID / serial number (from SLNUM)
  String? _cuIp;          // CU IP address
  bool _cuConnected = false;

  //  Round / display state 
  // pendingRound: the last round whose data has been received & stored in DB.
  // displayedRound: the round currently shown on screen (one behind pending).
  // Both are loaded from / persisted to the AppState DB table.
  int _pendingRound = 0;
  int _displayedRound = 0;

  //  Displayed data (populated on START click) 
  // CU result for the currently displayed round.
  List<ControlUnitResult> _displayedRoundData = [];
  // Cumulative candidate â†’ votes (rounds 1..displayedRound).
  Map<String, int> _cumulativeData = {};
  // Sorted candidate names for display (alphabetical or by insertion order).
  List<String> _candidateNames = [];

  //  In-progress round data buffer 
  // Tracks whether we are currently receiving a new round's data (SLNUM -> data -> END).
  int _receivingRound = 0;

  //  Header stats  
  String _acAsNumber = "001";
  String _pcNumber = "001";

  //  Auto-scroll state 
  int _candidateScrollIndex = 0;
  Timer? _candidateScrollTimer;
  DateTime? _lastDataReceivedTime;
  bool _isCandidateAutoScrolling = false;

  static const int _candidateDisplayLimit = 16;
  static const int _candidatesPerColumn = 8;

  //  Theme (unchanged from original) 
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
  static const Color _warning = Color(0xFFD97706);

  // 
  // Lifecycle
  // 

  @override
  void initState() {
    super.initState();
    _loadPersistedState();
    _startService();
    _startAutoScrollMonitoring();
  }

  /// Load persisted round / display state from DB on startup.
  Future<void> _loadPersistedState() async {
    try {
      final state = await _database.getOrCreateAppState();
      final highestStored = await _database.getHighestStoredRound();

      // Sanity-check: persisted pendingRound should not exceed highest stored.
      final pending = state.pendingRound.clamp(0, highestStored);
      final displayed = state.displayedRound.clamp(0, pending);

      if (!mounted) return;

      // Pre-compute receiving round: start one above pending (will be set
      // correctly when a new SLNUM comes in).
      _receivingRound = pending + 1;

      setState(() {
        _pendingRound = pending;
        _displayedRound = displayed;
      });

      // If we have a displayed round (e.g. app restarted mid-session), reload it.
      if (displayed > 0) {
        await _refreshDisplayedData();
      }
    } catch (e) {
      debugPrint('âŒ State load error: $e');
    }
  }

  Future<void> _startService() async {
    _connectionSub =
        _countingService.connectionStream.listen(_onConnectionChanged);
    _dataSub = _countingService.dataStream.listen(_onDataEvent);
    await _countingService.startServer();
  }

  //  Called when a CU connects or disconnects 
  void _onConnectionChanged(List<String> connectedIps) {
    if (!mounted) return;
    setState(() {
      if (connectedIps.isNotEmpty) {
        _cuIp = connectedIps.first;
        _cuConnected = true;
      } else {
        _cuConnected = false;
        // Keep _cuId and _cuIp for display purposes even after disconnect.
      }
    });
  }

  //  Called for every parsed data line from the CU 
  Future<void> _onDataEvent(CountDataEvent event) async {
    if (!mounted) return;

    _lastDataReceivedTime = DateTime.now();
    _stopCandidateAutoScroll();

    switch (event.type) {
      //  SLNUM â†’ marks the start of a new round transmission 
      case CountDataType.serialNumber:
        final cuId = event.key.trim();
        if (cuId.isEmpty) return;

        // Determine what round this transmission belongs to.
        // The CU sends one full round per transmission (SLNUMâ€¦dataâ€¦END).
        // We store this as _pendingRound + 1 (the next unreceived round).
        final nextRound = _pendingRound + 1;
        _receivingRound = nextRound;

        if (mounted) {
          setState(() {
            _cuId = cuId;
            _cuIp ??= event.ip;
          });
        }
        debugPrint('âœ… SLNUM [${event.ip}]: $cuId â†’ receiving round $nextRound');
        break;

      //  Candidate vote 
      case CountDataType.vote:
        final ip = event.ip;
        final candidateName = event.key.trim();
        final votes = event.value;
        if (candidateName.isEmpty || _receivingRound <= 0) return;

        // Determine CU identifier: prefer serial number, fall back to IP.
        final cuIdentifier = (_cuId?.isNotEmpty == true) ? _cuId! : ip;

        // Persist immediately (upsert prevents duplicates).
        try {
          await _database.upsertControlUnitResult(
            controlUnitIp: cuIdentifier,
            roundNumber: _receivingRound,
            candidateName: candidateName,
            voteCount: votes,
          );
        } catch (e) {
          debugPrint('âŒ DB upsert error: $e');
        }
        break;

      //  END â†’ round transmission complete 
      case CountDataType.end:
        if (_receivingRound <= 0) return;

        // Only advance pendingRound if this is truly the next expected round.
        if (_receivingRound > _pendingRound) {
          final newPending = _receivingRound;
          setState(() => _pendingRound = newPending);
          try {
            await _database.updateAppState(pendingRound: newPending);
          } catch (e) {
            debugPrint('âŒ DB state update error: $e');
          }
          debugPrint('âœ… Round $newPending received and stored. Awaiting START.');
        }
        _receivingRound = _pendingRound + 1;
        break;
    }
  }

  // 
  // START button handler (one-round delay logic)
  // 

  Future<void> _handleStartClicked() async {
    // START is meaningful only when there is a pending round ahead of what
    // is currently displayed.
    if (_pendingRound <= 0) {
      // Nothing received yet.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('No round data received yet. Waiting for CU.',
              style: TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor: _warning,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
      return;
    }

    final roundToDisplay = _pendingRound;

    if (roundToDisplay <= _displayedRound) {
      // START clicked again with no new data.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Round $_displayedRound already displayed. Waiting for next round.',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor: _warning,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
      return;
    }

    // Advance displayedRound by exactly one (one-round delay pattern).
    // If multiple rounds have accumulated (e.g. app was restarted), we
    // still advance one at a time on each START click.
    final newDisplayed = _displayedRound + 1;

    setState(() => _displayedRound = newDisplayed);

    try {
      await _database.updateAppState(displayedRound: newDisplayed);
    } catch (e) {
      debugPrint('âŒ DB state update error: $e');
    }

    await _refreshDisplayedData();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Displaying Round $newDisplayed',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: _primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  // 
  // Refresh displayed data from DB
  // 

  Future<void> _refreshDisplayedData() async {
    if (_displayedRound <= 0) {
      if (mounted) {
        setState(() {
          _displayedRoundData = [];
          _cumulativeData = {};
          _candidateNames = [];
        });
      }
      return;
    }
    try {
      final roundData = await _database.getResultsForRound(_displayedRound);
      final cumulative = await _database.getCumulativeResults(_displayedRound);

      // Build sorted candidate name list from cumulative data.
      final names = cumulative.keys.toList()..sort();

      if (mounted) {
        setState(() {
          _displayedRoundData = roundData;
          _cumulativeData = cumulative;
          _candidateNames = names;
        });
      }
    } catch (e) {
      debugPrint('âŒ Refresh display error: $e');
    }
  }

  // 
  // Hard Reset
  // 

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
              const Text('Hard Reset',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.3)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: _error.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _error.withOpacity(0.25))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                        'This will permanently erase all counting data and reset the system to its initial state.',
                        style: TextStyle(
                            fontSize: 15,
                            color: _textSecondary,
                            height: 1.5,
                            fontWeight: FontWeight.w500)),
                    const SizedBox(height: 14),
                    const Text('This action will:',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary)),
                    const SizedBox(height: 8),
                    _buildBulletPoint('Delete all stored round data'),
                    const SizedBox(height: 4),
                    _buildBulletPoint('Reset displayed and pending rounds to zero'),
                    const SizedBox(height: 4),
                    _buildBulletPoint('Allow fresh counting to begin from Round 1'),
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
                      await _performHardReset();
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _error,
                        foregroundColor: _white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10))),
                    child: const Text('Hard Reset',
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

  Future<void> _performHardReset() async {
    try {
      await _database.hardReset();
      if (!mounted) return;
      setState(() {
        _pendingRound = 0;
        _displayedRound = 0;
        _receivingRound = 1;
        _displayedRoundData = [];
        _cumulativeData = {};
        _candidateNames = [];
        _cuId = null;
        _cuIp = null;
        _cuConnected = false;
        _lastDataReceivedTime = null;
        _candidateScrollIndex = 0;
      });
      // Reset the CountingService in-memory state for the new session.
      _countingService.resetInMemoryState();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Hard reset complete. Ready for Round 1.',
              style: TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor: _success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    } catch (e) {
      debugPrint('âŒ Hard reset error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Hard reset failed: $e',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          backgroundColor: _error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    }
  }

  // 
  // Auto-scroll helpers (kept from original, adapted for single candidate list)
  // 

  void _startAutoScrollMonitoring() {
    Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lastDataReceivedTime != null) {
        final elapsed =
            DateTime.now().difference(_lastDataReceivedTime!).inSeconds;
        elapsed > 10
            ? _startCandidateAutoScroll()
            : _stopCandidateAutoScroll();
      }
    });
  }

  void _startCandidateAutoScroll() {
    if (_candidateScrollTimer?.isActive ?? false) return;
    _candidateScrollIndex = 0;
    _isCandidateAutoScrolling = true;
    _candidateScrollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final total = _candidateNames.length;
      if (total > _candidateDisplayLimit) {
        setState(() {
          int next = _candidateScrollIndex + _candidateDisplayLimit;
          _candidateScrollIndex = next >= total ? 0 : next;
        });
      }
    });
  }

  void _stopCandidateAutoScroll() {
    _candidateScrollTimer?.cancel();
    _candidateScrollTimer = null;
    _isCandidateAutoScrolling = false;
    if (mounted) setState(() => _candidateScrollIndex = 0);
  }

  // 
  // Export
  // 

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
        ['ID', 'Control Unit', 'Round Number', 'Candidate Name', 'Vote Count', 'Timestamp'],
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
      final filePath = p.join(directory.path, 'election_data_$timestamp.csv');
      await File(filePath).writeAsString(csv);

      if (mounted) _showExportSuccessDialog(filePath, allData.length);
    } catch (e) {
      debugPrint('âŒ Export error: $e');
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

  // 
  // Shared helpers
  // 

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

  // 
  // Dispose
  // 

  @override
  void dispose() {
    _candidateScrollTimer?.cancel();
    _connectionSub?.cancel();
    _dataSub?.cancel();
    _countingService.dispose();
    _database.close();
    super.dispose();
  }

  // 
  // Build
  // 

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

  // 
  // Header panel
  // 

  Widget _buildHeaderPanel() {
    final int totalVotes = _cumulativeData.values.fold(0, (a, b) => a + b);
    final roundVotes = _displayedRoundData.fold(0, (sum, r) => sum + r.voteCount);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
                color: _success.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _success.withOpacity(0.5))),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      color: _cuConnected ? _success : _error,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: (_cuConnected ? _success : _error)
                                .withOpacity(0.6),
                            blurRadius: 6,
                            spreadRadius: 2)
                      ]),
                ),
                const SizedBox(width: 6),
                Text(_cuConnected ? 'LIVE' : 'OFFLINE',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _cuConnected ? _success : _error,
                        letterSpacing: 0.5)),
              ],
            ),
          ),
          const SizedBox(width: 32),
          Container(width: 1, height: 40, color: _white.withOpacity(0.2)),
          const SizedBox(width: 28),
          _buildLabeledValue('AC/AS No.', _acAsNumber),
          const SizedBox(width: 24),
          Container(width: 1, height: 40, color: _white.withOpacity(0.2)),
          const SizedBox(width: 24),
          _buildLabeledValue('PC No.', _pcNumber),
          const Spacer(),
          if (_cuId != null) ...[
            _buildStatChip('CU', _cuId!),
            const SizedBox(width: 10),
          ],
          _buildStatChip('Received', _pendingRound > 0 ? 'R$_pendingRound' : '0'),
          const SizedBox(width: 10),
          _buildStatChip(
              'Displaying', _displayedRound > 0 ? 'R$_displayedRound' : '0'),
          const SizedBox(width: 10),
          _buildStatChip(
              'Round Votes', _displayedRound > 0 ? '$roundVotes' : '0'),
          const SizedBox(width: 10),
          _buildStatChip('Cumulative', '$totalVotes'),
          const SizedBox(width: 24),
          Container(width: 1, height: 40, color: _white.withOpacity(0.2)),
          const SizedBox(width: 24),
          // START button
          _buildActionButton(
              'START', Icons.play_arrow_rounded, _handleStartClicked),
          const SizedBox(width: 10),
          // Hard Reset button
          _buildActionButton(
              'Hard Reset', Icons.restart_alt_rounded, _handleHardReset,
              color: _error.withOpacity(0.7)),
          const SizedBox(width: 10),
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
      String label, IconData icon, VoidCallback onPressed,
      {Color? color}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
              color: color ?? _white.withOpacity(0.15),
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

  // 
  // Main content â€” 50 / 50 split
  // 

  Widget _buildMainContent() {
    return Row(
      children: [
        // Left 50%: Cumulative candidate-wise results
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _buildCumulativeResultsCard(),
          ),
        ),
        // Right 50%: CU round result data
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: _buildCuResultCard(),
          ),
        ),
      ],
    );
  }

  // 
  // Left panel: Cumulative results
  // 

  Widget _buildCumulativeResultsCard() {
    final orderedCandidates = _isCandidateAutoScrolling
        ? _candidateNames.reversed.toList()
        : _candidateNames;

    final total = orderedCandidates.length;
    final start =
        _candidateScrollIndex.clamp(0, total > 0 ? total - 1 : 0);
    final end = (start + _candidateDisplayLimit).clamp(0, total);
    final visibleCandidates =
        start < total ? orderedCandidates.sublist(start, end) : <String>[];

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
          // Header
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
                color: _primary,
                borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(9),
                    topRight: Radius.circular(9))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Cumulative Results â€“ Candidate-wise',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _white,
                        letterSpacing: 0.2)),
                if (_displayedRound > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                        color: _white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(10)),
                    child: Text('Rounds 1â€“$_displayedRound',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _white)),
                  ),
                ],
              ],
            ),
          ),
          // Column headers
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
                color: _headerLight,
                border:
                    Border(bottom: BorderSide(color: _border, width: 1))),
            child: Row(
              children: [
                Expanded(child: _buildColumnHeader('Total Votes')),
                Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: _primaryLight.withOpacity(0.3)),
                Expanded(child: _buildColumnHeader('Total Votes')),
              ],
            ),
          ),
          // Data rows
          Expanded(
            child: _displayedRound <= 0
                ? _buildEmptyState(
                    'Press START to display results',
                    Icons.play_circle_outline_rounded)
                : visibleCandidates.isEmpty
                    ? _buildEmptyState(
                        'No data available', Icons.inbox_rounded)
                    : Row(
                        children: [
                          Expanded(
                            child: _buildCandidateColumn(
                                col1, _cumulativeData, start, showTotal: true),
                          ),
                          Container(width: 1, color: _border),
                          Expanded(
                            child: _buildCandidateColumn(
                                col2,
                                _cumulativeData,
                                start + _candidatesPerColumn,
                                showTotal: true),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  // 
  // Right panel: CU round result data
  // 

  Widget _buildCuResultCard() {
    // Build a map from the displayed round's CU data.
    final Map<String, int> cuRoundVotes = {};
    for (final row in _displayedRoundData) {
      cuRoundVotes[row.candidateName] =
          (cuRoundVotes[row.candidateName] ?? 0) + row.voteCount;
    }

    // CU result candidates: same order as cumulative for consistency.
    final candidates = _candidateNames;
    final col1 = candidates.take(_candidatesPerColumn).toList();
    final col2 = candidates
        .skip(_candidatesPerColumn)
        .take(_candidatesPerColumn)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: _cuConnected ? _primary.withOpacity(0.6) : _border,
            width: _cuConnected ? 2 : 1),
        boxShadow: [
          BoxShadow(
              color: _cuConnected
                  ? _primary.withOpacity(0.12)
                  : Colors.black.withOpacity(0.05),
              blurRadius: 20,
              offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
                color: _cuConnected ? _primary : _primarySoft,
                borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(9),
                    topRight: Radius.circular(9))),
            child: Row(
              children: [
                Icon(Icons.device_hub_rounded,
                    size: 16,
                    color: _cuConnected
                        ? _white.withOpacity(0.8)
                        : _textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _cuId != null
                        ? 'Control Unit: $_cuId'
                        : 'Control Unit: Waiting...',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color:
                            _cuConnected ? _white : _textSecondary,
                        letterSpacing: 0.2),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_displayedRound > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                        color: _cuConnected
                            ? _white.withOpacity(0.15)
                            : _primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10)),
                    child: Text('Round $_displayedRound',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color:
                                _cuConnected ? _white : _primary)),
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
                                spreadRadius: 1)
                          ]
                        : null,
                  ),
                ),
              ],
            ),
          ),
          // Column headers
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
                color: _headerLight,
                border:
                    Border(bottom: BorderSide(color: _border, width: 1))),
            child: Row(
              children: [
                Expanded(
                    child: _buildColumnHeader(
                        _displayedRound > 0
                            ? 'Round $_displayedRound Votes'
                            : 'Votes')),
                Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: _primaryLight.withOpacity(0.3)),
                Expanded(
                    child: _buildColumnHeader(
                        _displayedRound > 0
                            ? 'Round $_displayedRound Votes'
                            : 'Votes')),
              ],
            ),
          ),
          // Data rows
          Expanded(
            child: _displayedRound <= 0
                ? _buildEmptyState(
                    _pendingRound > 0
                        ? 'Round $_pendingRound received. Press START to display.'
                        : 'Waiting for counting data...',
                    _pendingRound > 0
                        ? Icons.play_circle_outline_rounded
                        : Icons.hourglass_empty_rounded)
                : candidates.isEmpty
                    ? _buildEmptyState(
                        'No data available', Icons.inbox_rounded)
                    : Row(
                        children: [
                          Expanded(
                            child: _buildCandidateColumn(
                                col1, cuRoundVotes, 0,
                                showTotal: false),
                          ),
                          Container(width: 1, color: _border),
                          Expanded(
                            child: _buildCandidateColumn(
                                col2, cuRoundVotes, _candidatesPerColumn,
                                showTotal: false),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  // 
  // Shared table widgets
  // 

  Widget _buildColumnHeader(String votesLabel) {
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
            child: Text(votesLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _primary.withOpacity(0.7))),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateColumn(
    List<String> candidates,
    Map<String, int> votesMap,
    int startIndex, {
    required bool showTotal,
  }) {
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
              final votes = votesMap[name] ?? 0;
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
                        child: showTotal
                            ? Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: _primary.withOpacity(0.1),
                                      borderRadius:
                                          BorderRadius.circular(6)),
                                  child: Text('$votes',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          color: _primary)),
                                ),
                              )
                            : Text('$votes',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: _primaryLight)),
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

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 36, color: _textMuted.withOpacity(0.5)),
          const SizedBox(height: 12),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 14,
                  color: _textMuted,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}


