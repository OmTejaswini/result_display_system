import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:io';
import '../app_config.dart';
import '../display_web_config.dart';
import '../database/database.dart';
import '../services/data_coordinator.dart';
import '../services/display_server_service.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class CountingScreen extends StatefulWidget {
  const CountingScreen({super.key});

  @override
  State<CountingScreen> createState() => _CountingScreenState();
}

class _CountingScreenState extends State<CountingScreen>
    with TickerProviderStateMixin {
  late final AppDatabase _database;
  late final DataCoordinator _coordinator;

  StreamSubscription<DataUpdate>? _updateSub;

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
  static const Color _headerLight = Color(0xFFEEF2FF);
  static const Color _logBg = Color(0xFF0F0F1E);

  static const Map<DisplayLogLevel, Color> _logColors = {
    DisplayLogLevel.info: Color(0xFF94A3B8),
    DisplayLogLevel.success: Color(0xFF10B981),
    DisplayLogLevel.warning: Color(0xFFF59E0B),
    DisplayLogLevel.error: Color(0xFFEF4444),
    DisplayLogLevel.data: Color(0xFF6366F1),
  };

  // CU accent colors for visual differentiation.
  static const List<Color> _cuColors = [
    Color(0xFF6366F1), // CU1 - indigo
    Color(0xFF0EA5E9), // CU2 - sky blue
    Color(0xFF10B981), // CU3 - emerald
    Color(0xFFF59E0B), // CU4 - amber
  ];

  // ── State ─────────────────────────────────────────────────────────────────
  bool _serverStarted = false;
  String? _serverError;

  // Log panel state.
  bool _logPanelExpanded = false;
  final ScrollController _logScrollController = ScrollController();
  StreamSubscription<DisplayLogEntry>? _displayLogSub;

  // Animation controllers for count updates.
  final Map<String, AnimationController> _countAnimations = {};

  // ─────────────────────────────────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _database = AppDatabase();
    _coordinator = DataCoordinator(database: _database);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _startSystem();
    });
  }

  Future<void> _startSystem() async {
    try {
      await _coordinator.start();
      if (mounted) {
        setState(() {
          _serverStarted = true;
          _serverError = null;
        });
      }
      _updateSub = _coordinator.updates.listen(_onDataUpdate);
      // Subscribe to display log stream for the log panel.
      _displayLogSub = _coordinator.displayLogStream.listen((_) {
        if (mounted) setState(() {});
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
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _serverError = e.toString();
        });
      }
    }
  }

  void _onDataUpdate(DataUpdate update) {
    if (!mounted) return;
    setState(() {});
    // Trigger flash animation for updated candidate.
    if (update.candidateName != null) {
      _flashCandidate(update.candidateName!);
    }
  }

  void _flashCandidate(String name) {
    if (!_countAnimations.containsKey(name)) {
      final ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      );
      _countAnimations[name] = ctrl;
    }
    _countAnimations[name]!.forward(from: 0);
  }

  @override
  void dispose() {
    _updateSub?.cancel();
    _displayLogSub?.cancel();
    for (final ctrl in _countAnimations.values) {
      ctrl.dispose();
    }
    _logScrollController.dispose();
    _coordinator.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Actions
  // ─────────────────────────────────────────────────────────────────────────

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
                    _buildBulletPoint('Delete all stored vote counts'),
                    const SizedBox(height: 4),
                    _buildBulletPoint('Reset cumulative totals to zero'),
                    const SizedBox(height: 4),
                    _buildBulletPoint('Clear all CU data from the database'),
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
                        await _coordinator.hardReset();
                        if (mounted) setState(() {});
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

  Future<void> _handleExportData() async {
    try {
      final allData = await _database.getAllDataForExport();
      if (allData.isEmpty) {
        _showInfoDialog(
          icon: Icons.warning_amber_rounded,
          iconColor: const Color(0xFFD97706),
          iconBgColor: const Color(0xFFFEF3C7),
          title: 'No Data Available',
          description: 'There is no voting data available to export.',
        );
        return;
      }

      List<List<dynamic>> csvData = [
        ['CU ID', 'Candidate Name', 'Vote Count', 'Updated At'],
      ];
      for (final row in allData) {
        csvData.add([
          row.cuId,
          row.candidateName,
          row.voteCount,
          DateFormat('yyyy-MM-dd HH:mm:ss').format(row.updatedAt),
        ]);
      }

      final csv = const ListToCsvConverter().convert(csvData);
      final directory =
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final filePath = p.join(directory.path, 'election_data_$timestamp.csv');
      await File(filePath).writeAsString(csv);

      if (mounted) {
        _showInfoDialog(
          icon: Icons.check_circle_rounded,
          iconColor: _success,
          iconBgColor: _success.withOpacity(0.15),
          title: 'Export Successful',
          description: 'Exported ${allData.length} records to:\n$filePath',
        );
      }
    } catch (e) {
      if (mounted) {
        _showInfoDialog(
          icon: Icons.error_rounded,
          iconColor: _error,
          iconBgColor: _error.withOpacity(0.15),
          title: 'Export Failed',
          description: '$e',
        );
      }
    }
  }

  void _showInfoDialog({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String description,
  }) {
    showDialog(
      context: context,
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

  // ─────────────────────────────────────────────────────────────────────────
  // Build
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
              if (_serverError != null)
                _buildErrorBanner(_serverError!)
              else ...[
                Expanded(
                  flex: _logPanelExpanded ? 3 : 5,
                  child: _buildMainContent(),
                ),
                const SizedBox(height: 8),
                // Collapsible display transmission log panel.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: _logPanelExpanded ? 180 : 34,
                  child: _buildDisplayLogPanel(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Header
  // ─────────────────────────────────────────────────────────────────────────

  /// Opens a display URL in the system default browser.
  Future<void> _openDisplayInBrowser(String url) async {
    try {
      await Process.run('cmd', ['/c', 'start', '', url]);
    } catch (e) {
      if (mounted) {
        _showInfoDialog(
          icon: Icons.open_in_browser_rounded,
          iconColor: _textSecondary,
          iconBgColor: const Color(0xFFEEF2FF),
          title: 'Open Display Manually',
          description: 'Could not auto-open the browser.\n\nOpen this URL manually:\n$url',
        );
      }
    }
  }

  /// Copies a URL to the clipboard and shows a brief tooltip.
  void _copyUrl(String url) {
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied: $url'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildHeaderPanel() {
    final connectedCUs = AppConfig.cuIds
        .where((id) => _coordinator.cuConnected[id] == true)
        .length;
    final d1Clients = _coordinator.display1ClientCount;
    final d2Clients = _coordinator.display2ClientCount;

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
          const Icon(Icons.how_to_vote_rounded, color: _white, size: 22),
          const SizedBox(width: 10),
          const Text(
            'Result Display System',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(width: 16),
          // Web server status.
          _buildStatusChip(
            _serverStarted ? 'WEB :${DisplayWebConfig.httpPort}' : 'STARTING...',
            _serverStarted ? _success : const Color(0xFFF59E0B),
          ),
          const SizedBox(width: 10),
          _buildStatusChip(
            'CU: $connectedCUs/${AppConfig.totalCUs}',
            connectedCUs > 0 ? _success : _error,
          ),
          const SizedBox(width: 10),
          // Display 1 client count chip.
          _buildStatusChip(
            'D1: $d1Clients',
            d1Clients > 0 ? _success : const Color(0xFFF59E0B),
          ),
          const SizedBox(width: 6),
          // Display 2 client count chip.
          _buildStatusChip(
            'D2: $d2Clients',
            d2Clients > 0 ? _success : const Color(0xFFF59E0B),
          ),
          const SizedBox(width: 10),
          // Open Display 1 button.
          if (_serverStarted) ...[
            Tooltip(
              message: 'Open Display 1 (${DisplayWebConfig.display1Url})',
              child: _buildDisplayOpenButton(
                'D1',
                const Color(0xFF6366F1),
                () => _openDisplayInBrowser(DisplayWebConfig.display1Url),
                onLongPress: () => _copyUrl(DisplayWebConfig.display1Url),
              ),
            ),
            const SizedBox(width: 6),
            // Open Display 2 button.
            Tooltip(
              message: 'Open Display 2 (${DisplayWebConfig.display2Url})',
              child: _buildDisplayOpenButton(
                'D2',
                const Color(0xFF0EA5E9),
                () => _openDisplayInBrowser(DisplayWebConfig.display2Url),
                onLongPress: () => _copyUrl(DisplayWebConfig.display2Url),
              ),
            ),
          ],
          const Spacer(),
          // CU indicator dots.
          ...AppConfig.cuIds.asMap().entries.map((e) {
            final connected = _coordinator.cuConnected[e.value] == true;
            return Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _buildCuDot(e.value, connected, _cuColors[e.key]),
            );
          }),
          const SizedBox(width: 12),
          Container(width: 1, height: 36, color: _white.withOpacity(0.2)),
          const SizedBox(width: 12),
          _buildIconButton(Icons.download_rounded, _handleExportData),
          const SizedBox(width: 8),
          // Log toggle button.
          Tooltip(
            message: _logPanelExpanded
                ? 'Hide System Event & Transmission Logs'
                : 'Show System Event & Transmission Logs',
            child: _buildIconButton(
              _logPanelExpanded
                  ? Icons.terminal_rounded
                  : Icons.terminal_rounded,
              () => setState(() => _logPanelExpanded = !_logPanelExpanded),
              color: _logPanelExpanded
                  ? const Color(0xFF10B981).withOpacity(0.4)
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          _buildIconButton(
            Icons.restart_alt_rounded,
            _handleHardReset,
            color: _error.withOpacity(0.8),
          ),
        ],
      ),
    );
  }

  /// A compact button to open or copy a display URL.
  Widget _buildDisplayOpenButton(
    String label,
    Color accentColor,
    VoidCallback onTap, {
    VoidCallback? onLongPress,
  }) {
    return GestureDetector(
      onLongPress: onLongPress,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.22),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: accentColor.withOpacity(0.55)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.open_in_browser_rounded,
                    color: _white, size: 13),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _white,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
                  spreadRadius: 1,
                ),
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
              letterSpacing: 0.5,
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: connected
              ? accentColor.withOpacity(0.2)
              : _white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(8),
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
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: connected ? accentColor : _white.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              cuId,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: connected ? accentColor : _white.withOpacity(0.4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconButton(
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
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: color ?? _white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _white.withOpacity(0.25)),
          ),
          child: Icon(icon, color: _white, size: 18),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String error) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _error.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _error.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: _error),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Server error: $error',
              style: const TextStyle(
                color: _error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(onPressed: _startSystem, child: const Text('Retry')),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Main content: 3-column layout
  //   [CU1 | CU2] | [CU3 | CU4] | [Cumulative Totals]
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildMainContent() {
    final candidates = _coordinator.candidateNames;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left group: CU1 + CU2
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _buildCuGroupPanel(
              groupLabel: 'Display 1',
              cuIds: AppConfig.display1CUs,
              candidates: candidates,
            ),
          ),
        ),
        // Center group: CU3 + CU4
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _buildCuGroupPanel(
              groupLabel: 'Display 2',
              cuIds: AppConfig.display2CUs,
              candidates: candidates,
            ),
          ),
        ),
        // Right: Cumulative totals panel
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: _buildCumulativeTotalsPanel(candidates),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CU Group Panel (shows 2 CUs side by side)
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildCuGroupPanel({
    required String groupLabel,
    required List<String> cuIds,
    required List<String> candidates,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primary, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: _primary.withOpacity(0.12),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Group header.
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
                const Icon(Icons.monitor, color: _white, size: 15),
                const SizedBox(width: 6),
                Text(
                  groupLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _white,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 8),
                ...cuIds.asMap().entries.map((e) {
                  final cuId = e.value;
                  final colorIdx = AppConfig.cuIds.indexOf(cuId);
                  final color = colorIdx >= 0 ? _cuColors[colorIdx] : _white;
                  final connected = _coordinator.cuConnected[cuId] == true;
                  return Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: _buildMiniCuBadge(cuId, connected, color),
                  );
                }),
              ],
            ),
          ),

          // Column headers: #, Candidate, CU-A, CU-B.
          _buildGroupColumnHeaders(cuIds),

          // Candidate rows.
          Expanded(
            child: candidates.isEmpty
                ? _buildEmptyState(
                    'Waiting for data...',
                    Icons.hourglass_empty_rounded,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 6,
                    ),
                    itemCount: candidates.length,
                    itemBuilder: (context, index) {
                      final name = candidates[index];
                      return _buildGroupCandidateRow(name, cuIds, index);
                    },
                  ),
          ),

          // Footer totals row.
          _buildGroupFooter(cuIds),
        ],
      ),
    );
  }

  Widget _buildMiniCuBadge(String cuId, bool connected, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: connected ? color.withOpacity(0.25) : _white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: connected ? color.withOpacity(0.6) : _white.withOpacity(0.2),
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

  Widget _buildGroupColumnHeaders(List<String> cuIds) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: const BoxDecoration(
        color: _headerLight,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 28,
            child: Text(
              '#',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _primary,
              ),
            ),
          ),
          const Expanded(
            child: Text(
              'Candidate',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _primary,
              ),
            ),
          ),
          ...cuIds.asMap().entries.map((e) {
            final colorIdx = AppConfig.cuIds.indexOf(e.value);
            final color = colorIdx >= 0 ? _cuColors[colorIdx] : _primary;
            return SizedBox(
              width: 70,
              child: Text(
                e.value,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildGroupCandidateRow(String name, List<String> cuIds, int index) {
    final animCtrl = _countAnimations[name];

    Widget countWidget(String cuId) {
      final colorIdx = AppConfig.cuIds.indexOf(cuId);
      final color = colorIdx >= 0 ? _cuColors[colorIdx] : _primary;
      final count = _coordinator.cuCounts[cuId]?[name] ?? 0;

      return SizedBox(
        width: 70,
        child: Center(
          child: AnimatedBuilder(
            animation: animCtrl ?? kAlwaysDismissedAnimation,
            builder: (context, child) {
              final flash = animCtrl != null
                  ? (1 - animCtrl.value).clamp(0.0, 1.0)
                  : 0.0;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: Color.lerp(
                    color.withOpacity(0.12),
                    color.withOpacity(0.35),
                    flash,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$count',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.5) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${index + 1}.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ...cuIds.map(countWidget),
        ],
      ),
    );
  }

  Widget _buildGroupFooter(List<String> cuIds) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: const BoxDecoration(
        color: _headerLight,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(9),
          bottomRight: Radius.circular(9),
        ),
        border: Border(top: BorderSide(color: _border, width: 1)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 28),
          const Expanded(
            child: Text(
              'TOTAL VOTES',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _primary,
                letterSpacing: 0.3,
              ),
            ),
          ),
          ...cuIds.asMap().entries.map((e) {
            final cuId = e.value;
            final colorIdx = AppConfig.cuIds.indexOf(cuId);
            final color = colorIdx >= 0 ? _cuColors[colorIdx] : _primary;
            final total = (_coordinator.cuCounts[cuId] ?? {}).values.fold<int>(
              0,
              (a, b) => a + b,
            );
            return SizedBox(
              width: 70,
              child: Text(
                '$total',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Cumulative Totals Panel
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildCumulativeTotalsPanel(List<String> candidates) {
    final grandTotal = _coordinator.candidateTotals.values.fold<int>(
      0,
      (a, b) => a + b,
    );

    // Sort by total votes descending for the totals panel.
    final sorted = List<String>.from(candidates)
      ..sort(
        (a, b) => (_coordinator.candidateTotals[b] ?? 0).compareTo(
          _coordinator.candidateTotals[a] ?? 0,
        ),
      );

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _primaryLight, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: _primaryLight.withOpacity(0.18),
            blurRadius: 24,
            offset: const Offset(0, 8),
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_primaryLight, _primary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.bar_chart_rounded, color: _white, size: 16),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Cumulative Totals (All 4 CUs)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'GRAND TOTAL: $grandTotal',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _white,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Column headers.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: const BoxDecoration(
              color: _headerLight,
              border: Border(bottom: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 28,
                  child: Text(
                    '#',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Candidate',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
                const SizedBox(
                  width: 90,
                  child: Text(
                    'Total Votes',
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

          // Sorted candidate rows.
          Expanded(
            child: sorted.isEmpty
                ? _buildEmptyState(
                    'Waiting for data...',
                    Icons.hourglass_empty_rounded,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 6,
                    ),
                    itemCount: sorted.length,
                    itemBuilder: (context, index) {
                      final name = sorted[index];
                      final total = _coordinator.candidateTotals[name] ?? 0;
                      final maxTotal = sorted.isNotEmpty
                          ? (_coordinator.candidateTotals[sorted[0]] ?? 1)
                          : 1;
                      final pct = maxTotal > 0 ? total / maxTotal : 0.0;
                      return _buildTotalRow(name, total, pct, index);
                    },
                  ),
          ),

          // Footer: grand total.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: const BoxDecoration(
              color: _headerLight,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(9),
                bottomRight: Radius.circular(9),
              ),
              border: Border(top: BorderSide(color: _border, width: 1)),
            ),
            child: Row(
              children: [
                const SizedBox(width: 28),
                const Expanded(
                  child: Text(
                    'GRAND TOTAL',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _primary,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: Text(
                    '$grandTotal',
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
          ),
        ],
      ),
    );
  }

  Widget _buildTotalRow(String name, int total, double barPercent, int index) {
    final animCtrl = _countAnimations[name];

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: index.isEven ? _bgCardAlt.withOpacity(0.5) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${index + 1}.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _textMuted,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                // Progress bar.
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: barPercent.clamp(0.0, 1.0),
                    backgroundColor: _primary.withOpacity(0.08),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _primaryLight.withOpacity(0.7),
                    ),
                    minHeight: 4,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 90,
            child: Center(
              child: AnimatedBuilder(
                animation: animCtrl ?? kAlwaysDismissedAnimation,
                builder: (context, child) {
                  final flash = animCtrl != null
                      ? (1 - animCtrl.value).clamp(0.0, 1.0)
                      : 0.0;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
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

  // ─────────────────────────────────────────────────────────────────────────
  // Shared helpers
  // ─────────────────────────────────────────────────────────────────────────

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
          Icon(icon, size: 36, color: _textMuted.withValues(alpha: 0.4)),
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

  // ─────────────────────────────────────────────────────────────────────────
  // Display Transmission Log Panel
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildDisplayLogPanel() {
    final logs = _coordinator.displayLogHistory;

    return Container(
      decoration: BoxDecoration(
        color: _logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          // Panel header / toggle bar
          GestureDetector(
            onTap: () => setState(() => _logPanelExpanded = !_logPanelExpanded),
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(10),
                  topRight: Radius.circular(10),
                  bottomLeft: _logPanelExpanded
                      ? Radius.zero
                      : Radius.circular(10),
                  bottomRight: _logPanelExpanded
                      ? Radius.zero
                      : Radius.circular(10),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.terminal_rounded,
                    size: 13,
                    color: _white.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'System Event & Transmission Log (CU → DB → Displays)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _white.withValues(alpha: 0.6),
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${logs.length} entries',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: _white.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _logPanelExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                    size: 16,
                    color: _white.withValues(alpha: 0.4),
                  ),
                ],
              ),
            ),
          ),

          // Scrollable log entries (only visible when expanded)
          if (_logPanelExpanded)
            Expanded(
              child: logs.isEmpty
                  ? Center(
                      child: Text(
                        'No display log entries yet',
                        style: TextStyle(
                          fontSize: 12,
                          color: _white.withValues(alpha: 0.3),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _logScrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      itemCount: logs.length,
                      itemBuilder: (context, index) {
                        final entry = logs[index];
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
                                  fontSize: 9,
                                  fontFamily: 'monospace',
                                  color: _white.withValues(alpha: 0.3),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Level tag
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  entry.levelTag,
                                  style: TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w900,
                                    color: color,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Message
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.message,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: _white.withValues(alpha: 0.75),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (entry.detail != null)
                                      Text(
                                        entry.detail!,
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: _white.withValues(alpha: 0.4),
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }
}
