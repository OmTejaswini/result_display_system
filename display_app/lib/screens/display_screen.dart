import 'dart:async';
import 'package:flutter/material.dart';
import '../display_config.dart';
import '../display_server_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Display Screen
//
// Layout:
//   ┌────────────────────────────────────────────────────────────┐
//   │                        HEADER BAR                         │
//   ├──────────────────────────┬─────────────────────────────────┤
//   │   LEFT PANEL             │   RIGHT PANEL                   │
//   │   CU-A + CU-B            │   Cumulative Totals (All CUs)   │
//   │   (Live data from        │   (Sum of all 4 CUs, ranked)    │
//   │    assigned CUs)         │                                 │
//   ├──────────────────────────┴─────────────────────────────────┤
//   │                     LOG PANEL (collapsible)                │
//   └────────────────────────────────────────────────────────────┘
// ─────────────────────────────────────────────────────────────────────────────

class DisplayScreen extends StatefulWidget {
  final DisplayServerService server;

  const DisplayScreen({super.key, required this.server});

  @override
  State<DisplayScreen> createState() => _DisplayScreenState();
}

class _DisplayScreenState extends State<DisplayScreen>
    with TickerProviderStateMixin {
  // ── Theme ─────────────────────────────────────────────────────────────────
  static const Color _primary = Color(0xFF1A1A42);
  static const Color _primaryLight = Color(0xFF3D3D7A);
  static const Color _primaryDark = Color(0xFF12122E);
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
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _headerLight = Color(0xFFEEF2FF);
  static const Color _logBg = Color(0xFF0F0F1E);

  // CU accent colors — same as main app
  static const List<Color> _cuColors = [
    Color(0xFF6366F1), // CU1 - indigo
    Color(0xFF0EA5E9), // CU2 - sky blue
    Color(0xFF10B981), // CU3 - emerald
    Color(0xFFF59E0B), // CU4 - amber
  ];

  // Log level colors
  static const Map<LogLevel, Color> _logColors = {
    LogLevel.info: Color(0xFF94A3B8),
    LogLevel.success: Color(0xFF10B981),
    LogLevel.warning: Color(0xFFF59E0B),
    LogLevel.error: Color(0xFFEF4444),
    LogLevel.data: Color(0xFF6366F1),
  };

  // ── State ─────────────────────────────────────────────────────────────────
  DisplaySnapshot _snapshot = DisplaySnapshot.empty();
  bool _masterConnected = false;
  bool _logPanelExpanded = true;
  bool _serverStarted = false;
  String? _serverError;

  // Flash animations for updated candidates
  final Map<String, AnimationController> _flashAnimations = {};

  // Log scroll controller
  final ScrollController _logScrollController = ScrollController();

  StreamSubscription<DisplaySnapshot>? _snapshotSub;
  StreamSubscription<LogEntry>? _logSub;

  // Last snapshot time for staleness indicator
  DateTime? _lastSnapshotTime;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startServer());
  }

  Future<void> _startServer() async {
    try {
      await widget.server.start();
      if (mounted) {
        setState(() {
          _serverStarted = true;
          _serverError = null;
        });
      }

      _snapshotSub = widget.server.snapshots.listen(_onSnapshot);
      _logSub = widget.server.logStream.listen(_onLog);
    } catch (e) {
      if (mounted) {
        setState(() {
          _serverError = e.toString();
        });
      }
    }
  }

  void _onSnapshot(DisplaySnapshot snapshot) {
    if (!mounted) return;
    final prev = _snapshot;
    setState(() {
      _snapshot = snapshot;
      _masterConnected = widget.server.masterConnected;
      _lastSnapshotTime = DateTime.now();
    });

    // Flash candidates whose counts changed.
    for (final name in snapshot.candidateNames) {
      final newTotal = snapshot.totals[name] ?? 0;
      final oldTotal = prev.totals[name] ?? 0;
      if (newTotal != oldTotal) {
        _flashCandidate(name);
      }
    }
  }

  void _onLog(LogEntry entry) {
    if (!mounted) return;
    setState(() {}); // Rebuild to show new log entry.
    // Auto-scroll log to bottom.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScrollController.hasClients) {
        _logScrollController.animateTo(
          _logScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _flashCandidate(String name) {
    if (!_flashAnimations.containsKey(name)) {
      final ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 700),
      );
      _flashAnimations[name] = ctrl;
    }
    _flashAnimations[name]!.forward(from: 0);
  }

  @override
  void dispose() {
    _snapshotSub?.cancel();
    _logSub?.cancel();
    for (final ctrl in _flashAnimations.values) {
      ctrl.dispose();
    }
    _logScrollController.dispose();
    super.dispose();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgPrimary,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // Header
              _buildHeader(),
              const SizedBox(height: 10),

              // Error banner if server failed
              if (_serverError != null) ...[
                _buildErrorBanner(_serverError!),
              ] else ...[
                // Main content (left + right panels)
                Expanded(
                  flex: _logPanelExpanded ? 3 : 5,
                  child: _buildMainContent(),
                ),
                const SizedBox(height: 8),
                // Log panel
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: _logPanelExpanded ? 200 : 36,
                  child: _buildLogPanel(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Header ─────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_primary, _primaryDark],
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          // Logo + title
          const Icon(Icons.monitor_rounded, color: _white, size: 22),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                DisplayConfig.displayName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: _white,
                  letterSpacing: -0.3,
                ),
              ),
              Text(
                'Result Display System — ${DisplayConfig.assignedCUs.join(" + ")} | All CUs Totals',
                style: TextStyle(
                  fontSize: 10,
                  color: _white.withOpacity(0.65),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),

          // Server status chip
          _buildStatusChip(
            _serverStarted ? 'SERVER ACTIVE' : 'STARTING...',
            _serverStarted ? _success : _warning,
          ),
          const SizedBox(width: 8),

          // Master connection chip
          _buildStatusChip(
            _masterConnected ? 'MASTER CONNECTED' : 'WAITING FOR MASTER',
            _masterConnected ? _success : _warning,
          ),
          const SizedBox(width: 8),

          // Last snapshot time
          if (_lastSnapshotTime != null) ...[
            _buildStatusChip(
              'LAST: ${_formatTime(_lastSnapshotTime!)}',
              _success.withOpacity(0.8),
            ),
            const SizedBox(width: 8),
          ],

          const Spacer(),

          // CU status dots
          ...DisplayConfig.allCuIds.asMap().entries.map((e) {
            final cuId = e.value;
            final connected =
                _snapshot.cuStatus[cuId] == true;
            return Padding(
              padding: const EdgeInsets.only(left: 5),
              child: _buildCuDot(cuId, connected, _cuColors[e.key]),
            );
          }),

          const SizedBox(width: 12),
          Container(
            width: 1,
            height: 32,
            color: _white.withOpacity(0.2),
          ),
          const SizedBox(width: 12),

          // Grand total badge
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _white.withOpacity(0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.how_to_vote_rounded,
                    color: _white, size: 14),
                const SizedBox(width: 5),
                Text(
                  'TOTAL: ${_snapshot.grandTotal}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: _white,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Toggle log panel button
          _buildIconBtn(
            _logPanelExpanded
                ? Icons.expand_more_rounded
                : Icons.expand_less_rounded,
            () => setState(
                () => _logPanelExpanded = !_logPanelExpanded),
            tooltip: _logPanelExpanded ? 'Hide Logs' : 'Show Logs',
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Widget _buildStatusChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                    color: color.withOpacity(0.6),
                    blurRadius: 4,
                    spreadRadius: 1),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCuDot(String cuId, bool connected, Color accentColor) {
    return Tooltip(
      message: '$cuId: ${connected ? "Connected" : "Offline"}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: connected
              ? accentColor.withOpacity(0.2)
              : _white.withOpacity(0.07),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: connected
                ? accentColor.withOpacity(0.6)
                : _white.withOpacity(0.15),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: connected
                    ? accentColor
                    : _white.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              cuId,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: connected
                    ? accentColor
                    : _white.withOpacity(0.4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconBtn(IconData icon, VoidCallback onTap,
      {String? tooltip}) {
    final btn = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _white.withOpacity(0.12),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: _white.withOpacity(0.22)),
          ),
          child: Icon(icon, color: _white, size: 17),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip, child: btn) : btn;
  }

  Widget _buildErrorBanner(String error) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _error.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _error.withOpacity(0.4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: _error, size: 48),
            const SizedBox(height: 16),
            const Text(
              'Server Failed to Start',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _error,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: _textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Check:\n'
              '• Port 65433 is not already in use\n'
              '• Firewall allows inbound connections on this port\n'
              '• display_config.dart has correct settings',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: _textMuted,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Main Content: Left (CU data) + Right (Cumulative) ─────────────────────

  Widget _buildMainContent() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left panel: Live data from assigned CUs
        Expanded(
          flex: 1,
          child: Padding(
            padding: const EdgeInsets.only(right: 5),
            child: _buildLeftPanel(),
          ),
        ),
        // Right panel: Cumulative totals of ALL CUs
        Expanded(
          flex: 1,
          child: Padding(
            padding: const EdgeInsets.only(left: 5),
            child: _buildCumulativePanel(),
          ),
        ),
      ],
    );
  }

  // ── LEFT PANEL: CU-A + CU-B live data ─────────────────────────────────────

  Widget _buildLeftPanel() {
    final assignedCUs = DisplayConfig.assignedCUs;
    final candidates = _snapshot.candidateNames;

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _primary, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.13),
            blurRadius: 22,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        children: [
          // Panel header
          _buildPanelHeader(
            title: DisplayConfig.leftPanelLabel,
            subtitle:
                '${_masterConnected ? "Live" : "Cached"} data — ${candidates.length} candidates',
            icon: Icons.how_to_vote_rounded,
            cuIds: assignedCUs,
            isLive: _masterConnected,
          ),

          // Column headers
          _buildLeftColumnHeaders(assignedCUs),

          // Candidate rows
          Expanded(
            child: candidates.isEmpty
                ? _buildEmptyState(
                    _masterConnected
                        ? 'Waiting for data from master...'
                        : 'No data yet — waiting for master to connect',
                    _masterConnected
                        ? Icons.hourglass_empty_rounded
                        : Icons.wifi_off_rounded,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                        vertical: 4, horizontal: 6),
                    itemCount: candidates.length,
                    itemBuilder: (context, index) {
                      final name = candidates[index];
                      return _buildLeftCandidateRow(
                          name, assignedCUs, index);
                    },
                  ),
          ),

          // Footer totals
          _buildLeftFooter(assignedCUs),
        ],
      ),
    );
  }

  Widget _buildPanelHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<String> cuIds,
    required bool isLive,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: const BoxDecoration(
        color: _primary,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(11),
          topRight: Radius.circular(11),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: _white, size: 15),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _white,
                    letterSpacing: 0.2,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 10,
                    color: _white.withOpacity(0.6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          // CU badges
          ...cuIds.asMap().entries.map((e) {
            final cuId = e.value;
            final idx = DisplayConfig.allCuIds.indexOf(cuId);
            final color = idx >= 0 ? _cuColors[idx] : _white;
            final connected = _snapshot.cuStatus[cuId] == true;
            return Padding(
              padding: const EdgeInsets.only(left: 4),
              child: _buildMiniCuBadge(cuId, connected, color),
            );
          }),
          const SizedBox(width: 8),
          // Live indicator
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: (isLive ? _success : _warning).withOpacity(0.2),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: (isLive ? _success : _warning).withOpacity(0.5),
              ),
            ),
            child: Text(
              isLive ? '● LIVE' : '○ OFFLINE',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: isLive ? _success : _warning,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniCuBadge(String cuId, bool connected, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: connected
            ? color.withOpacity(0.25)
            : _white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: connected
              ? color.withOpacity(0.6)
              : _white.withOpacity(0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: connected ? color : _white.withOpacity(0.35),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            cuId,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: connected ? color : _white.withOpacity(0.45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftColumnHeaders(List<String> cuIds) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: const BoxDecoration(
        color: _headerLight,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
      ),
      child: Row(
        children: [
          // Rank column
          const SizedBox(
            width: 36,
            child: Text(
              '#',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _primary,
              ),
            ),
          ),
          // Candidate name column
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
          // One column per CU
          ...cuIds.asMap().entries.map((e) {
            final idx = DisplayConfig.allCuIds.indexOf(e.value);
            final color = idx >= 0 ? _cuColors[idx] : _primary;
            return SizedBox(
              width: 80,
              child: Text(
                e.value,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            );
          }),
          // Sub-total column
          const SizedBox(
            width: 80,
            child: Text(
              'Sub-Total',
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
    );
  }

  Widget _buildLeftCandidateRow(
      String name, List<String> cuIds, int index) {
    final animCtrl = _flashAnimations[name];

    // Compute sub-total for just the assigned CUs
    final subTotal = cuIds.fold<int>(
      0,
      (sum, cuId) => sum + (_snapshot.cuCounts[cuId]?[name] ?? 0),
    );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: index.isEven
            ? _bgCardAlt.withOpacity(0.5)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          // Rank
          SizedBox(
            width: 36,
            child: Text(
              '${index + 1}.',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _textMuted,
              ),
            ),
          ),
          // Candidate name
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Count per CU
          ...cuIds.asMap().entries.map((e) {
            final cuId = e.value;
            final idx = DisplayConfig.allCuIds.indexOf(cuId);
            final color = idx >= 0 ? _cuColors[idx] : _primary;
            final count = _snapshot.cuCounts[cuId]?[name] ?? 0;

            return AnimatedBuilder(
              animation: animCtrl ?? kAlwaysDismissedAnimation,
              builder: (context, _) {
                final flash = animCtrl != null
                    ? (1 - animCtrl.value).clamp(0.0, 1.0)
                    : 0.0;
                return SizedBox(
                  width: 80,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Color.lerp(
                          color.withOpacity(0.1),
                          color.withOpacity(0.35),
                          flash,
                        ),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        '$count',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          }),
          // Sub-total
          SizedBox(
            width: 80,
            child: Center(
              child: AnimatedBuilder(
                animation: animCtrl ?? kAlwaysDismissedAnimation,
                builder: (context, _) {
                  final flash = animCtrl != null
                      ? (1 - animCtrl.value).clamp(0.0, 1.0)
                      : 0.0;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        _primary.withOpacity(0.08),
                        _primary.withOpacity(0.22),
                        flash,
                      ),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: _primary.withOpacity(0.2),
                      ),
                    ),
                    child: Text(
                      '$subTotal',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _primary,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftFooter(List<String> cuIds) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: const BoxDecoration(
        color: _headerLight,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(11),
          bottomRight: Radius.circular(11),
        ),
        border: Border(top: BorderSide(color: _border, width: 1)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 36),
          const Expanded(
            child: Text(
              'TOTAL VOTES',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: _primary,
                letterSpacing: 0.3,
              ),
            ),
          ),
          // Total per CU
          ...cuIds.asMap().entries.map((e) {
            final cuId = e.value;
            final idx = DisplayConfig.allCuIds.indexOf(cuId);
            final color = idx >= 0 ? _cuColors[idx] : _primary;
            final total = (_snapshot.cuCounts[cuId] ?? {})
                .values
                .fold<int>(0, (a, b) => a + b);
            return SizedBox(
              width: 80,
              child: Text(
                '$total',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            );
          }),
          // Sub-total column footer
          SizedBox(
            width: 80,
            child: Text(
              '${cuIds.fold<int>(0, (sum, cuId) => sum + ((_snapshot.cuCounts[cuId] ?? {}).values.fold<int>(0, (a, b) => a + b)))}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: _primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── RIGHT PANEL: Cumulative totals ─────────────────────────────────────────

  Widget _buildCumulativePanel() {
    final candidates = _snapshot.candidateNames;
    final grandTotal = _snapshot.grandTotal;

    // Sort by total descending
    final sorted = List<String>.from(candidates)
      ..sort((a, b) =>
          (_snapshot.totals[b] ?? 0)
              .compareTo(_snapshot.totals[a] ?? 0));

    final maxTotal =
        sorted.isNotEmpty ? (_snapshot.totals[sorted[0]] ?? 1) : 1;

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _primaryLight, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: _primaryLight.withOpacity(0.2),
            blurRadius: 24,
            offset: const Offset(0, 8),
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 16, vertical: 11),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_primaryLight, _primary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(11),
                topRight: Radius.circular(11),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.bar_chart_rounded,
                    color: _white, size: 16),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Cumulative Totals — All 4 CUs',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _white,
                          letterSpacing: 0.2,
                        ),
                      ),
                      Text(
                        'CU1 + CU2 + CU3 + CU4 combined',
                        style: TextStyle(
                          fontSize: 10,
                          color: Color(0xAAFFFFFF),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                // Grand total badge
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                        color: _white.withOpacity(0.3)),
                  ),
                  child: Text(
                    'GRAND TOTAL: $grandTotal',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: _white,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Column headers
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 10, vertical: 8),
            decoration: const BoxDecoration(
              color: _headerLight,
              border:
                  Border(bottom: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 36,
                  child: Text(
                    'Rank',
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
                // Per-CU breakdown headers
                ...DisplayConfig.allCuIds.asMap().entries.map((e) {
                  final idx = e.key;
                  final color = _cuColors[idx];
                  return SizedBox(
                    width: 52,
                    child: Text(
                      e.value,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  );
                }),
                const SizedBox(
                  width: 80,
                  child: Text(
                    'Total',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _primary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Sorted candidate rows
          Expanded(
            child: sorted.isEmpty
                ? _buildEmptyState(
                    'Waiting for cumulative data...',
                    Icons.hourglass_empty_rounded,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                        vertical: 4, horizontal: 6),
                    itemCount: sorted.length,
                    itemBuilder: (context, index) {
                      final name = sorted[index];
                      final total =
                          _snapshot.totals[name] ?? 0;
                      final pct = maxTotal > 0
                          ? total / maxTotal
                          : 0.0;
                      return _buildCumulativeRow(
                          name, total, pct, index, maxTotal);
                    },
                  ),
          ),

          // Footer: grand total
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 10, vertical: 10),
            decoration: const BoxDecoration(
              color: _headerLight,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(11),
                bottomRight: Radius.circular(11),
              ),
              border: Border(
                  top: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              children: [
                const SizedBox(width: 36),
                const Expanded(
                  child: Text(
                    'GRAND TOTAL',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: _primary,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                // Per-CU totals in footer
                ...DisplayConfig.allCuIds.asMap().entries.map((e) {
                  final cuId = e.value;
                  final idx = e.key;
                  final color = _cuColors[idx];
                  final cuTotal =
                      (_snapshot.cuCounts[cuId] ?? {})
                          .values
                          .fold<int>(0, (a, b) => a + b);
                  return SizedBox(
                    width: 52,
                    child: Text(
                      '$cuTotal',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: color,
                      ),
                    ),
                  );
                }),
                SizedBox(
                  width: 80,
                  child: Text(
                    '$grandTotal',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: _primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCumulativeRow(
    String name,
    int total,
    double barPercent,
    int index,
    int maxTotal,
  ) {
    final animCtrl = _flashAnimations[name];

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding:
          const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: index.isEven
            ? _bgCardAlt.withOpacity(0.5)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          // Rank number with medal for top 3
          SizedBox(
            width: 36,
            child: index < 3
                ? Text(
                    ['🥇', '🥈', '🥉'][index],
                    style: const TextStyle(fontSize: 16),
                  )
                : Text(
                    '${index + 1}.',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _textMuted,
                    ),
                  ),
          ),
          // Candidate name + progress bar
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: barPercent.clamp(0.0, 1.0),
                    backgroundColor: _primary.withOpacity(0.07),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _primaryLight.withOpacity(0.75),
                    ),
                    minHeight: 5,
                  ),
                ),
              ],
            ),
          ),
          // Per-CU counts
          ...DisplayConfig.allCuIds.asMap().entries.map((e) {
            final cuId = e.value;
            final idx = e.key;
            final color = _cuColors[idx];
            final count =
                _snapshot.cuCounts[cuId]?[name] ?? 0;
            return SizedBox(
              width: 52,
              child: Text(
                '$count',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color.withOpacity(0.9),
                ),
              ),
            );
          }),
          // Total
          SizedBox(
            width: 80,
            child: Center(
              child: AnimatedBuilder(
                animation: animCtrl ?? kAlwaysDismissedAnimation,
                builder: (context, _) {
                  final flash = animCtrl != null
                      ? (1 - animCtrl.value).clamp(0.0, 1.0)
                      : 0.0;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        _primaryLight.withOpacity(0.1),
                        _primaryLight.withOpacity(0.3),
                        flash,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _primaryLight.withOpacity(0.25),
                      ),
                    ),
                    child: Text(
                      '$total',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: _primary,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Log Panel ──────────────────────────────────────────────────────────────

  Widget _buildLogPanel() {
    final logs = widget.server.logHistory;

    return Container(
      decoration: BoxDecoration(
        color: _logBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primaryLight.withOpacity(0.4)),
      ),
      child: Column(
        children: [
          // Log panel header (always visible)
          GestureDetector(
            onTap: () =>
                setState(() => _logPanelExpanded = !_logPanelExpanded),
            child: Container(
              height: 36,
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
              decoration: BoxDecoration(
                color: _primary.withOpacity(0.85),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(11),
                  topRight: const Radius.circular(11),
                  bottomLeft: _logPanelExpanded
                      ? Radius.zero
                      : const Radius.circular(11),
                  bottomRight: _logPanelExpanded
                      ? Radius.zero
                      : const Radius.circular(11),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.terminal_rounded,
                      color: _success, size: 14),
                  const SizedBox(width: 8),
                  const Text(
                    'SYSTEM LOG',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _success,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${logs.length} entries',
                      style: TextStyle(
                        fontSize: 9,
                        color: _success.withOpacity(0.8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _logPanelExpanded
                        ? Icons.expand_more_rounded
                        : Icons.expand_less_rounded,
                    color: _white.withOpacity(0.5),
                    size: 16,
                  ),
                ],
              ),
            ),
          ),

          // Log entries (only visible when expanded)
          if (_logPanelExpanded)
            Expanded(
              child: logs.isEmpty
                  ? Center(
                      child: Text(
                        'No log entries yet...',
                        style: TextStyle(
                          color: _white.withOpacity(0.3),
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _logScrollController,
                      padding: const EdgeInsets.symmetric(
                          vertical: 4, horizontal: 8),
                      itemCount: logs.length,
                      itemBuilder: (context, index) {
                        return _buildLogEntry(logs[index]);
                      },
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildLogEntry(LogEntry entry) {
    final color =
        _logColors[entry.level] ?? const Color(0xFF94A3B8);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timestamp
          Text(
            entry.formattedTime,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              color: _white.withOpacity(0.3),
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(width: 8),
          // Level tag
          Container(
            width: 38,
            padding:
                const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              entry.levelTag,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: color,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Message + detail
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.message,
                  style: TextStyle(
                    fontSize: 11,
                    color: _white.withOpacity(0.85),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (entry.detail != null)
                  Text(
                    '  → ${entry.detail}',
                    style: TextStyle(
                      fontSize: 10,
                      color: _white.withOpacity(0.4),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Empty state ────────────────────────────────────────────────────────────

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 42, color: _textMuted.withOpacity(0.35)),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: _textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Listening on port ${DisplayConfig.listenPort}',
            style: TextStyle(
              fontSize: 12,
              color: _textMuted.withOpacity(0.6),
            ),
          ),
        ],
      ),
    );
  }
}
