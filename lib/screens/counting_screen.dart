import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import '../app_config.dart';
import '../database/database.dart';
import '../services/cu_connection_service.dart';
import '../services/constituency_service.dart';
import '../services/form20_pdf_service.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class CountingScreen extends StatefulWidget {
  final List<String> allowedCuIds;

  const CountingScreen({super.key, this.allowedCuIds = const []});

  @override
  State<CountingScreen> createState() => _CountingScreenState();
}

enum _CuSessionState { pending, active, matched, mismatched }

class _CuSessionValidationRecord {
  final String cuId;
  final int? cuSlotIndex;
  final _CuSessionState state;
  final int? reportedTotal;
  final int candidateSum;

  const _CuSessionValidationRecord({
    required this.cuId,
    this.cuSlotIndex,
    required this.state,
    this.reportedTotal,
    this.candidateSum = 0,
  });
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
  final List<bool> _cuConnected = [false, false, false, false];
  final List<String?> _cuSlnum = [null, null, null, null];
  final List<List<String>> _cuPreDataLines = [[], [], [], []];
  final List<int> _cuCandidateCount = [0, 0, 0, 0];
  final List<bool?> _cuAuthorized = [null, null, null, null];
  final List<int?> _cuExpectedTotalPolled = [null, null, null, null];
  final List<bool> _cuHasEnded = [false, false, false, false];
  final List<bool> _cuUnauthorizedEnded = [false, false, false, false];

  // ── Per-CU Scroll Controllers & Live-Follow State ─────────────────────────
  final List<ScrollController> _cuScrollControllers = List.generate(
    4,
    (_) => ScrollController(),
  );
  final List<double> _cuLastRowHeights = [44.0, 44.0, 44.0, 44.0];
  final List<bool> _cuUserScrolling = [false, false, false, false];
  final List<Timer?> _cuScrollResumeTimers = List<Timer?>.filled(4, null);

  // ── Validation Tracking Across All 10 Allowed CU IDs & 4 Slots ────────────
  final Map<String, _CuSessionValidationRecord> _sessionCuRecords = {};
  bool _validationDialogShownForBatch = false;
  bool _isValidationDialogOpen = false;

  // ── Cumulative (from DB) ───────────────────────────────────────────────────
  Map<String, int> _cumulativeData = {};
  List<String> _candidateOrder = [];

  // ── Candidates from Constituency.dat ──────────────────────────────────────
  List<CandidateInfo> _constituencyCandidates = [];

  // ── Total polled (sum of all CUs) ─────────────────────────────────────────
  int _totalPolledVotes = 0;
  final Map<String, int> _allCuTotalPolled = {};
  final Map<String, Map<String, int>> _cuResultsByCuId = {};

  // ── Per-CU serialized event queues ─────────────────────────────────────────
  final List<Future<void>> _cuEventQueues = List<Future<void>>.filled(
    4,
    Future<void>.value(),
  );

  // Newest waiting result per candidate, per CU. If several arrive while earlier ones are still
  // being saved (a stalled network releasing a burst), only the newest needs processing.
  final List<Map<String, CuEvent>> _newestCandidateEvent =
      List<Map<String, CuEvent>>.generate(4, (_) => <String, CuEvent>{});

  String _getCuIdentifier(int cuIndex) {
    final slnum = _cuSlnum[cuIndex];
    if (slnum != null && slnum.trim().isNotEmpty) {
      return slnum.trim();
    }
    if (cuIndex >= 0 && cuIndex < AppConfig.cuHosts.length) {
      final host = AppConfig.cuHosts[cuIndex];
      final hasDuplicateHost =
          AppConfig.cuHosts.where((h) => h == host).length > 1;
      return hasDuplicateHost ? '$host:${AppConfig.cuPortAt(cuIndex)}' : host;
    }
    return 'CU-0${cuIndex + 1}';
  }

  // ── Header ────────────────────────────────────────────────────────────────
  String _acAsNumber = AppConfig.defaultAcNumber;
  String _pcNumber = AppConfig.defaultPcNumber;

  // ── Synchronized Scroll Controllers for Left Panels ──────────────────────
  final ScrollController _candScrollController = ScrollController();
  final ScrollController _cumScrollController = ScrollController();
  bool _isSyncingScroll = false;

  void _syncScroll(ScrollController source, ScrollController target) {
    if (_isSyncingScroll) return;
    if (!source.hasClients || !target.hasClients) return;
    _isSyncingScroll = true;
    final maxTarget = target.position.maxScrollExtent;
    final offset = source.offset.clamp(0.0, maxTarget);
    if ((target.offset - offset).abs() > 0.5) {
      target.jumpTo(offset);
    }
    _isSyncingScroll = false;
  }

  // ── Auto-Scroll for Left Half Tables (Continuous Slow Up & Down) ─────────
  bool _isAutoScrollEnabled = false;
  bool _autoScrollDirectionDown = true;
  Timer? _autoScrollTimer;
  DateTime? _pauseUntil;
  bool _isUserInteractingWithScroll = false;
  Timer? _userInteractionResumeTimer;

  void _toggleAutoScroll() {
    if (_isAutoScrollEnabled) {
      _stopAutoScroll();
    } else {
      _startAutoScroll();
    }
  }

