import 'package:flutter/material.dart';
import '../services/window_manager_service.dart';
import '../windows/counting_window.dart';

class ModeSelectionScreen extends StatefulWidget {
  const ModeSelectionScreen({super.key});

  @override
  State<ModeSelectionScreen> createState() => _ModeSelectionScreenState();
}

class _ModeSelectionScreenState extends State<ModeSelectionScreen> {
  // ============== MATCHING THEME FROM COUNTING SCREEN ==============
  static const Color _primary = Color(0xFF1A1A42);
  static const Color _primaryDark = Color(0xFF12122E);

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _textPrimary = Color(0xFF0F0F24);
  static const Color _textSecondary = Color(0xFF3A3A5C);
  static const Color _border = Color(0xFFDCDCE8);
  static const Color _primarySoft = Color(0xFFE8E8F0);
  static const Color _primarySofter = Color(0xFFF5F5F9);
  static const Color _textMuted = Color(0xFF6E6E8A);
  static const Color _success = Color(0xFF10B981);
  static const Color _error = Color(0xFFEF4444);
  static const Color _accent = Color(0xFF6366F1);
  // ==================================================================

  bool _isStarting = false;

  Future<void> _handleStart() async {
    if (_isStarting) return;

    final List<String>? cuIds = await showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const _CuIdsInputDialog(),
    );

    if (cuIds == null || cuIds.length != 10 || !mounted) {
      return;
    }

    setState(() => _isStarting = true);

    try {
      try {
        await WindowManagerService.instance.openCameraWindow(
          parentContext: context,
        );
      } catch (e) {
        debugPrint('[ModeSelectionScreen] Failed to open camera window: $e');
      }
      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CountingWindow(allowedCuIds: cuIds),
        ),
      );

      // If CountingWindow popped (e.g. after Hard Reset), close the camera window too.
      await WindowManagerService.instance.closeCameraWindow();
    } finally {
      if (mounted) {
        setState(() => _isStarting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_primary, _primaryDark],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo/Icon
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: _white.withOpacity(0.15),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _white.withOpacity(0.25),
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.how_to_vote_rounded,
                    size: 40,
                    color: _white,
                  ),
                ),
                const SizedBox(height: 24),

                // Title
                const Text(
                  'Result Display System',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    color: _white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 12),

                // Subtitle
                Text(
                  'Election Counting & Live Camera Display',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: _white.withOpacity(0.7),
                  ),
                ),
                const SizedBox(height: 60),

                // Start card launching both Camera Window and Counting Window
                _buildModeCard(
                  context,
                  title: 'Result Display & Camera',
                  description:
                      'Opens two windows: Live Camera Feed (4 CUs) and the Counting Screen with real-time candidate and CU data',
                  icon: Icons.poll_rounded,
                  accentColor: _accent,
                  onTap: _handleStart,
                ),

                const SizedBox(height: 60),

                // Footer
                Text(
                  '© 2026 Bharat Electronics Limited',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _white.withOpacity(0.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeCard(
    BuildContext context, {
    required String title,
    required String description,
    required IconData icon,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _border, width: 1),
            boxShadow: [
              BoxShadow(
                color: _primary.withOpacity(0.3),
                blurRadius: 30,
                offset: const Offset(0, 15),
              ),
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon Container
              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accentColor.withOpacity(0.2),
                    width: 2,
                  ),
                ),
                child: Icon(icon, size: 45, color: accentColor),
              ),
              const SizedBox(height: 28),

              // Title
              Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 12),

              // Description
              Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: _textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),

              // Start Button
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: _primary,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: _primary.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isStarting) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _white,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      _isStarting ? 'Starting...' : 'Start',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _white,
                      ),
                    ),
                    if (!_isStarting) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: _white.withOpacity(0.9),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CuIdsInputDialog extends StatefulWidget {
  const _CuIdsInputDialog();

  @override
  State<_CuIdsInputDialog> createState() => _CuIdsInputDialogState();
}

class _CuIdsInputDialogState extends State<_CuIdsInputDialog> {
  static const int _requiredCount = 10;

