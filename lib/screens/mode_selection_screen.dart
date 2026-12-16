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
  static const Color _accent = Color(0xFF6366F1);
  // ==================================================================

  bool _isStarting = false;

  Future<void> _handleStart() async {
    if (_isStarting) return;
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
          builder: (context) => const CountingWindow(),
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