  void _startAutoScroll() {
    _autoScrollTimer?.cancel();
    _isAutoScrollEnabled = true;
    _isUserInteractingWithScroll = false;
    _pauseUntil = null;

    final controller = _cumScrollController.hasClients
        ? _cumScrollController
        : (_candScrollController.hasClients ? _candScrollController : null);

    if (controller != null && controller.hasClients) {
      final maxExtent = controller.position.maxScrollExtent;
      final current = controller.offset;
      if (maxExtent > 0 && current >= maxExtent - 5) {
        _autoScrollDirectionDown = false;
      } else {
        _autoScrollDirectionDown = true;
      }
    } else {
      _autoScrollDirectionDown = true;
    }

    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      _onAutoScrollTick();
    });
    setState(() {});
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _userInteractionResumeTimer?.cancel();
    _userInteractionResumeTimer = null;
    _isAutoScrollEnabled = false;
    _isUserInteractingWithScroll = false;
    _pauseUntil = null;
    setState(() {});
  }

  void _onAutoScrollTick() {
    if (!mounted) {
      _autoScrollTimer?.cancel();
      _autoScrollTimer = null;
      return;
    }
    if (!_isAutoScrollEnabled) return;
    if (_isUserInteractingWithScroll) return;

    if (_pauseUntil != null) {
      if (DateTime.now().isBefore(_pauseUntil!)) {
        return;
      }
      _pauseUntil = null;
    }

    final controller = _cumScrollController.hasClients
        ? _cumScrollController
        : (_candScrollController.hasClients ? _candScrollController : null);

    if (controller == null || !controller.hasClients) return;

    final maxScroll = controller.position.maxScrollExtent;
    if (maxScroll <= 0) return;

    // Steady, comfortable reading pace (~28 pixels/second)
    const double speedPixelsPerSecond = 28.0;
    const double tickSeconds = 0.033;
    const double delta = speedPixelsPerSecond * tickSeconds;

    final currentOffset = controller.offset;

    if (_autoScrollDirectionDown) {
      final nextOffset = currentOffset + delta;
      if (nextOffset >= maxScroll) {
        _applyScrollOffset(maxScroll);
        _autoScrollDirectionDown = false;
        // Pause at the bottom for 2.5 seconds so user can comfortably read the last entries
        _pauseUntil = DateTime.now().add(const Duration(milliseconds: 2500));
      } else {
        _applyScrollOffset(nextOffset);
      }
    } else {
      final nextOffset = currentOffset - delta;
      if (nextOffset <= 0.0) {
        _applyScrollOffset(0.0);
        _autoScrollDirectionDown = true;
        // Pause at the top for 2.5 seconds so user can comfortably read the top entries
        _pauseUntil = DateTime.now().add(const Duration(milliseconds: 2500));
      } else {
        _applyScrollOffset(nextOffset);
      }
    }
  }

  void _applyScrollOffset(double offset) {
    _isSyncingScroll = true;
    if (_cumScrollController.hasClients) {
      final maxC = _cumScrollController.position.maxScrollExtent;
      _cumScrollController.jumpTo(offset.clamp(0.0, maxC));
    }
    if (_candScrollController.hasClients) {
      final maxK = _candScrollController.position.maxScrollExtent;
      _candScrollController.jumpTo(offset.clamp(0.0, maxK));
    }
    _isSyncingScroll = false;
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (!_isAutoScrollEnabled) return false;

    if (notification is UserScrollNotification) {
      if (notification.direction != ScrollDirection.idle) {
        _isUserInteractingWithScroll = true;
        _userInteractionResumeTimer?.cancel();
        _userInteractionResumeTimer = Timer(
          const Duration(milliseconds: 2000),
          () {
            if (mounted) {
              _isUserInteractingWithScroll = false;
            }
          },
        );
      }
    } else if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _isUserInteractingWithScroll = true;
        _userInteractionResumeTimer?.cancel();
      }
    } else if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) {
        _isUserInteractingWithScroll = true;
        _userInteractionResumeTimer?.cancel();
      }
    } else if (notification is ScrollEndNotification) {
      if (_isUserInteractingWithScroll) {
        _userInteractionResumeTimer?.cancel();
        _userInteractionResumeTimer = Timer(
          const Duration(milliseconds: 2000),
          () {
            if (mounted) {
              _isUserInteractingWithScroll = false;
            }
          },
        );
      }
    }
    return false;
  }

  Widget _buildAutoScrollButton(double scale) {
    final btnSize = (28 * scale).clamp(22.0, 38.0);
    final iconSize = (16 * scale).clamp(13.0, 22.0);
    final isRunning = _isAutoScrollEnabled;

    return Tooltip(
      message: isRunning
          ? 'Auto-Scroll: ACTIVE (Click to Pause / Switch to Manual)'
          : 'Auto-Scroll: OFF (Click to start continuous slow scroll)',
      preferBelow: false,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _toggleAutoScroll,
          borderRadius: BorderRadius.circular(btnSize / 2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: btnSize,
            height: btnSize,
            decoration: BoxDecoration(
              color: isRunning ? _primaryLight : _primarySofter,
              shape: BoxShape.circle,
              border: Border.all(
                color: isRunning ? _primary : _border.withOpacity(0.8),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: isRunning
                      ? _primary.withOpacity(0.20)
                      : Colors.black.withOpacity(0.04),
                  blurRadius: isRunning ? 6 : 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: iconSize,
                color: isRunning ? _white : _primaryLight,
              ),
            ),
          ),
        ),
      ),
    );
  }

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

    _candScrollController.addListener(
      () => _syncScroll(_candScrollController, _cumScrollController),
    );
    _cumScrollController.addListener(
      () => _syncScroll(_cumScrollController, _candScrollController),
    );

    // Create one CuConnectionService per configured CU (up to 4).
    final configuredCount = math.min(AppConfig.cuHosts.length, 4);
    _cuServices = List.generate(configuredCount, (i) {
      return CuConnectionService(
        cuId: 'CU-0${i + 1}',
        cuIp: AppConfig.cuHosts[i],
        cuPort: AppConfig.cuPortAt(i),
        connectTimeout: Duration(seconds: AppConfig.cuConnectTimeoutSeconds),
        reconnectInterval: Duration(
          seconds: AppConfig.cuReconnectIntervalSeconds,
        ),
      );
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadPersistedState();
      if (!mounted) return;
      _startAllCuServices();
      unawaited(_loadConstituencyCandidates());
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

      final cuPolledMap = <String, int>{};
      try {
        final allCus = await _database.getAllControlUnits();
        for (final cu in allCus) {
          if (cu.totalPolledVotes > 0) {
            cuPolledMap[cu.controlUnitIp] = cu.totalPolledVotes;
          }
        }
      } catch (e) {
        debugPrint('Initial CU load error: $e');
      }

      try {
        final allResults = await _database.getAllCuCandidateResults();
        _cuResultsByCuId.clear();
        _cuResultsByCuId.addAll(allResults);
      } catch (e) {
        debugPrint('Initial candidate results load error: $e');
      }

      if (!mounted) return;
      setState(() {
        _cumulativeData = Map.from(cumulative);
        for (final key in cumulative.keys) {
          if (!_candidateOrder.contains(key)) {
            _candidateOrder.add(key);
          }
        }

        _allCuTotalPolled.clear();
        _allCuTotalPolled.addAll(cuPolledMap);

        // Restore navbar total polled votes from stored CUs or cumulative sum
        final cuSum = _allCuTotalPolled.values.fold(0, (a, b) => a + b);
        final cumSum = _cumulativeData.values.fold(0, (a, b) => a + b);
        _totalPolledVotes = math.max(cuSum, cumSum);

        // On app restart, 2nd column (_cuVotes) is reset to 0
        for (int i = 0; i < 4; i++) {
          _cuVotes[i].clear();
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
    for (int i = 0; i < _cuServices.length; i++) {
      final cuIndex = i;
      final sub = _cuServices[cuIndex].events.listen((event) {
        _enqueueCuEvent(cuIndex, event);
      });
      _cuSubs.add(sub);
      _cuServices[cuIndex].start();
    }
  }

  Future<void> _reloadCu(int cuIndex) async {
    if (cuIndex < 0 || cuIndex >= _cuServices.length) return;
    await _cuServices[cuIndex].reload();
  }

  Future<void> _reloadAllCus() async {
    await Future.wait(_cuServices.map((svc) => svc.reload()));
  }

  void _enqueueCuEvent(int cuIndex, CuEvent event) {
    final candKey = event.type == CuEventType.candidate ? event.candKey : null;
    if (candKey != null) _newestCandidateEvent[cuIndex][candKey] = event;
    _cuEventQueues[cuIndex] = _cuEventQueues[cuIndex].then((_) async {
      if (!mounted) return;
      if (candKey != null &&
          !identical(_newestCandidateEvent[cuIndex][candKey], event)) {
        return; // a newer value for this candidate is already waiting
      }
      try {
        await _handleCuEvent(cuIndex, event);
      } catch (e, st) {
        debugPrint('[CountingScreen] CU-0${cuIndex + 1} event error: $e\n$st');
      }
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CU ID Validation & Event Handling
  // ═══════════════════════════════════════════════════════════════════════════

  String _normalizeCuId(String id) => id.trim().toUpperCase();

  bool _isCuIdAllowed(String cuId) {
    final normalized = _normalizeCuId(cuId);
    if (normalized.isEmpty) return false;
    if (widget.allowedCuIds.isEmpty) return true;
    return widget.allowedCuIds.any((id) => _normalizeCuId(id) == normalized);
  }

  bool get _allConfiguredSlotsEnded {
    if (_cuServices.isEmpty) return false;
    bool anyAuthorizedEnded = false;
    for (int i = 0; i < _cuServices.length; i++) {
      if (_cuHasEnded[i]) {
        anyAuthorizedEnded = true;
      } else if (!_cuUnauthorizedEnded[i]) {
        return false;
      }
    }
    return anyAuthorizedEnded;
  }

  void _maybeShowEndOfRoundValidationDialog() {
    if (!mounted) return;
    if (!_allConfiguredSlotsEnded) return;
    if (_validationDialogShownForBatch || _isValidationDialogOpen) return;
    _validationDialogShownForBatch = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isValidationDialogOpen) return;
      _showCuValidationSummaryDialog();
    });
  }

  Future<void> _handleCuEvent(int cuIndex, CuEvent event) async {
    switch (event.type) {
      case CuEventType.connected:
        if (mounted) {
          setState(() {
            _cuConnected[cuIndex] = true;
            _cuSlnum[cuIndex] = null;
            _cuAuthorized[cuIndex] = null;
            _cuExpectedTotalPolled[cuIndex] = null;
            _cuCandidateCount[cuIndex] = 0;
            _cuHasEnded[cuIndex] = false;
            _cuUnauthorizedEnded[cuIndex] = false;
            // When a CU connects, reset its current round votes so 2nd column starts at 0
            _cuVotes[cuIndex].clear();
            _cuCurrentCandidate[cuIndex] = null;
            _cuLiveLines[cuIndex].clear();
            _cuPreDataLines[cuIndex].clear();
            _cuUserScrolling[cuIndex] = false;
            _validationDialogShownForBatch = false;
          });
        }
        break;

      case CuEventType.disconnected:
        if (mounted) {
          setState(() => _cuConnected[cuIndex] = false);
        }
        break;

      case CuEventType.preData:
        if (!mounted) return;

        // First: CU ID validation on SLNUM
        if (event.slnum != null) {
          final newSlnum = event.slnum!.trim();
          final isAuthorized = _isCuIdAllowed(newSlnum);
          setState(() {
            _cuSlnum[cuIndex] = newSlnum;
            _cuAuthorized[cuIndex] = isAuthorized;
            _cuCurrentCandidate[cuIndex] = null;
            _cuVotes[cuIndex].clear();
            _cuPreDataLines[cuIndex].clear();
            _cuLiveLines[cuIndex].clear();
            _cuExpectedTotalPolled[cuIndex] = null;
            _cuCandidateCount[cuIndex] = 0;
            _cuHasEnded[cuIndex] = false;
            _cuUnauthorizedEnded[cuIndex] = false;
            _cuUserScrolling[cuIndex] = false;
            _validationDialogShownForBatch = false;

            if (isAuthorized) {
              _sessionCuRecords[_normalizeCuId(
                newSlnum,
              )] = _CuSessionValidationRecord(
                cuId: newSlnum,
                cuSlotIndex: cuIndex,
                state: _CuSessionState.active,
              );
            }
          });
          break;
        }

        // Ignore all pre-data for unauthorized or unvalidated CUs
        if (_cuAuthorized[cuIndex] != true) {
          break;
        }

        int? polledToPersist;
        String? polledCuId;
        setState(() {
          if (event.totalPolled != null) {
            final polled = event.totalPolled!;
            _cuExpectedTotalPolled[cuIndex] = polled;

            // Identify CU by unique CU ID (SLNUM or fallback)
            final cuIdentifier = _getCuIdentifier(cuIndex);
            _allCuTotalPolled[cuIdentifier] = polled;
            _totalPolledVotes = _allCuTotalPolled.values.fold(
              0,
              (a, b) => a + b,
            );
            polledToPersist = polled;
            polledCuId = cuIdentifier;

            _sessionCuRecords[_normalizeCuId(
              cuIdentifier,
            )] = _CuSessionValidationRecord(
              cuId: cuIdentifier,
              cuSlotIndex: cuIndex,
              state: _CuSessionState.active,
              reportedTotal: polled,
              candidateSum: _cuVotes[cuIndex].values.fold(0, (a, b) => a + b),
            );
          }
          if (event.candidateCount != null) {
            _cuCandidateCount[cuIndex] = event.candidateCount!;
          }
          // Only display from CANDIDATES onwards (skip POLLRESULT, PST, PET, SLNUM, etc.)
          if (event.candidateCount != null || event.totalPolled != null) {
            final preLines = _cuPreDataLines[cuIndex];
            if (preLines.length >= 50) {
              preLines.removeAt(0);
            }
            preLines.add(event.raw);
          }
        });
        if (polledToPersist != null && polledCuId != null) {
          try {
            await _database.updateControlUnitTotalPolled(
              polledCuId!,
              polledToPersist!,
            );
          } catch (e) {
            debugPrint('DB total polled update error ($polledCuId): $e');
          }
        }
        break;

      case CuEventType.candidate:
        await _handleCandidateEvent(cuIndex, event);
        break;

      case CuEventType.end:
        if (_cuAuthorized[cuIndex] == false) {
          if (mounted) {
            setState(() {
              _cuUnauthorizedEnded[cuIndex] = true;
            });
            _maybeShowEndOfRoundValidationDialog();
          }
          break;
        }
        if (_cuAuthorized[cuIndex] != true) {
          break;
        }
        if (mounted) {
          final cuIdentifier = _getCuIdentifier(cuIndex);
          final candSum = _cuVotes[cuIndex].values.fold<int>(
            0,
            (a, b) => a + b,
          );
          final expectedTotal = _cuExpectedTotalPolled[cuIndex];
          final matched = expectedTotal != null && expectedTotal == candSum;
          setState(() {
            _cuHasEnded[cuIndex] = true;
            final liveLines = _cuLiveLines[cuIndex];
            if (liveLines.length >= 50) {
              liveLines.removeAt(0);
            }
            liveLines.add('END');
            _sessionCuRecords[_normalizeCuId(
              cuIdentifier,
            )] = _CuSessionValidationRecord(
              cuId: cuIdentifier,
              cuSlotIndex: cuIndex,
              state: matched
                  ? _CuSessionState.matched
                  : _CuSessionState.mismatched,
              reportedTotal: expectedTotal,
              candidateSum: candSum,
            );
          });
          _maybeShowEndOfRoundValidationDialog();
        }
        break;
    }
  }

  Future<void> _handleCandidateEvent(int cuIndex, CuEvent event) async {
    if (_cuAuthorized[cuIndex] != true) return;
    if (event.candKey == null) return;
    final key = event.candKey!;
    final votes = event.candVotes ?? 0;
    // Identify CU by unique CU ID (SLNUM or fallback)
    final cuIdentifier = _getCuIdentifier(cuIndex);
    final msgId = '$cuIdentifier|$key|$votes';

    // Update in-memory per-CU map immediately
    _cuResultsByCuId.putIfAbsent(cuIdentifier, () => {})[key] = votes;

    bool dbSuccess = false;
    try {
      await _database.upsertControlUnitResult(
        controlUnitIp: cuIdentifier,
        candidateName: key,
        voteCount: votes,
        messageId: msgId,
      );
      dbSuccess = true;
    } catch (e) {
      debugPrint('DB upsert error ($cuIdentifier): $e');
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

      // Update candidate order
      if (!_candidateOrder.contains(key)) {
        _candidateOrder.add(key);
      }

      if (dbSuccess) {
        // DB is healthy — use the authoritative DB cumulative
        _cumulativeData = updatedCumulative;
      } else {
        // Safe in-memory fallback that GUARANTEES CU uniqueness:
        // Sum candidate votes across all unique CU IDs in _cuResultsByCuId!
        int sumForCandidate = 0;
        for (final cuVotesMap in _cuResultsByCuId.values) {
          sumForCandidate += cuVotesMap[key] ?? 0;
        }
        _cumulativeData[key] = sumForCandidate;
      }

      // Ensure navbar total polled votes is at least total candidate votes counted
      final cumSum = _cumulativeData.values.fold(0, (a, b) => a + b);
      if (cumSum > _totalPolledVotes) {
        _totalPolledVotes = cumSum;
      }

      final candSum = _cuVotes[cuIndex].values.fold<int>(0, (a, b) => a + b);
      _sessionCuRecords[_normalizeCuId(
        cuIdentifier,
      )] = _CuSessionValidationRecord(
        cuId: cuIdentifier,
        cuSlotIndex: cuIndex,
        state: _CuSessionState.active,
        reportedTotal: _cuExpectedTotalPolled[cuIndex],
        candidateSum: candSum,
      );
    });
    _scheduleScrollCuToCurrent(cuIndex);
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
          _cuSlnum[i] = null;
          _cuPreDataLines[i].clear();
          _cuCandidateCount[i] = 0;
          _cuAuthorized[i] = null;
          _cuExpectedTotalPolled[i] = null;
          _cuHasEnded[i] = false;
          _cuUnauthorizedEnded[i] = false;
          _cuUserScrolling[i] = false;
        }
        _cumulativeData.clear();
        _candidateOrder.clear();
        _totalPolledVotes = 0;
        _allCuTotalPolled.clear();
        _cuResultsByCuId.clear();
        _sessionCuRecords.clear();
        _validationDialogShownForBatch = false;
        _isValidationDialogOpen = false;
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
  // Export Functions
  // ═══════════════════════════════════════════════════════════════════════════

  void _handleExportData() {
    _showExportFormatSelectionDialog();
  }

  void _showExportFormatSelectionDialog() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: _white,
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: _headerLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.file_download_rounded,
                  color: _primary,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Export Election Results',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Select your preferred export format:',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              // Option 1: Excel
              _buildExportOptionCard(
                icon: Icons.table_chart_rounded,
                iconColor: const Color(0xFF107C41),
                bgColor: const Color(0xFFE8F5E9),
                title: 'Export to Excel (.xlsx)',
                subtitle: 'Spreadsheet compatible with Microsoft Excel',
                onTap: () {
                  Navigator.pop(context);
                  _exportToExcel();
                },
              ),
              const SizedBox(height: 12),
              // Option 2: PDF
              _buildExportOptionCard(
                icon: Icons.picture_as_pdf_rounded,
                iconColor: const Color(0xFFD32F2F),
                bgColor: const Color(0xFFFFEBEE),
                title: 'Export to PDF (.pdf)',
                subtitle: 'Official PART II: Result of Counting document',
                onTap: () {
                  Navigator.pop(context);
                  _exportToPdf();
                },
              ),
              const SizedBox(height: 12),
              // Option 3: Form 20 – Final Result Sheet (PDF)
              _buildExportOptionCard(
                icon: Icons.description_rounded,
                iconColor: const Color(0xFF1A1A42),
                bgColor: _headerLight,
                title: 'Form 20 – Final Result Sheet (PDF)',
                subtitle: 'Official Form 20 (Part I) CU-wise result sheet',
                onTap: () {
                  Navigator.pop(context);
                  _exportForm20Pdf();
                },
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExportOptionCard({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: _textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<List<_ExportCandidateRow>> _getExportCandidateRows() async {
    // 1. Fetch cumulative votes from database
    Map<String, int> cumulativeMap = {};
    try {
      cumulativeMap = await _database.getCumulativeResults();
    } catch (e) {
      debugPrint('Export fetch cumulative error: $e');
    }

    // Merge with in-memory cumulative data
    for (final entry in _cumulativeData.entries) {
      cumulativeMap.putIfAbsent(entry.key, () => entry.value);
      if ((cumulativeMap[entry.key] ?? 0) < entry.value) {
        cumulativeMap[entry.key] = entry.value;
      }
    }

    final List<_ExportCandidateRow> exportRows = [];
    final Set<String> processedKeys = {};

    // From constituency candidates
    for (final c in _constituencyCandidates) {
      final candKey = 'CAND-${c.number}';
      processedKeys.add(candKey);
      processedKeys.add('${c.number}');
      processedKeys.add(c.name);

      final votes =
          cumulativeMap[candKey] ??
          cumulativeMap['${c.number}'] ??
          cumulativeMap[c.name] ??
          _cumulativeData[candKey] ??
          _cumulativeData['${c.number}'] ??
          _cumulativeData[c.name] ??
          0;

      const testVotes = 0;
      final validVotes = votes - testVotes;

      exportRows.add(
        _ExportCandidateRow(
          slNo: c.number,
          name: c.name,
          cuVotes: votes,
          testVotes: testVotes,
          validVotes: validVotes,
        ),
      );
    }

    // Any additional candidates from _candidateOrder or cumulativeMap
    final remainingKeys = <String>[];
    for (final key in _candidateOrder) {
      if (!processedKeys.contains(key)) remainingKeys.add(key);
    }
    for (final key in cumulativeMap.keys) {
      if (!processedKeys.contains(key) && !remainingKeys.contains(key)) {
        remainingKeys.add(key);
      }
    }

    for (int i = 0; i < remainingKeys.length; i++) {
      final key = remainingKeys[i];
      final numStr = key.startsWith('CAND-') ? key.substring(5) : key;
      final slNo = int.tryParse(numStr) ?? (exportRows.length + 1);
      final votes = cumulativeMap[key] ?? _cumulativeData[key] ?? 0;
      const testVotes = 0;
      final validVotes = votes - testVotes;

      exportRows.add(
        _ExportCandidateRow(
          slNo: slNo,
          name: key,
          cuVotes: votes,
          testVotes: testVotes,
          validVotes: validVotes,
        ),
      );
    }

    exportRows.sort((a, b) => a.slNo.compareTo(b.slNo));
    return exportRows;
  }

  Future<List<_ExportCandidateRow>> _getCuExportCandidateRows(
    int cuIndex,
  ) async {
    final cuIdentifier = _getCuIdentifier(cuIndex);

    // 1. Fetch CU specific candidate votes from DB if available
    Map<String, int> cuVotesMap = {};
    try {
      final allCuResults = await _database.getAllCuCandidateResults();
      if (allCuResults.containsKey(cuIdentifier)) {
        cuVotesMap.addAll(allCuResults[cuIdentifier]!);
      }
    } catch (e) {
      debugPrint('Export fetch CU results error: $e');
    }

    // Merge with in-memory _cuResultsByCuId for this CU identifier
    if (_cuResultsByCuId.containsKey(cuIdentifier)) {
      for (final entry in _cuResultsByCuId[cuIdentifier]!.entries) {
        cuVotesMap[entry.key] = entry.value;
      }
    }

    // Merge with in-memory _cuVotes for this cuIndex
    if (cuIndex >= 0 && cuIndex < _cuVotes.length) {
      for (final entry in _cuVotes[cuIndex].entries) {
        cuVotesMap[entry.key] = entry.value;
      }
    }

    // If no candidate votes have been recorded for this CU, return empty
    if (cuVotesMap.isEmpty) {
      return [];
    }

    final List<_ExportCandidateRow> exportRows = [];
    final Set<String> processedKeys = {};

    // From constituency candidates
    for (final c in _constituencyCandidates) {
      final candKey = 'CAND-${c.number}';
      processedKeys.add(candKey);
      processedKeys.add('${c.number}');
      processedKeys.add(c.name);

      final votes =
          cuVotesMap[candKey] ??
          cuVotesMap['${c.number}'] ??
          cuVotesMap[c.name] ??
          0;

      const testVotes = 0;
      final validVotes = votes - testVotes;

      exportRows.add(
        _ExportCandidateRow(
          slNo: c.number,
          name: c.name,
          cuVotes: votes,
          testVotes: testVotes,
          validVotes: validVotes,
        ),
      );
    }

    // Any additional candidates from _candidateOrder or cuVotesMap
    final remainingKeys = <String>[];
    for (final key in _candidateOrder) {
      if (!processedKeys.contains(key) && cuVotesMap.containsKey(key)) {
        remainingKeys.add(key);
      }
    }
    for (final key in cuVotesMap.keys) {
      if (!processedKeys.contains(key) && !remainingKeys.contains(key)) {
        remainingKeys.add(key);
      }
    }

    for (int i = 0; i < remainingKeys.length; i++) {
      final key = remainingKeys[i];
      final numStr = key.startsWith('CAND-') ? key.substring(5) : key;
      final slNo = int.tryParse(numStr) ?? (exportRows.length + 1);
      final votes = cuVotesMap[key] ?? 0;
      const testVotes = 0;
      final validVotes = votes - testVotes;

      exportRows.add(
        _ExportCandidateRow(
          slNo: slNo,
          name: key,
          cuVotes: votes,
          testVotes: testVotes,
          validVotes: validVotes,
        ),
      );
    }

    exportRows.sort((a, b) => a.slNo.compareTo(b.slNo));
    return exportRows;
  }

  Future<void> _exportToExcel({int? cuIndex, String? cuLabel}) async {
    try {
      final isCuExport = cuIndex != null;
      final exportRows = isCuExport
          ? await _getCuExportCandidateRows(cuIndex)
          : await _getExportCandidateRows();
      if (exportRows.isEmpty) {
        if (mounted) {
          _showExportDialog(
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFFD97706),
            iconBgColor: const Color(0xFFFEF3C7),
            title: 'No Data Available',
            description: isCuExport
                ? 'There is no candidate or voting data available to export for ${cuLabel ?? 'this CU'}.'
                : 'There is no candidate or voting data available to export.',
          );
        }
        return;
      }

      String? cuIdText;
      if (isCuExport) {
        final cuSerial = _cuSlnum[cuIndex];
        final cuIdentifier = _getCuIdentifier(cuIndex);
        cuIdText = (cuSerial != null && cuSerial.trim().isNotEmpty)
            ? cuSerial.trim()
            : (cuLabel != null && cuLabel.isNotEmpty ? cuLabel : cuIdentifier);
      }

      // Generate Excel Workbook (.xlsx)
      final excel = Excel.createExcel();
      final sheet = excel['Sheet1'];

      // Header Row 1
      sheet.appendRow([
        TextCellValue('Sl. No. of candidate'),
        TextCellValue('Name of candidate'),
        TextCellValue('Number of votes as displayed on CU'),
        TextCellValue(
          'Number of test votes to be deducted as per item5ofPartI',
        ),
        TextCellValue('Number of valid votes. (3-4)'),
      ]);

      // Header Row 2: (1, 2, 3, 4, 5)
      sheet.appendRow([
        IntCellValue(1),
        IntCellValue(2),
        IntCellValue(3),
        IntCellValue(4),
        IntCellValue(5),
      ]);

      int totalCuVotes = 0;
      int totalValidVotes = 0;

      for (final row in exportRows) {
        totalCuVotes += row.cuVotes;
        totalValidVotes += row.validVotes;
        sheet.appendRow([
          TextCellValue('${row.slNo}.'),
          TextCellValue(row.name),
          IntCellValue(row.cuVotes),
          IntCellValue(row.testVotes),
          IntCellValue(row.validVotes),
        ]);
      }

      // Total Row
      sheet.appendRow([
        TextCellValue('Total'),
        TextCellValue(''),
        IntCellValue(totalCuVotes),
        IntCellValue(0),
        IntCellValue(totalValidVotes),
      ]);

      final directory =
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final String baseName;
      if (isCuExport && cuIdText != null) {
        final safeId = cuIdText.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
        baseName = 'election_data_${safeId}_$timestamp';
      } else {
        baseName = 'election_data_$timestamp';
      }
      final xlsxFilePath = p.join(directory.path, '$baseName.xlsx');
      final csvFilePath = p.join(directory.path, '$baseName.csv');

      final fileBytes = excel.save();
      if (fileBytes != null) {
        await File(xlsxFilePath).writeAsBytes(fileBytes);
      }

      // Also save CSV
      List<List<dynamic>> csvData = [
        [
          'Sl. No. of candidate',
          'Name of candidate',
          'Number of votes as displayed on CU',
          'Number of test votes to be deducted as per item5ofPartI',
          'Number of valid votes. (3-4)',
        ],
        ['1', '2', '3', '4', '5'],
      ];
      for (final row in exportRows) {
        csvData.add([
          '${row.slNo}.',
          row.name,
          row.cuVotes,
          row.testVotes,
          row.validVotes,
        ]);
      }
      csvData.add(['Total', '', totalCuVotes, 0, totalValidVotes]);
      final csv = const ListToCsvConverter().convert(csvData);
      await File(csvFilePath).writeAsString(csv);

      if (mounted) {
        _showExportSuccessDialog(
          xlsxFilePath,
          exportRows.length,
          formatName: isCuExport
              ? '${cuLabel ?? 'CU'} Excel (.xlsx)'
              : 'Excel (.xlsx)',
        );
      }
    } catch (e) {
      debugPrint('Export Excel error: $e');
      if (mounted) {
        _showExportDialog(
          icon: Icons.error_rounded,
          iconColor: _error,
          iconBgColor: _error.withOpacity(0.15),
          title: 'Export Failed',
          description: 'An error occurred while exporting the Excel data.',
          errorDetails: '$e',
        );
      }
    }
  }

  Future<void> _exportToPdf({int? cuIndex, String? cuLabel}) async {
    try {
      final isCuExport = cuIndex != null;
      final exportRows = isCuExport
          ? await _getCuExportCandidateRows(cuIndex)
          : await _getExportCandidateRows();

      if (exportRows.isEmpty) {
        if (mounted) {
          _showExportDialog(
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFFD97706),
            iconBgColor: const Color(0xFFFEF3C7),
            title: 'No Data Available',
            description: isCuExport
                ? 'There is no candidate or voting data available to export for ${cuLabel ?? 'this CU'}.'
                : 'There is no candidate or voting data available to export.',
          );
        }
        return;
      }

      final totalCuVotes = exportRows.fold(0, (sum, r) => sum + r.cuVotes);
      final totalValidVotes = exportRows.fold(
        0,
        (sum, r) => sum + r.validVotes,
      );

      String? cuIdText;
      if (isCuExport) {
        final cuSerial = _cuSlnum[cuIndex];
        final cuIdentifier = _getCuIdentifier(cuIndex);
        cuIdText = (cuSerial != null && cuSerial.trim().isNotEmpty)
            ? cuSerial.trim()
            : (cuLabel != null && cuLabel.isNotEmpty ? cuLabel : cuIdentifier);
      }

      final pdf = pw.Document();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 36),
          build: (pw.Context context) {
            return [
              if (cuIdText != null) ...[
                pw.Align(
                  alignment: pw.Alignment.topRight,
                  child: pw.Text(
                    'Control Unit: $cuIdText',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#000000'),
                    ),
                  ),
                ),
                pw.SizedBox(height: 6),
              ],
              pw.Center(
                child: pw.Text(
                  'PART II: Result of Counting',
                  style: pw.TextStyle(
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColor.fromHex('#006666'),
                  ),
                ),
              ),
              pw.SizedBox(height: 14),
              pw.Table(
                border: pw.TableBorder.all(
                  color: PdfColor.fromHex('#4A7A7A'),
                  width: 0.8,
                ),
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.2),
                  1: pw.FlexColumnWidth(2.6),
                  2: pw.FlexColumnWidth(1.8),
                  3: pw.FlexColumnWidth(1.9),
                  4: pw.FlexColumnWidth(1.6),
                },
                children: [
                  // Header Row 1
                  pw.TableRow(
                    children: [
                      _buildPdfTableCell(
                        'Sl. No. of\ncandidate',
                        isHeader: true,
                      ),
                      _buildPdfTableCell('Name of\ncandidate', isHeader: true),
                      _buildPdfTableCell(
                        'Number of votes\nas displayed on\nCU',
                        isHeader: true,
                      ),
                      _buildPdfTableCell(
                        'Number of\ntest votes to be\ndeducted as per\nitem5ofPartI',
                        isHeader: true,
                      ),
                      _buildPdfTableCell(
                        'Number of valid\nvotes. (3-4)',
                        isHeader: true,
                      ),
                    ],
                  ),
                  // Header Row 2 (Column numbering: 1, 2, 3, 4, 5)
                  pw.TableRow(
                    children: [
                      _buildPdfTableCell('1', isHeader: true),
                      _buildPdfTableCell('2', isHeader: true),
                      _buildPdfTableCell('3', isHeader: true),
                      _buildPdfTableCell('4', isHeader: true),
                      _buildPdfTableCell('5', isHeader: true),
                    ],
                  ),
                  // Data rows
                  ...exportRows.map((r) {
                    return pw.TableRow(
                      children: [
                        _buildPdfTableCell('${r.slNo}.'),
                        _buildPdfTableCell(r.name),
                        _buildPdfTableCell(
                          '${r.cuVotes}',
                          align: pw.Alignment.center,
                        ),
                        _buildPdfTableCell(
                          '${r.testVotes}',
                          align: pw.Alignment.center,
                        ),
                        _buildPdfTableCell(
                          '${r.validVotes}',
                          align: pw.Alignment.center,
                        ),
                      ],
                    );
                  }),
                  // Total Row
                  pw.TableRow(
                    children: [
                      _buildPdfTableCell('Total', isBold: true),
                      _buildPdfTableCell('', isBold: true),
                      _buildPdfTableCell(
                        '$totalCuVotes',
                        isBold: true,
                        align: pw.Alignment.center,
                      ),
                      _buildPdfTableCell(
                        '0',
                        isBold: true,
                        align: pw.Alignment.center,
                      ),
                      _buildPdfTableCell(
                        '$totalValidVotes',
                        isBold: true,
                        align: pw.Alignment.center,
                      ),
                    ],
                  ),
                ],
              ),
            ];
          },
        ),
      );

      final directory =
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final String fileName;
      if (isCuExport && cuIdText != null) {
        final safeId = cuIdText.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
        fileName = 'election_data_${safeId}_$timestamp.pdf';
      } else {
        fileName = 'election_data_$timestamp.pdf';
      }
      final pdfFilePath = p.join(directory.path, fileName);

      final pdfBytes = await pdf.save();
      await File(pdfFilePath).writeAsBytes(pdfBytes);

      if (mounted)
        _showExportSuccessDialog(
          pdfFilePath,
          exportRows.length,
          formatName: isCuExport
              ? '${cuLabel ?? 'CU'} PDF (.pdf)'
              : 'PDF (.pdf)',
        );
    } catch (e) {
      debugPrint('Export PDF error: $e');
      if (mounted) {
        _showExportDialog(
          icon: Icons.error_rounded,
          iconColor: _error,
          iconBgColor: _error.withOpacity(0.15),
          title: 'Export Failed',
          description: 'An error occurred while exporting the PDF document.',
          errorDetails: '$e',
        );
      }
    }
  }

  Future<void> _exportForm20Pdf() async {
    try {
      final reportData = await Form20PdfService.fetchReportData(
        database: _database,
        inMemoryCuResults: _cuResultsByCuId,
        inMemoryCuTotalPolled: _allCuTotalPolled,
      );

      if (reportData.rows.isEmpty) {
        if (mounted) {
          _showExportDialog(
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFFD97706),
            iconBgColor: const Color(0xFFFEF3C7),
            title: 'No Data Available',
            description:
                'There is no Control Unit voting data available to generate Form 20.',
          );
        }
        return;
      }

      final pdfBytes = await Form20PdfService.generatePdf(reportData);
      final pdfFilePath = await Form20PdfService.savePdfToDownloads(pdfBytes);

      if (mounted) {
        _showExportSuccessDialog(
          pdfFilePath,
          reportData.rows.length,
          formatName: 'Form 20 – Final Result Sheet (PDF)',
        );
      }
    } catch (e) {
      debugPrint('Export Form 20 PDF error: $e');
      if (mounted) {
        _showExportDialog(
          icon: Icons.error_rounded,
          iconColor: _error,
          iconBgColor: _error.withValues(alpha: 0.15),
          title: 'Export Failed',
          description:
              'An error occurred while exporting Form 20 – Final Result Sheet.',
          errorDetails: '$e',
        );
      }
    }
  }

  pw.Widget _buildPdfTableCell(
    String text, {
    bool isHeader = false,
    bool isBold = false,
    pw.Alignment align = pw.Alignment.centerLeft,
  }) {
    return pw.Container(
      alignment: align,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: align == pw.Alignment.center
            ? pw.TextAlign.center
            : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: (isHeader || isBold)
              ? pw.FontWeight.bold
              : pw.FontWeight.normal,
          color: PdfColors.black,
        ),
      ),
    );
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

  void _showExportSuccessDialog(
    String filePath,
    int recordCount, {
    String formatName = 'Excel',
  }) {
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
              Text(
                'Your election data has been successfully exported to a $formatName file.',
                textAlign: TextAlign.center,
                style: const TextStyle(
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

  Widget _buildEmptyState(String message, IconData icon, double scale) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: _fs(36, scale, min: 22, max: 64),
            color: _textMuted.withOpacity(0.5),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: _fs(14, scale, min: 10, max: 28),
              color: _textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  double _fs(double base, double scale, {double min = 8.0, double max = 96.0}) {
    return (base * scale).clamp(min, max).toDouble();
  }

  int _getCurrentRoundVotes(String candKey) {
    int total = 0;
    for (final cuVoteMap in _cuVotes) {
      total += cuVoteMap[candKey] ?? 0;
    }
    return total;
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _userInteractionResumeTimer?.cancel();
    for (final timer in _cuScrollResumeTimers) {
      timer?.cancel();
    }
    for (final controller in _cuScrollControllers) {
      controller.dispose();
    }
    _candScrollController.dispose();
    _cumScrollController.dispose();
    for (final sub in _cuSubs) {
      sub.cancel();
    }
    for (final svc in _cuServices) {
      svc.dispose();
    }
    unawaited(_database.close().catchError((Object _) {}));
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Build
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final scale = math
        .min(screenSize.width / 1440.0, screenSize.height / 900.0)
        .clamp(0.65, 2.5);
    final outerPadding = (12.0 * scale).clamp(6.0, 24.0);

    return Scaffold(
      backgroundColor: _bgPrimary,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(outerPadding),
          child: Column(
            children: [
              _buildHeaderPanel(scale),
              SizedBox(height: outerPadding),
              Expanded(child: _buildMainContent(scale)),
              if (widget.allowedCuIds.isNotEmpty) ...[
                SizedBox(height: (outerPadding * 0.75).clamp(4.0, 16.0)),
                _buildAllowedCuIdsFooter(scale),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Header panel
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildHeaderPanel(double scale) {
    final anyConnected = _cuConnected.any((c) => c);
    final gap = (14 * scale).clamp(8.0, 24.0);
    final gapSm = (8 * scale).clamp(4.0, 14.0);
    final dividerHeight = (36 * scale).clamp(24.0, 64.0);

    Widget verticalDivider() => Container(
      width: 1,
      height: dividerHeight,
      color: _white.withOpacity(0.22),
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: (20 * scale).clamp(10.0, 36.0),
        vertical: (12 * scale).clamp(6.0, 22.0),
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
            color: _primary.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/images/eci_logo.png',
                        height: (46 * scale).clamp(28.0, 84.0),
                        fit: BoxFit.contain,
                      ),
                      SizedBox(width: (10 * scale).clamp(6.0, 18.0)),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Election Commission of India',
                            style: TextStyle(
                              fontSize: _fs(20, scale, min: 13, max: 38),
                              fontWeight: FontWeight.w800,
                              color: _white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Result Display System',
                            style: TextStyle(
                              fontSize: _fs(13, scale, min: 9.5, max: 24),
                              fontWeight: FontWeight.w500,
                              color: _white.withOpacity(0.8),
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(width: gap),
                      verticalDivider(),
                      SizedBox(width: gap),
                      // Overall LIVE/OFFLINE indicator
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: (11 * scale).clamp(7.0, 20.0),
                          vertical: (5 * scale).clamp(3.0, 10.0),
                        ),
                        decoration: BoxDecoration(
                          color: (anyConnected ? _success : _error).withOpacity(
                            0.2,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: (anyConnected ? _success : _error)
                                .withOpacity(0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: (8 * scale).clamp(5.0, 14.0),
                              height: (8 * scale).clamp(5.0, 14.0),
                              decoration: BoxDecoration(
                                color: anyConnected ? _success : _error,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: (anyConnected ? _success : _error)
                                        .withOpacity(0.6),
                                    blurRadius: 5,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              anyConnected ? 'LIVE' : 'OFFLINE',
                              style: TextStyle(
                                fontSize: _fs(12, scale, min: 9, max: 24),
                                fontWeight: FontWeight.w800,
                                color: anyConnected ? _success : _error,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: gap),
                      // Per-CU connection indicators
                      for (int i = 0; i < 4; i++) ...[
                        if (i > 0) SizedBox(width: gapSm * 0.75),
                        _buildCuIndicator(i, scale),
                      ],
                      SizedBox(width: gap),
                      verticalDivider(),
                      SizedBox(width: gap),
                      _buildLabeledValue('AC/AS No.', _acAsNumber, scale),
                      SizedBox(width: gap),
                      verticalDivider(),
                      SizedBox(width: gap),
                      _buildLabeledValue('PC No.', _pcNumber, scale),
                    ],
                  ),
                  SizedBox(width: gap),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _buildStatChip(
                        'Total Polled Votes',
                        '$_totalPolledVotes',
                        scale,
                      ),
                      if (_cuHasEnded.any((e) => e)) ...[
                        SizedBox(width: gapSm),
                        _buildValidationTriggerChip(scale),
                      ],
                      SizedBox(width: gap),
                      verticalDivider(),
                      SizedBox(width: gap),
                      _buildActionButton(
                        'Hard Reset',
                        Icons.power_settings_new_rounded,
                        _handleHardReset,
                        scale,
                        color: _error.withOpacity(0.7),
                      ),
                      SizedBox(width: gapSm),
                      Tooltip(
                        message: 'Reconnect All CUs',
                        child: _buildIconButton(
                          Icons.refresh_rounded,
                          _reloadAllCus,
                          scale,
                        ),
                      ),
                      SizedBox(width: gapSm),
                      _buildIconButton(
                        Icons.download_rounded,
                        _handleExportData,
                        scale,
                      ),
                      SizedBox(width: gap),
                      verticalDivider(),
                      SizedBox(width: gap),
                      SizedBox(
                        width: (58 * scale).clamp(36.0, 104.0),
                        height: (36 * scale).clamp(24.0, 64.0),
                        child: OverflowBox(
                          maxWidth: (72 * scale).clamp(45.0, 128.0),
                          maxHeight: (72 * scale).clamp(45.0, 128.0),
                          child: Image.asset(
                            'assets/images/bel_logo.png',
                            width: (72 * scale).clamp(45.0, 128.0),
                            height: (72 * scale).clamp(45.0, 128.0),
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCuIndicator(int cuIndex, double scale) {
    final connected = _cuConnected[cuIndex];
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: (9 * scale).clamp(6.0, 16.0),
        vertical: (5 * scale).clamp(3.0, 9.0),
      ),
      decoration: BoxDecoration(
        color: connected
            ? _success.withOpacity(0.18)
            : _white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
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
            width: (7 * scale).clamp(4.0, 12.0),
            height: (7 * scale).clamp(4.0, 12.0),
            decoration: BoxDecoration(
              color: connected ? _success : _textMuted,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            'CU-0${cuIndex + 1}',
            style: TextStyle(
              fontSize: _fs(12, scale, min: 9, max: 24),
              fontWeight: FontWeight.w700,
              color: connected ? _success : _white.withOpacity(0.5),
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabeledValue(String label, String value, double scale) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: _fs(12, scale, min: 9, max: 22),
            fontWeight: FontWeight.w600,
            color: _white.withOpacity(0.7),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: _fs(18, scale, min: 13, max: 34),
            fontWeight: FontWeight.w900,
            color: _white,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }

  Widget _buildStatChip(String label, String value, double scale) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: (12 * scale).clamp(8.0, 22.0),
        vertical: (8 * scale).clamp(5.0, 14.0),
      ),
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
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '$label:',
            style: TextStyle(
              fontSize: _fs(12.5, scale, min: 9.5, max: 24),
              fontWeight: FontWeight.w600,
              color: _textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: _fs(18, scale, min: 13, max: 34),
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
    VoidCallback onPressed,
    double scale, {
    Color? color,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: (14 * scale).clamp(8.0, 24.0),
            vertical: (9 * scale).clamp(5.0, 16.0),
          ),
          decoration: BoxDecoration(
            color: color ?? _white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _white.withOpacity(0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: _white, size: _fs(17, scale, min: 13, max: 30)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: _fs(13, scale, min: 10, max: 24),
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

  Widget _buildIconButton(IconData icon, VoidCallback onPressed, double scale) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: EdgeInsets.all((10 * scale).clamp(6.0, 18.0)),
          decoration: BoxDecoration(
            color: _white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _white.withOpacity(0.25)),
          ),
          child: Icon(
            icon,
            color: _white,
            size: _fs(20, scale, min: 15, max: 36),
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // Main content — 50/50 split with LayoutBuilder
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildMainContent(double scale) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.maxHeight;

        // Shared geometry for strict row-by-row alignment between Constituency & Cumulative panels
        final headerBarHeight = (44.0 * scale).clamp(38.0, 60.0);
        final colHeaderHeight = (46.0 * scale).clamp(40.0, 64.0);
        // Taller row height for larger, prominent symbols and clear readability
        final rowHeight = (76.0 * scale).clamp(62.0, 110.0);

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
                        child: _buildCandidateInfoPanel(
                          availableHeight,
                          scale,
                          rowHeight,
                          headerBarHeight,
                          colHeaderHeight,
                        ),
                      ),
                    ),
                    // LEFT-RIGHT: Cumulative Results
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _buildCumulativeResultsPanel(
                          availableHeight,
                          scale,
                          rowHeight,
                          headerBarHeight,
                          colHeaderHeight,
                        ),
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
                child: _buildCuGrid(availableHeight, scale),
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

  Widget _buildCandidateInfoPanel(
    double availableHeight,
    double scale,
    double rowHeight,
    double headerBarHeight,
    double colHeaderHeight,
  ) {
    // Unified larger font size for header title bar
    final headerFontSize = _fs(15.5, scale, min: 13.0, max: 30);
    // Well-calibrated font size for table column headers to prevent text collisions
    final tableHeaderFontSize = _fs(12.5, scale, min: 10.5, max: 20);
    // Larger responsive fonts inside the table
    final nameFontSize = _fs(21.0, scale, min: 16.0, max: 40);
    final candNumFontSize = _fs(22.0, scale, min: 16.5, max: 42);
    final candColWidth = (48 * scale).clamp(36.0, 76.0);
    final symbolSize = (rowHeight - (4 * scale).clamp(2.0, 8.0)).clamp(
      48.0,
      104.0,
    );
    final symbolColWidth = (symbolSize + (8 * scale).clamp(4.0, 14.0)).clamp(
      56.0,
      118.0,
    );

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
          // Header bar — exact height and font size match with Cumulative panel
          Container(
            height: headerBarHeight,
            padding: EdgeInsets.symmetric(
              horizontal: (14 * scale).clamp(8.0, 24.0),
            ),
            decoration: const BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.how_to_vote_rounded,
                  size: _fs(18, scale, min: 14, max: 32),
                  color: _white,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Candidate Information',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: headerFontSize,
                      fontWeight: FontWeight.w700,
                      color: _white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                if (_constituencyCandidates.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: (8 * scale).clamp(5.0, 14.0),
                      vertical: (3 * scale).clamp(1.5, 6.0),
                    ),
                    decoration: BoxDecoration(
                      color: _white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_constituencyCandidates.length} candidates',
                      style: TextStyle(
                        fontSize: _fs(12, scale, min: 9.5, max: 24),
                        fontWeight: FontWeight.w600,
                        color: _white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Table header row — exact height and font size match with Cumulative panel
          Container(
            height: colHeaderHeight,
            padding: EdgeInsets.symmetric(
              horizontal: (10 * scale).clamp(6.0, 18.0),
            ),
            decoration: const BoxDecoration(
              color: _headerLight,
              border: Border(bottom: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: candColWidth,
                  child: Center(
                    child: Text(
                      'CAND',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: tableHeaderFontSize,
                        fontWeight: FontWeight.w700,
                        color: _primary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: (6 * scale).clamp(3.0, 10.0),
                    ),
                    child: Center(
                      child: Text(
                        'NAME',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: tableHeaderFontSize,
                          fontWeight: FontWeight.w700,
                          color: _primary,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: symbolColWidth,
                  child: Center(
                    child: Text(
                      'SYMBOL',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: tableHeaderFontSize,
                        fontWeight: FontWeight.w700,
                        color: _primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Body
          Expanded(
            child: _constituencyCandidates.isEmpty
                ? _buildEmptyState(
                    'Waiting for Constituency data...',
                    Icons.hourglass_empty_rounded,
                    scale,
                  )
                : Stack(
                    children: [
                      Positioned.fill(
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _handleScrollNotification,
                          child: Scrollbar(
                            controller: _candScrollController,
                            thumbVisibility: true,
                            trackVisibility: true,
                            interactive: true,
                            thickness: (8 * scale).clamp(6.0, 12.0),
                            radius: const Radius.circular(4),
                            child: ListView.builder(
                              controller: _candScrollController,
                              padding: EdgeInsets.only(
                                top: 4,
                                left: 4,
                                right: (14 * scale).clamp(10.0, 20.0),
                                bottom: (44 * scale).clamp(36.0, 56.0),
                              ),
                              itemCount: _constituencyCandidates.length,
                              itemBuilder: (context, index) {
                                final c = _constituencyCandidates[index];
                                return _buildCandidateInfoRow(
                                  c,
                                  index,
                                  rowHeight,
                                  candNumFontSize,
                                  nameFontSize,
                                  candColWidth,
                                  symbolColWidth,
                                  scale,
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: (4 * scale).clamp(3.0, 8.0),
                        right: (3 * scale).clamp(2.0, 6.0),
                        child: _buildAutoScrollButton(scale),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateInfoRow(
    CandidateInfo candidate,
    int index,
    double rowHeight,
    double candNumFontSize,
    double nameFontSize,
    double candColWidth,
    double symbolColWidth,
    double scale,
  ) {
    final symbolSize = (rowHeight - (4 * scale).clamp(2.0, 8.0)).clamp(
      48.0,
      104.0,
    );

    Widget symbolWidget;
    if (candidate.symbolPath.isNotEmpty) {
      try {
        symbolWidget = ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Image.file(
            File(candidate.symbolPath),
            width: symbolSize,
            height: symbolSize,
            cacheWidth: (symbolSize * 2).round().clamp(64, 256),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.image_not_supported_rounded,
              size: symbolSize * 0.78,
              color: _textMuted,
            ),
          ),
        );
      } catch (_) {
        symbolWidget = Icon(
          Icons.image_not_supported_rounded,
          size: symbolSize * 0.78,
          color: _textMuted,
        );
      }
    } else {
      symbolWidget = Icon(
        Icons.how_to_vote_outlined,
        size: symbolSize * 0.78,
        color: _textMuted,
      );
    }

    return Container(
      height: rowHeight,
      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
      padding: EdgeInsets.symmetric(horizontal: (10 * scale).clamp(6.0, 18.0)),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.6) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Candidate Number
          SizedBox(
            width: candColWidth,
            child: Center(
              child: Text(
                '${candidate.number}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: candNumFontSize,
                  fontWeight: FontWeight.w800,
                  color: _primary,
                ),
              ),
            ),
          ),
          // 2. Candidate Name
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: (6 * scale).clamp(3.0, 10.0),
                right: (4 * scale).clamp(2.0, 6.0),
              ),
              child: Text(
                candidate.name,
                style: TextStyle(
                  fontSize: nameFontSize,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
            ),
          ),
          // 3. Symbol Image
          SizedBox(
            width: symbolColWidth,
            height: rowHeight,
            child: Center(
              child: SizedBox(
                width: symbolSize,
                height: symbolSize,
                child: symbolWidget,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BOTTOM-LEFT: Cumulative Results Table
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCumulativeResultsPanel(
    double availableHeight,
    double scale,
    double rowHeight,
    double headerBarHeight,
    double colHeaderHeight,
  ) {
    // Unified larger font size for header title bar
    final headerFontSize = _fs(15.5, scale, min: 13.0, max: 30);
    // Well-calibrated font size for table column headers to prevent text collisions
    final tableHeaderFontSize = _fs(12.5, scale, min: 10.5, max: 20);
    // Larger responsive fonts inside the table
    final candFontSize = _fs(22.0, scale, min: 16.5, max: 42);
    final votesFontSize = _fs(22.5, scale, min: 17.0, max: 44);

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
          // Header bar — exact height and font size match with Candidate Info panel
          Container(
            height: headerBarHeight,
            padding: EdgeInsets.symmetric(
              horizontal: (14 * scale).clamp(8.0, 24.0),
            ),
            decoration: const BoxDecoration(
              color: _primaryLight,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  size: _fs(18, scale, min: 14, max: 32),
                  color: _white,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Cumulative Results',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: headerFontSize,
                      fontWeight: FontWeight.w700,
                      color: _white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Table header row — exact height and font size match with Candidate Info panel
          Container(
            height: colHeaderHeight,
            padding: EdgeInsets.symmetric(
              horizontal: (10 * scale).clamp(6.0, 18.0),
            ),
            decoration: const BoxDecoration(
              color: _headerLight,
              border: Border(bottom: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(
                        'CANDIDATE',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: tableHeaderFontSize,
                          fontWeight: FontWeight.w700,
                          color: _primary,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(
                        'CURRENT ROUND\nVOTES',
                        textAlign: TextAlign.center,
                        softWrap: true,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: tableHeaderFontSize,
                          fontWeight: FontWeight.w700,
                          color: _primary,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(
                        'TOTAL\nVOTES',
                        textAlign: TextAlign.center,
                        softWrap: true,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: tableHeaderFontSize,
                          fontWeight: FontWeight.w700,
                          color: _primary,
                          height: 1.15,
                        ),
                      ),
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
                    scale,
                  )
                : Stack(
                    children: [
                      Positioned.fill(
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _handleScrollNotification,
                          child: Scrollbar(
                            controller: _cumScrollController,
                            thumbVisibility: true,
                            trackVisibility: true,
                            interactive: true,
                            thickness: (8 * scale).clamp(6.0, 12.0),
                            radius: const Radius.circular(4),
                            child: ListView.builder(
                              controller: _cumScrollController,
                              padding: EdgeInsets.only(
                                top: 4,
                                left: 4,
                                right: (14 * scale).clamp(10.0, 20.0),
                                bottom: (44 * scale).clamp(36.0, 56.0),
                              ),
                              itemCount: orderedKeys.length,
                              itemBuilder: (context, index) {
                                final key = orderedKeys[index];
                                // Extract number from CAND-X
                                final numStr = key.startsWith('CAND-')
                                    ? key.substring(5)
                                    : key;
                                final currentRoundVotes = _getCurrentRoundVotes(
                                  key,
                                );
                                final totalVotes = _cumulativeData[key] ?? 0;
                                return _buildCumulativeRow(
                                  numStr,
                                  currentRoundVotes,
                                  totalVotes,
                                  index,
                                  rowHeight,
                                  candFontSize,
                                  votesFontSize,
                                  scale,
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: (4 * scale).clamp(3.0, 8.0),
                        right: (3 * scale).clamp(2.0, 6.0),
                        child: _buildAutoScrollButton(scale),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCumulativeRow(
    String candNum,
    int currentRoundVotes,
    int totalVotes,
    int index,
    double rowHeight,
    double candFontSize,
    double votesFontSize,
    double scale,
  ) {
    return Container(
      height: rowHeight,
      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
      padding: EdgeInsets.symmetric(horizontal: (10 * scale).clamp(6.0, 18.0)),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.6) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Center(
              child: Text(
                candNum,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(
                  fontSize: candFontSize,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: (8 * scale).clamp(4.0, 14.0),
                  vertical: (5 * scale).clamp(2.5, 9.0),
                ),
                decoration: BoxDecoration(
                  color: _primarySoft.withOpacity(0.75),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$currentRoundVotes',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: votesFontSize,
                      fontWeight: FontWeight.w800,
                      color: _textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: (8 * scale).clamp(4.0, 14.0),
                  vertical: (5 * scale).clamp(2.5, 9.0),
                ),
                decoration: BoxDecoration(
                  color: _primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$totalVotes',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: votesFontSize,
                      fontWeight: FontWeight.w900,
                      color: _primary,
                    ),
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

  Widget _buildCuGrid(double availableHeight, double scale) {
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 4, bottom: 4),
                  child: _buildCuPanel(0, 'CU-01', availableHeight, scale),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: _buildCuPanel(1, 'CU-02', availableHeight, scale),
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
                  child: _buildCuPanel(2, 'CU-03', availableHeight, scale),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, top: 4),
                  child: _buildCuPanel(3, 'CU-04', availableHeight, scale),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCuPanel(
    int cuIndex,
    String label,
    double availableHeight,
    double scale,
  ) {
    final connected = _cuConnected[cuIndex];
    final candKey = _cuCurrentCandidate[cuIndex];
    final preLines = _cuPreDataLines[cuIndex];
    final cuSerial = _cuSlnum[cuIndex];
    final isAuthorized = _cuAuthorized[cuIndex];
    final expectedTotal = _cuExpectedTotalPolled[cuIndex];
    final hasCandidateData =
        isAuthorized == true &&
        (candKey != null || _cuVotes[cuIndex].isNotEmpty);

    final candFontSize = _fs(42, scale, min: 18, max: 88);
    final votesFontSize = _fs(36, scale, min: 16, max: 76);

    final Color headerBg = isAuthorized == false
        ? _primarySoft
        : (connected ? _primary : _primarySoft);
    final Color headerFg = isAuthorized == false
        ? _textSecondary
        : (connected ? _white : _textSecondary);

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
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
            padding: EdgeInsets.symmetric(
              horizontal: (13 * scale).clamp(8.0, 24.0),
              vertical: (9 * scale).clamp(6.0, 16.0),
            ),
            decoration: BoxDecoration(
              color: headerBg,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.device_hub_rounded,
                            size: _fs(15, scale, min: 11, max: 28),
                            color: headerFg.withValues(alpha: 0.85),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: _fs(15, scale, min: 11.5, max: 30),
                              fontWeight: FontWeight.w700,
                              color: headerFg,
                              letterSpacing: 0.3,
                            ),
                          ),
                          if (cuSerial != null && cuSerial.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: (8 * scale).clamp(5.0, 14.0),
                                vertical: (2.5 * scale).clamp(1.5, 5.0),
                              ),
                              decoration: BoxDecoration(
                                color: isAuthorized == false
                                    ? _primary.withValues(alpha: 0.08)
                                    : (connected
                                          ? _white.withValues(alpha: 0.18)
                                          : _primary.withValues(alpha: 0.08)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'ID: $cuSerial',
                                style: TextStyle(
                                  fontSize: _fs(12.5, scale, min: 9.5, max: 24),
                                  fontWeight: FontWeight.w700,
                                  color: isAuthorized == false
                                      ? _textPrimary
                                      : (connected ? _white : _primary),
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ],
                          if (isAuthorized == false) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: (6 * scale).clamp(4.0, 10.0),
                                vertical: (2 * scale).clamp(1.0, 4.0),
                              ),
                              decoration: BoxDecoration(
                                color: _textMuted.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'Unlisted',
                                style: TextStyle(
                                  fontSize: _fs(10.5, scale, min: 8.5, max: 18),
                                  fontWeight: FontWeight.w700,
                                  color: _textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (cuIndex < _cuServices.length) ...[
                  Tooltip(
                    message: 'Reconnect $label',
                    child: InkWell(
                      onTap: () => _reloadCu(cuIndex),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: EdgeInsets.all((3 * scale).clamp(2.0, 6.0)),
                        child: Icon(
                          Icons.refresh_rounded,
                          size: _fs(15, scale, min: 11, max: 24),
                          color: headerFg.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                // Connection dot
                Container(
                  width: (9 * scale).clamp(7.0, 16.0),
                  height: (9 * scale).clamp(7.0, 16.0),
                  decoration: BoxDecoration(
                    color: connected
                        ? _success
                        : _textMuted.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                    boxShadow: connected
                        ? [
                            BoxShadow(
                              color: _success.withValues(alpha: 0.6),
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
                    fontSize: _fs(11.5, scale, min: 9, max: 22),
                    fontWeight: FontWeight.w600,
                    color: connected
                        ? (isAuthorized == false ? _textSecondary : _success)
                        : _textMuted.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          // Body
          Expanded(
            child: isAuthorized == false
                ? _buildCuPanelUnauthorizedBlank(cuSerial ?? '', scale)
                : hasCandidateData
                ? _buildCuScrollableCandidateBody(
                    cuIndex,
                    label,
                    candKey,
                    scale,
                  )
                : Stack(
                    children: [
                      Positioned.fill(
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: (12 * scale).clamp(6.0, 24.0),
                            ),
                            child: isAuthorized == true && expectedTotal != null
                                ? _buildCuPanelInitialTotalVotes(
                                    expectedTotal,
                                    _cuCandidateCount[cuIndex],
                                    candFontSize,
                                    votesFontSize,
                                    scale,
                                  )
                                : isAuthorized == true && preLines.isNotEmpty
                                ? _buildCuPanelPreDataDisplay(
                                    preLines,
                                    candFontSize,
                                    votesFontSize,
                                    scale,
                                  )
                                : _buildCuPanelWaiting(connected, scale),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: (8 * scale).clamp(5.0, 14.0),
                        right: (8 * scale).clamp(5.0, 14.0),
                        child: _buildCuDownloadButton(cuIndex, label, scale),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCuPanelUnauthorizedBlank(String cuSerial, double scale) {
    return Container(
      color: _bgCard,
      alignment: Alignment.center,
      padding: EdgeInsets.all((16 * scale).clamp(8.0, 28.0)),
      child: Text(
        cuSerial.isNotEmpty ? 'CU ID: $cuSerial' : '',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: _fs(16, scale, min: 12, max: 30),
          fontWeight: FontWeight.w700,
          color: _textMuted.withValues(alpha: 0.7),
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _buildCuPanelInitialTotalVotes(
    int totalVotes,
    int candidateCount,
    double titleFontSize,
    double valueFontSize,
    double scale,
  ) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildCuPanelKeyValueDisplay(
            'TOTAL VOTES',
            '$totalVotes',
            titleFontSize,
            valueFontSize,
            scale,
          ),
          SizedBox(height: (10 * scale).clamp(6.0, 18.0)),
          Text(
            candidateCount > 0
                ? 'Candidates: $candidateCount • Waiting for candidate counts...'
                : 'Waiting for candidate counts...',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: _fs(12, scale, min: 9.5, max: 20),
              fontWeight: FontWeight.w600,
              color: _textMuted,
            ),
          ),
        ],
      ),
    );
  }

  int? _extractCandNumber(String key) {
    final upper = key.trim().toUpperCase();
    if (upper.startsWith('CAND-')) {
      return int.tryParse(upper.substring(5));
    }
    return int.tryParse(upper);
  }

  String? _candidateNameForKey(String key) {
    final num = _extractCandNumber(key);
    if (num == null) return null;
    for (final c in _constituencyCandidates) {
      if (c.number == num) return c.name;
    }
    return null;
  }

  List<String> _getOrderedCandidateKeysForCu(int cuIndex) {
    final Set<String> keySet = {};
    final List<String> extraNonNumeric = [];

    void addKey(String key) {
      final num = _extractCandNumber(key);
      if (num != null) {
        keySet.add('CAND-$num');
      } else if (!keySet.contains(key)) {
        keySet.add(key);
        extraNonNumeric.add(key);
      }
    }

    for (final c in _constituencyCandidates) {
      addKey('CAND-${c.number}');
    }
    final expectedCount = _cuCandidateCount[cuIndex];
    for (int n = 1; n <= expectedCount; n++) {
      addKey('CAND-$n');
    }
    for (final k in _cuVotes[cuIndex].keys) {
      addKey(k);
    }

    final numericKeys =
        keySet.where((k) => _extractCandNumber(k) != null).toList()..sort(
          (a, b) => (_extractCandNumber(a) ?? 0).compareTo(
            _extractCandNumber(b) ?? 0,
          ),
        );

    return [...numericKeys, ...extraNonNumeric];
  }

  void _scheduleScrollCuToCurrent(int cuIndex) {
    if (_cuUserScrolling[cuIndex]) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollCuToCurrent(cuIndex);
    });
  }

  void _scrollCuToCurrent(int cuIndex, {bool force = false}) {
    if (!force && _cuUserScrolling[cuIndex]) return;
    final currentKey = _cuCurrentCandidate[cuIndex];
    if (currentKey == null) return;
    final controller = _cuScrollControllers[cuIndex];
    if (!controller.hasClients) return;

    final keys = _getOrderedCandidateKeysForCu(cuIndex);
    final currentIndex = keys.indexOf(currentKey);
    if (currentIndex < 0) return;

    final rowHeight = _cuLastRowHeights[cuIndex];
    final maxExtent = controller.position.maxScrollExtent;
    final targetOffset = ((currentIndex - 2) * rowHeight).clamp(0.0, maxExtent);

    if ((controller.offset - targetOffset).abs() > 1.0) {
      controller.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool _handleCuScrollNotification(
    int cuIndex,
    ScrollNotification notification,
  ) {
    if (notification is UserScrollNotification) {
      if (notification.direction != ScrollDirection.idle) {
        _setCuUserScrolling(cuIndex);
      }
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      _setCuUserScrolling(cuIndex);
    }
    return false;
  }

  void _setCuUserScrolling(int cuIndex) {
    if (!_cuUserScrolling[cuIndex]) {
      setState(() => _cuUserScrolling[cuIndex] = true);
    }
    _cuScrollResumeTimers[cuIndex]?.cancel();
    _cuScrollResumeTimers[cuIndex] = Timer(const Duration(seconds: 6), () {
      if (mounted) {
        setState(() => _cuUserScrolling[cuIndex] = false);
      }
    });
  }

  Widget _buildCuScrollableCandidateBody(
    int cuIndex,
    String label,
    String? currentKey,
    double scale,
  ) {
    final orderedKeys = _getOrderedCandidateKeysForCu(cuIndex);
    final currentIndex = currentKey != null
        ? orderedKeys.indexOf(currentKey)
        : -1;
    final cuVotesMap = _cuVotes[cuIndex];
    final expectedTotal = _cuExpectedTotalPolled[cuIndex];
    final hasEnded = _cuHasEnded[cuIndex];
    final candSum = cuVotesMap.values.fold<int>(0, (a, b) => a + b);
    final bool? isMatched = hasEnded
        ? (expectedTotal != null && expectedTotal == candSum)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Sub-header bar
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: (12 * scale).clamp(8.0, 20.0),
            vertical: (5 * scale).clamp(3.0, 9.0),
          ),
          decoration: const BoxDecoration(
            color: _headerLight,
            border: Border(bottom: BorderSide(color: _border, width: 1)),
          ),
          child: Row(
            children: [
              Text(
                'CANDIDATE',
                style: TextStyle(
                  fontSize: _fs(10.5, scale, min: 8.5, max: 18),
                  fontWeight: FontWeight.w800,
                  color: _primary,
                  letterSpacing: 0.4,
                ),
              ),
              const Spacer(),
              if (currentIndex >= 0)
                Text(
                  '${currentIndex + 1} / ${orderedKeys.length}',
                  style: TextStyle(
                    fontSize: _fs(10.5, scale, min: 8.5, max: 17),
                    fontWeight: FontWeight.w700,
                    color: _textMuted,
                  ),
                ),
              const Spacer(),
              Text(
                'VOTES',
                style: TextStyle(
                  fontSize: _fs(10.5, scale, min: 8.5, max: 18),
                  fontWeight: FontWeight.w800,
                  color: _primary,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),

        // Scrollable list displaying 5 rows (prev 2, current, next 2)
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final viewportH = constraints.maxHeight;
              final double rowHeight = (viewportH / 5.0).clamp(32.0, 92.0);
              _cuLastRowHeights[cuIndex] = rowHeight;

              return NotificationListener<ScrollNotification>(
                onNotification: (n) => _handleCuScrollNotification(cuIndex, n),
                child: Scrollbar(
                  controller: _cuScrollControllers[cuIndex],
                  thumbVisibility: true,
                  interactive: true,
                  thickness: (6 * scale).clamp(4.0, 10.0),
                  radius: const Radius.circular(4),
                  child: ListView.builder(
                    controller: _cuScrollControllers[cuIndex],
                    itemExtent: rowHeight,
                    padding: EdgeInsets.only(
                      right: (10 * scale).clamp(6.0, 14.0),
                      left: (6 * scale).clamp(4.0, 10.0),
                    ),
                    itemCount: orderedKeys.length,
                    itemBuilder: (context, idx) {
                      final key = orderedKeys[idx];
                      final isReceived = cuVotesMap.containsKey(key);
                      final votesVal = cuVotesMap[key];
                      final isCurrent = key == currentKey;
                      final int distance = currentIndex >= 0
                          ? (idx - currentIndex)
                          : 999;
                      final bool isWindowNeighbor =
                          !isCurrent && distance.abs() <= 2;

                      return _buildCuCandidateScrollRow(
                        candKey: key,
                        candName: _candidateNameForKey(key),
                        votes: votesVal,
                        isReceived: isReceived,
                        isCurrent: isCurrent,
                        isWindowNeighbor: isWindowNeighbor,
                        distanceFromCurrent: distance,
                        index: idx,
                        rowHeight: rowHeight,
                        scale: scale,
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),

        // Bottom info & action strip (Total Votes, status, Live jump, Export)
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: (10 * scale).clamp(6.0, 16.0),
            vertical: (5 * scale).clamp(4.0, 10.0),
          ),
          decoration: const BoxDecoration(
            color: _primarySofter,
            border: Border(top: BorderSide(color: _border, width: 1)),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(10),
              bottomRight: Radius.circular(10),
            ),
          ),
          child: Row(
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: (8 * scale).clamp(5.0, 12.0),
                          vertical: (3 * scale).clamp(2.0, 6.0),
                        ),
                        decoration: BoxDecoration(
                          color: _white,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Total Votes: ',
                              style: TextStyle(
                                fontSize: _fs(11, scale, min: 9, max: 18),
                                fontWeight: FontWeight.w600,
                                color: _textSecondary,
                              ),
                            ),
                            Text(
                              expectedTotal != null ? '$expectedTotal' : '--',
                              style: TextStyle(
                                fontSize: _fs(12, scale, min: 9.5, max: 20),
                                fontWeight: FontWeight.w900,
                                color: _primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isMatched != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: (7 * scale).clamp(5.0, 11.0),
                            vertical: (3 * scale).clamp(2.0, 6.0),
                          ),
                          decoration: BoxDecoration(
                            color: (isMatched ? _success : _error).withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: (isMatched ? _success : _error).withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isMatched
                                    ? Icons.check_circle_rounded
                                    : Icons.warning_amber_rounded,
                                size: _fs(12, scale, min: 10, max: 18),
                                color: isMatched ? _success : _error,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isMatched ? 'Matched' : 'Mismatch',
                                style: TextStyle(
                                  fontSize: _fs(10.5, scale, min: 8.5, max: 17),
                                  fontWeight: FontWeight.w800,
                                  color: isMatched ? _success : _error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (_cuUserScrolling[cuIndex] &&
                          currentIndex >= 0) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            _cuScrollResumeTimers[cuIndex]?.cancel();
                            setState(() => _cuUserScrolling[cuIndex] = false);
                            _scrollCuToCurrent(cuIndex, force: true);
                          },
                          borderRadius: BorderRadius.circular(7),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: (7 * scale).clamp(5.0, 11.0),
                              vertical: (3 * scale).clamp(2.0, 6.0),
                            ),
                            decoration: BoxDecoration(
                              color: _primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: _primary.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.my_location_rounded,
                                  size: _fs(11, scale, min: 9, max: 16),
                                  color: _primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Current',
                                  style: TextStyle(
                                    fontSize: _fs(
                                      10.5,
                                      scale,
                                      min: 8.5,
                                      max: 16,
                                    ),
                                    fontWeight: FontWeight.w700,
                                    color: _primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildCuDownloadButton(cuIndex, label, scale),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCuCandidateScrollRow({
    required String candKey,
    required String? candName,
    required int? votes,
    required bool isReceived,
    required bool isCurrent,
    required bool isWindowNeighbor,
    required int distanceFromCurrent,
    required int index,
    required double rowHeight,
    required double scale,
  }) {
    final bool compact = rowHeight < 42.0;
    final titleFontSize = compact
        ? _fs(12.5, scale, min: 10.5, max: 20)
        : _fs(14.5, scale, min: 11.5, max: 24);
    final votesFontSize = compact
        ? _fs(13.5, scale, min: 11, max: 22)
        : _fs(16, scale, min: 12, max: 26);

    final Color bgColor = isCurrent
        ? _headerLight
        : isWindowNeighbor
        ? (index.isEven ? _bgCardAlt.withValues(alpha: 0.65) : _white)
        : (index.isEven
              ? _bgCardAlt.withValues(alpha: 0.4)
              : Colors.transparent);

    return Container(
      margin: EdgeInsets.symmetric(vertical: compact ? 1.5 : 2.5),
      padding: EdgeInsets.symmetric(horizontal: (8 * scale).clamp(5.0, 14.0)),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCurrent
              ? _primary
              : (isWindowNeighbor
                    ? _border.withValues(alpha: 0.7)
                    : Colors.transparent),
          width: isCurrent ? 1.6 : 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (isCurrent) ...[
            Container(
              width: 4,
              height: (rowHeight * 0.52).clamp(14.0, 34.0),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: _primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
          Expanded(
            child: Row(
              children: [
                Flexible(
                  fit: (candName != null && candName.isNotEmpty)
                      ? FlexFit.loose
                      : FlexFit.tight,
                  child: Text(
                    candKey,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: titleFontSize,
                      fontWeight: isCurrent ? FontWeight.w900 : FontWeight.w700,
                      color: isCurrent ? _primary : _textPrimary,
                    ),
                  ),
                ),
                if (candName != null && candName.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      candName,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: _fs(11, scale, min: 9, max: 18),
                        fontWeight: FontWeight.w500,
                        color: _textMuted,
                      ),
                    ),
                  ),
                ],
                if (isCurrent) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _primary,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      'CURR',
                      style: TextStyle(
                        fontSize: _fs(9, scale, min: 7.5, max: 14),
                        fontWeight: FontWeight.w800,
                        color: _white,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ] else if (isWindowNeighbor) ...[
                  const SizedBox(width: 6),
                  Text(
                    distanceFromCurrent < 0 ? 'PREV' : 'NEXT',
                    style: TextStyle(
                      fontSize: _fs(8.5, scale, min: 7, max: 13),
                      fontWeight: FontWeight.w700,
                      color: _textMuted.withValues(alpha: 0.75),
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            constraints: BoxConstraints(
              minWidth: (48 * scale).clamp(38.0, 82.0),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: (9 * scale).clamp(6.0, 14.0),
              vertical: compact ? 2.5 : 4.0,
            ),
            decoration: BoxDecoration(
              color: isCurrent
                  ? _primary
                  : (isReceived
                        ? _primarySoft.withValues(alpha: 0.85)
                        : _primarySofter),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: isCurrent
                    ? _primary
                    : (isReceived ? _border : _border.withValues(alpha: 0.6)),
              ),
            ),
            child: Text(
              isReceived ? '${votes ?? 0}' : '--',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: votesFontSize,
                fontWeight: FontWeight.w900,
                color: isCurrent
                    ? _white
                    : (isReceived ? _primary : _textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildValidationTriggerChip(double scale) {
    int endedCount = 0;
    int matchedCount = 0;
    int mismatchedCount = 0;

    for (int i = 0; i < _cuServices.length; i++) {
      if (_cuHasEnded[i]) {
        endedCount++;
        final expected = _cuExpectedTotalPolled[i];
        final candSum = _cuVotes[i].values.fold<int>(0, (a, b) => a + b);
        if (expected != null && expected == candSum) {
          matchedCount++;
        } else {
          mismatchedCount++;
        }
      }
    }

    final bool hasMismatch = mismatchedCount > 0;
    final bool allMatched =
        _allConfiguredSlotsEnded && !hasMismatch && matchedCount > 0;
    final Color accent = hasMismatch
        ? _error
        : (allMatched ? _success : const Color(0xFFF59E0B));

    final String label = hasMismatch
        ? 'Mismatch ($mismatchedCount)'
        : (allMatched
              ? 'Verified ($endedCount)'
              : 'Validate ($endedCount/${_cuServices.length})');

    return Tooltip(
      message: 'View CU Total vs Candidate Sum Validation',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _showCuValidationSummaryDialog,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: (12 * scale).clamp(8.0, 20.0),
              vertical: (8 * scale).clamp(5.0, 14.0),
            ),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: accent, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hasMismatch
                      ? Icons.warning_amber_rounded
                      : (allMatched
                            ? Icons.verified_rounded
                            : Icons.fact_check_rounded),
                  size: _fs(16, scale, min: 13, max: 26),
                  color: accent,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: _fs(12.5, scale, min: 9.5, max: 22),
                    fontWeight: FontWeight.w800,
                    color: hasMismatch ? _error : _primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAllowedCuIdsFooter(double scale) {
    final completedCount = widget.allowedCuIds.where((id) {
      final rec = _sessionCuRecords[_normalizeCuId(id)];
      return rec != null &&
          (rec.state == _CuSessionState.matched ||
              rec.state == _CuSessionState.mismatched);
    }).length;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: (12 * scale).clamp(8.0, 20.0),
        vertical: (8 * scale).clamp(5.0, 14.0),
      ),
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _primary.withValues(alpha: 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: (10 * scale).clamp(6.0, 16.0),
              vertical: (6 * scale).clamp(4.0, 10.0),
            ),
            decoration: BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_user_rounded,
                  size: _fs(14, scale, min: 11, max: 22),
                  color: _white,
                ),
                const SizedBox(width: 6),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'REGISTERED CUs',
                      style: TextStyle(
                        fontSize: _fs(10.5, scale, min: 8.5, max: 16),
                        fontWeight: FontWeight.w800,
                        color: _white,
                        letterSpacing: 0.4,
                      ),
                    ),
                    Text(
                      '$completedCount / ${widget.allowedCuIds.length} Verified',
                      style: TextStyle(
                        fontSize: _fs(9.5, scale, min: 8, max: 15),
                        fontWeight: FontWeight.w600,
                        color: _white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: (10 * scale).clamp(6.0, 16.0)),
          Expanded(
            child: Row(
              children: [
                for (int i = 0; i < widget.allowedCuIds.length; i++) ...[
                  if (i > 0) SizedBox(width: (6 * scale).clamp(3.0, 10.0)),
                  Expanded(
                    child: _buildFooterCuIdChip(
                      i,
                      widget.allowedCuIds[i],
                      scale,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterCuIdChip(int index, String cuId, double scale) {
    final record = _sessionCuRecords[_normalizeCuId(cuId)];
    final state = record?.state ?? _CuSessionState.pending;

    late final Color bgColor;
    late final Color borderColor;
    late final Color badgeBg;
    late final Color badgeFg;
    late final Color textColor;
    late final IconData? statusIcon;
    late final String tooltipMsg;

    switch (state) {
      case _CuSessionState.active:
        bgColor = _headerLight;
        borderColor = _primary;
        badgeBg = _primary;
        badgeFg = _white;
        textColor = _primary;
        statusIcon = Icons.sensors_rounded;
        final slot = record?.cuSlotIndex;
        final slotName = slot != null ? 'CU-0${slot + 1}' : 'Active';
        tooltipMsg =
            '$cuId • Active on $slotName'
            '${record?.reportedTotal != null ? ' (Total Votes: ${record!.reportedTotal})' : ''}';
      case _CuSessionState.matched:
        bgColor = _success.withValues(alpha: 0.09);
        borderColor = _success.withValues(alpha: 0.6);
        badgeBg = _success;
        badgeFg = _white;
        textColor = _textPrimary;
        statusIcon = Icons.check_circle_rounded;
        tooltipMsg =
            '$cuId • Matched (Total: ${record?.reportedTotal ?? 0}, Cand Sum: ${record?.candidateSum ?? 0})';
      case _CuSessionState.mismatched:
        bgColor = _error.withValues(alpha: 0.08);
        borderColor = _error.withValues(alpha: 0.6);
        badgeBg = _error;
        badgeFg = _white;
        textColor = _error;
        statusIcon = Icons.warning_amber_rounded;
        tooltipMsg =
            '$cuId • Mismatched (Total: ${record?.reportedTotal ?? 'N/A'}, Cand Sum: ${record?.candidateSum ?? 0})';
      case _CuSessionState.pending:
        bgColor = _primarySofter;
        borderColor = _border;
        badgeBg = _primarySoft;
        badgeFg = _textSecondary;
        textColor = _textPrimary;
        statusIcon = null;
        tooltipMsg = '$cuId • Waiting for CU connection';
    }

    return Tooltip(
      message: tooltipMsg,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showFooterCuDetailDialog(index, cuId, record),
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: EdgeInsets.symmetric(
              horizontal: (7 * scale).clamp(4.0, 11.0),
              vertical: (6 * scale).clamp(4.0, 9.0),
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: borderColor,
                width: state == _CuSessionState.active ? 1.6 : 1.1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: (5 * scale).clamp(3.0, 7.0),
                    vertical: (1.5 * scale).clamp(1.0, 3.0),
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: _fs(10, scale, min: 8, max: 15),
                      fontWeight: FontWeight.w800,
                      color: badgeFg,
                    ),
                  ),
                ),
                SizedBox(width: (5 * scale).clamp(3.0, 7.0)),
                Expanded(
                  child: Text(
                    cuId,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: _fs(11.5, scale, min: 9, max: 18),
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                ),
                if (statusIcon != null) ...[
                  const SizedBox(width: 3),
                  Icon(
                    statusIcon,
                    size: _fs(13, scale, min: 10, max: 19),
                    color: state == _CuSessionState.active
                        ? _primary
                        : (state == _CuSessionState.matched
                              ? _success
                              : _error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showFooterCuDetailDialog(
    int index,
    String cuId,
    _CuSessionValidationRecord? record,
  ) {
    final state = record?.state ?? _CuSessionState.pending;
    final String statusText;
    final Color statusColor;
    switch (state) {
      case _CuSessionState.active:
        final slot = record?.cuSlotIndex;
        statusText = slot != null
            ? 'Currently Active on CU-0${slot + 1}'
            : 'Currently Active';
        statusColor = _primary;
      case _CuSessionState.matched:
        statusText = 'Completed — Total Votes Matched';
        statusColor = _success;
      case _CuSessionState.mismatched:
        statusText = 'Completed — Total Votes Mismatched';
        statusColor = _error;
      case _CuSessionState.pending:
        statusText = 'Pending — Not Yet Connected';
        statusColor = _textMuted;
    }

    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: _white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '#${index + 1}',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: statusColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cuId,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _textPrimary,
                            ),
                          ),
                          Text(
                            statusText,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _primarySofter,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'CU Total Votes Reported:',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${record?.reportedTotal ?? '--'}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Sum of Candidate Votes:',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            record != null ? '${record.candidateSum}' : '--',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: _white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'OK',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showCuValidationSummaryDialog() async {
    if (_isValidationDialogOpen || !mounted) return;
    _isValidationDialogOpen = true;

    final int slotCount = math.max(_cuServices.length, 4);
    int matchedCount = 0;
    int mismatchedCount = 0;

    for (int i = 0; i < slotCount; i++) {
      if (i < _cuServices.length &&
          _cuAuthorized[i] == true &&
          _cuHasEnded[i]) {
        final expected = _cuExpectedTotalPolled[i];
        final candSum = _cuVotes[i].values.fold<int>(0, (a, b) => a + b);
        if (expected != null && expected == candSum) {
          matchedCount++;
        } else {
          mismatchedCount++;
        }
      }
    }

    final bool anyMismatch = mismatchedCount > 0;
    final Color bannerAccent = anyMismatch ? _error : _success;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          backgroundColor: _white,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 660,
              maxHeight: MediaQuery.sizeOf(context).height * 0.88,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 18,
                  ),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_primary, _primaryDark],
                    ),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(18),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: bannerAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: bannerAccent.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Icon(
                          anyMismatch
                              ? Icons.warning_amber_rounded
                              : Icons.verified_rounded,
                          color: bannerAccent,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'CU Vote Count Validation',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: _white,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              anyMismatch
                                  ? '$mismatchedCount CU(s) mismatched • $matchedCount CU(s) matched'
                                  : '$matchedCount Control Unit(s) verified — All counts matched',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Body — All 4 CUs
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (int i = 0; i < slotCount; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          _buildValidationCuRowCard(i),
                        ],
                      ],
                    ),
                  ),
                ),

                // Footer OK button
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 15,
                  ),
                  decoration: const BoxDecoration(
                    color: _primarySofter,
                    border: Border(top: BorderSide(color: _border)),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(18),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 140,
                        child: ElevatedButton(
                          key: const ValueKey('cu_validation_ok_button'),
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primary,
                            foregroundColor: _white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'OK',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      _isValidationDialogOpen = false;
    }
  }

  Widget _buildValidationCuRowCard(int cuIndex) {
    final String cuLabel = 'CU-0${cuIndex + 1}';
    final bool configured = cuIndex < _cuServices.length;
    final String? serial = configured ? _cuSlnum[cuIndex] : null;
    final bool? authorized = configured ? _cuAuthorized[cuIndex] : null;
    final bool hasEnded = configured && _cuHasEnded[cuIndex];
    final int? reportedTotal = configured
        ? _cuExpectedTotalPolled[cuIndex]
        : null;
    final int candSum = configured
        ? _cuVotes[cuIndex].values.fold<int>(0, (a, b) => a + b)
        : 0;

    late final Color statusColor;
    late final IconData statusIcon;
    late final String statusTitle;
    late final String statusDetail;

    if (!configured || authorized == null) {
      statusColor = _textMuted;
      statusIcon = Icons.link_off_rounded;
      statusTitle = 'Not Connected';
      statusDetail = 'No validated data received for $cuLabel';
    } else if (authorized == false) {
      statusColor = const Color(0xFFD97706);
      statusIcon = Icons.block_rounded;
      statusTitle = 'Unlisted CU ID';
      statusDetail =
          'ID "${serial ?? ''}" is not in the 10 provided CU IDs (not counted)';
    } else if (!hasEnded) {
      statusColor = _primaryLight;
      statusIcon = Icons.hourglass_top_rounded;
      statusTitle = 'In Progress';
      statusDetail = 'Waiting for END signal from $cuLabel';
    } else if (reportedTotal != null && reportedTotal == candSum) {
      statusColor = _success;
      statusIcon = Icons.check_circle_rounded;
      statusTitle = 'Matched';
      statusDetail =
          'CU total votes ($reportedTotal) matched candidate sum ($candSum)';
    } else {
      statusColor = _error;
      statusIcon = Icons.cancel_rounded;
      statusTitle = 'Mismatched';
      if (reportedTotal == null) {
        statusDetail =
            'CU total votes was not received (candidate sum: $candSum)';
      } else {
        final diff = candSum - reportedTotal;
        final diffSign = diff > 0 ? '+' : '';
        statusDetail =
            'CU total ($reportedTotal) vs Candidate sum ($candSum) • Diff: $diffSign$diff';
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.38),
          width: 1.3,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              cuLabel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _white,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  serial != null && serial.isNotEmpty
                      ? 'CU ID: $serial'
                      : 'CU ID: --',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  statusDetail,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (authorized == true && hasEnded) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Total: ${reportedTotal ?? '--'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _textSecondary,
                  ),
                ),
                Text(
                  'Sum: $candSum',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _primary,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: statusColor.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(statusIcon, size: 16, color: statusColor),
                const SizedBox(width: 6),
                Text(
                  statusTitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCuDownloadButton(int cuIndex, String label, double scale) {
    return Builder(
      builder: (buttonContext) {
        return Material(
          color: Colors.transparent,
          child: Tooltip(
            message: 'Export $label',
            child: InkWell(
              onTap: () =>
                  _showCuExportPopup(buttonContext, cuIndex, label, scale),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: (9 * scale).clamp(6.0, 14.0),
                  vertical: (6 * scale).clamp(4.0, 10.0),
                ),
                decoration: BoxDecoration(
                  color: _primarySoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _primary.withOpacity(0.35),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _primary.withOpacity(0.08),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.download_rounded,
                  size: _fs(15, scale, min: 12.0, max: 24.0),
                  color: _primary,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showCuExportPopup(
    BuildContext buttonContext,
    int cuIndex,
    String label,
    double scale,
  ) async {
    final RenderBox? button = buttonContext.findRenderObject() as RenderBox?;
    final RenderBox? overlay =
        Navigator.of(buttonContext).overlay?.context.findRenderObject()
            as RenderBox?;
    if (button == null || overlay == null) return;

    final Offset buttonTopLeft = button.localToGlobal(
      Offset.zero,
      ancestor: overlay,
    );
    final Size buttonSize = button.size;
    final RelativeRect position = RelativeRect.fromRect(
      Rect.fromLTWH(
        buttonTopLeft.dx + buttonSize.width + 6,
        buttonTopLeft.dy,
        0,
        buttonSize.height,
      ),
      Offset.zero & overlay.size,
    );

    final selected = await showMenu<String>(
      context: buttonContext,
      position: position,
      color: _white,
      elevation: 8,
      shadowColor: _primary.withOpacity(0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _border, width: 1.2),
      ),
      items: [
        PopupMenuItem<String>(
          value: 'excel',
          height: (38 * scale).clamp(34.0, 48.0),
          padding: EdgeInsets.symmetric(
            horizontal: (12 * scale).clamp(10.0, 16.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.table_chart_rounded,
                  size: 16,
                  color: Color(0xFF107C41),
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Excel (.xlsx)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'pdf',
          height: (38 * scale).clamp(34.0, 48.0),
          padding: EdgeInsets.symmetric(
            horizontal: (12 * scale).clamp(10.0, 16.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.picture_as_pdf_rounded,
                  size: 16,
                  color: Color(0xFFD32F2F),
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'PDF (.pdf)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!mounted || selected == null) return;
    if (selected == 'excel') {
      await _exportToExcel(cuIndex: cuIndex, cuLabel: label);
    } else if (selected == 'pdf') {
      await _exportToPdf(cuIndex: cuIndex, cuLabel: label);
    }
  }

  Widget _buildCuPanelKeyValueDisplay(
    String title,
    String value,
    double titleFontSize,
    double valueFontSize,
    double scale,
  ) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: titleFontSize,
              fontWeight: FontWeight.w900,
              color: _textPrimary,
              letterSpacing: 0.5,
            ),
          ),
        ),
        SizedBox(height: (12 * scale).clamp(6.0, 24.0)),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: (24 * scale).clamp(12.0, 44.0),
            vertical: (12 * scale).clamp(6.0, 22.0),
          ),
          decoration: BoxDecoration(
            color: _primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _primary.withOpacity(0.25), width: 2),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: valueFontSize,
                fontWeight: FontWeight.w900,
                color: _primary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCuPanelPreDataDisplay(
    List<String> lines,
    double titleFontSize,
    double valueFontSize,
    double scale,
  ) {
    final lastLine = lines.last;
    final parts = lastLine.split(',');
    final rawKey = parts.isNotEmpty ? parts[0].trim().toUpperCase() : '';
    final rawVal = parts.length > 1
        ? parts[1].trim().replaceFirst(
            RegExp(r'^VOTES-', caseSensitive: false),
            '',
          )
        : '';

    final displayTitle = rawKey == 'TOTALPOLLED' ? 'TOTAL VOTES' : rawKey;
    if (displayTitle.isNotEmpty && rawVal.isNotEmpty) {
      return _buildCuPanelKeyValueDisplay(
        displayTitle,
        rawVal,
        titleFontSize,
        valueFontSize,
        scale,
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        lastLine,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: titleFontSize,
          fontWeight: FontWeight.w900,
          color: _textPrimary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildCuPanelWaiting(bool connected, double scale) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          connected ? Icons.hourglass_top_rounded : Icons.device_hub_rounded,
          size: _fs(36, scale, min: 22, max: 64),
          color: _textMuted.withOpacity(0.35),
        ),
        const SizedBox(height: 10),
        Text(
          connected ? 'Waiting...' : 'Connecting...',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: _fs(13, scale, min: 10, max: 26),
            color: _textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ExportCandidateRow {
  final int slNo;
  final String name;
  final int cuVotes;
  final int testVotes;
  final int validVotes;

  const _ExportCandidateRow({
    required this.slNo,
    required this.name,
    required this.cuVotes,
    required this.testVotes,
    required this.validVotes,
  });
}