  static const Color _primary = _ModeSelectionScreenState._primary;
  static const Color _primaryDark = _ModeSelectionScreenState._primaryDark;
  static const Color _primarySoft = _ModeSelectionScreenState._primarySoft;
  static const Color _primarySofter = _ModeSelectionScreenState._primarySofter;
  static const Color _white = _ModeSelectionScreenState._white;
  static const Color _textPrimary = _ModeSelectionScreenState._textPrimary;
  static const Color _textSecondary = _ModeSelectionScreenState._textSecondary;
  static const Color _textMuted = _ModeSelectionScreenState._textMuted;
  static const Color _border = _ModeSelectionScreenState._border;
  static const Color _success = _ModeSelectionScreenState._success;
  static const Color _error = _ModeSelectionScreenState._error;

  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  bool _submittedAttempt = false;
  String? _bannerError;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(
      _requiredCount,
      (_) => TextEditingController(),
    );
    _focusNodes = List.generate(_requiredCount, (_) => FocusNode());
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  List<String> _trimmedValues() =>
      _controllers.map((c) => c.text.trim()).toList();

  Set<int> _duplicateIndices(List<String> values) {
    final byNormalized = <String, List<int>>{};
    for (int i = 0; i < values.length; i++) {
      final v = values[i].toUpperCase();
      if (v.isEmpty) continue;
      byNormalized.putIfAbsent(v, () => []).add(i);
    }
    final duplicates = <int>{};
    for (final indices in byNormalized.values) {
      if (indices.length > 1) {
        duplicates.addAll(indices);
      }
    }
    return duplicates;
  }

  void _handleTextChanged(int index, String value) {
    // Support pasting a newline- or comma-separated list of CU IDs across fields.
    if (value.contains('\n') || value.contains(',')) {
      final tokens = value
          .split(RegExp(r'[\r\n,]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (tokens.length > 1) {
        for (
          int offset = 0;
          offset < tokens.length && (index + offset) < _requiredCount;
          offset++
        ) {
          _controllers[index + offset].text = tokens[offset];
        }
        final nextFocus = (index + tokens.length).clamp(0, _requiredCount - 1);
        _focusNodes[nextFocus].requestFocus();
      }
    }
    setState(() {
      if (_bannerError != null) {
        _bannerError = _computeValidationError(_trimmedValues());
      }
    });
  }

  String? _computeValidationError(List<String> values) {
    final emptyCount = values.where((v) => v.isEmpty).length;
    final duplicates = _duplicateIndices(values);
    if (emptyCount > 0 && duplicates.isNotEmpty) {
      return 'Enter all $_requiredCount CU IDs ($emptyCount remaining) and resolve duplicate IDs.';
    }
    if (emptyCount > 0) {
      return 'Please enter all $_requiredCount CU IDs ($emptyCount remaining).';
    }
    if (duplicates.isNotEmpty) {
      return 'Duplicate CU ID detected. All $_requiredCount CU IDs must be unique.';
    }
    return null;
  }

  void _clearAll() {
    for (final c in _controllers) {
      c.clear();
    }
    setState(() {
      _submittedAttempt = false;
      _bannerError = null;
    });
    _focusNodes.first.requestFocus();
  }

  void _handleSubmit() {
    final values = _trimmedValues();
    final duplicates = _duplicateIndices(values);
    final error = _computeValidationError(values);

    if (error != null) {
      setState(() {
        _submittedAttempt = true;
        _bannerError = error;
      });
      final firstInvalidIndex = values.indexWhere((v) => v.isEmpty);
      final targetIndex = firstInvalidIndex != -1
          ? firstInvalidIndex
          : (duplicates.isNotEmpty ? duplicates.first : 0);
      _focusNodes[targetIndex].requestFocus();
      return;
    }

    Navigator.of(context).pop(values);
  }

  @override
  Widget build(BuildContext context) {
    final values = _trimmedValues();
    final duplicates = _duplicateIndices(values);
    final filledCount = values.where((v) => v.isNotEmpty).length;
    final allReady = filledCount == _requiredCount && duplicates.isEmpty;
    final screenSize = MediaQuery.sizeOf(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 700,
          maxHeight: screenSize.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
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
                      color: _white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _white.withValues(alpha: 0.24)),
                    ),
                    child: const Icon(
                      Icons.devices_rounded,
                      color: _white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Enter 10 Control Unit IDs',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: _white,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Only CUs matching these 10 IDs will be counted and displayed.',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: _white.withValues(alpha: 0.78),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: allReady
                          ? _success.withValues(alpha: 0.22)
                          : _white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: allReady
                            ? _success.withValues(alpha: 0.75)
                            : _white.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          allReady
                              ? Icons.check_circle_rounded
                              : Icons.format_list_numbered_rounded,
                          size: 15,
                          color: allReady ? _success : _white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$filledCount / $_requiredCount',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: allReady ? _success : _white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_bannerError != null || duplicates.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: _error.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: _error,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _bannerError ??
                                    'Duplicate CU ID detected. All $_requiredCount CU IDs must be unique.',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    for (int row = 0; row < 5; row++) ...[
                      if (row > 0) const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildCuIdField(
                              row * 2,
                              values[row * 2],
                              duplicates.contains(row * 2),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _buildCuIdField(
                              row * 2 + 1,
                              values[row * 2 + 1],
                              duplicates.contains(row * 2 + 1),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: const BoxDecoration(
                color: _primarySofter,
                border: Border(top: BorderSide(color: _border)),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: filledCount > 0 ? _clearAll : null,
                    icon: const Icon(Icons.backspace_outlined, size: 16),
                    label: const Text('Clear All'),
                    style: TextButton.styleFrom(
                      foregroundColor: _textSecondary,
                      disabledForegroundColor: _textMuted.withValues(
                        alpha: 0.45,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    style: TextButton.styleFrom(
                      foregroundColor: _textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: const BorderSide(color: _border),
                      ),
                      backgroundColor: _white,
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _handleSubmit,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text(
                      'Submit & Start',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: _white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCuIdField(int index, String trimmedVal, bool isDuplicate) {
    final bool isEmptyError = _submittedAttempt && trimmedVal.isEmpty;
    final bool hasError = isEmptyError || isDuplicate;
    final bool isValid = trimmedVal.isNotEmpty && !isDuplicate;

    final Color badgeBg = hasError
        ? _error.withValues(alpha: 0.14)
        : isValid
        ? _success.withValues(alpha: 0.14)
        : _primarySoft;
    final Color badgeText = hasError
        ? _error
        : isValid
        ? _success
        : _primary;

    return TextField(
      key: ValueKey('cu_id_input_${index + 1}'),
      controller: _controllers[index],
      focusNode: _focusNodes[index],
      autofocus: index == 0,
      textInputAction: index < _requiredCount - 1
          ? TextInputAction.next
          : TextInputAction.done,
      onChanged: (val) => _handleTextChanged(index, val),
      onSubmitted: (_) {
        if (index < _requiredCount - 1) {
          _focusNodes[index + 1].requestFocus();
        } else {
          _handleSubmit();
        }
      },
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: _textPrimary,
      ),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: hasError ? _error.withValues(alpha: 0.03) : _primarySofter,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        labelText: 'CU ID ${index + 1}',
        hintText: 'Enter CU ID #${index + 1}',
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: hasError ? _error : _textSecondary,
        ),
        hintStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: _textMuted.withValues(alpha: 0.65),
        ),
        errorText: isDuplicate
            ? 'Duplicate CU ID'
            : (isEmptyError ? 'Required' : null),
        errorStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        prefixIcon: Container(
          width: 34,
          margin: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(7),
          ),
          alignment: Alignment.center,
          child: Text(
            (index + 1).toString().padLeft(2, '0'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: badgeText,
            ),
          ),
        ),
        suffixIcon: trimmedVal.isNotEmpty
            ? IconButton(
                tooltip: 'Clear',
                icon: Icon(
                  isValid ? Icons.check_circle_rounded : Icons.close_rounded,
                  size: 18,
                  color: isValid ? _success : _error,
                ),
                onPressed: () {
                  _controllers[index].clear();
                  setState(() {
                    if (_bannerError != null) {
                      _bannerError = _computeValidationError(_trimmedValues());
                    }
                  });
                  _focusNodes[index].requestFocus();
                },
              )
            : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isValid ? _success.withValues(alpha: 0.55) : _border,
            width: isValid ? 1.4 : 1.0,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: hasError ? _error : _primary,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _error, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _error, width: 1.8),
        ),
      ),
    );
  }
}
