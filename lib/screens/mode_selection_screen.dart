import 'package:flutter/material.dart';
import 'counting_screen.dart';
import '../app_config.dart';
import '../display_web_config.dart';

class ModeSelectionScreen extends StatelessWidget {
  const ModeSelectionScreen({Key? key}) : super(key: key);

  static const Color _primary = Color(0xFF1A1A42);
  static const Color _primaryDark = Color(0xFF12122E);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _textPrimary = Color(0xFF0F0F24);
  static const Color _textSecondary = Color(0xFF3A3A5C);
  static const Color _border = Color(0xFFDCDCE8);
  static const Color _accent = Color(0xFF6366F1);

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
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Logo.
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

              const Text(
                'Result Display System',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  color: _white,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),

              Text(
                'Centralized 4-CU Election Counting Display',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: _white.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 40),

              // System info chips.
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  _buildInfoChip(
                    Icons.device_hub_rounded,
                    '${AppConfig.totalCUs} Control Units',
                  ),
                  _buildInfoChip(
                    Icons.monitor,
                    '2 Display Screens (Browser)',
                  ),
                  _buildInfoChip(
                    Icons.lan_rounded,
                    'CUs: ${AppConfig.cuIps.join(", ")}',
                  ),
                  _buildInfoChip(
                    Icons.wifi_rounded,
                    'Displays: port ${DisplayWebConfig.httpPort}',
                  ),
                ],
              ),
              const SizedBox(height: 40),

              _buildModeCard(
                context,
                title: 'Counting Screen',
                description:
                    'Master connects to all 4 CUs via TCP. '
                    'An HTTP+WebSocket server on port ${DisplayWebConfig.httpPort} serves '
                    'Display 1 & Display 2 to any browser on the LAN. '
                    'Both displays show complete cumulative results.',
                icon: Icons.poll_rounded,
                accentColor: _accent,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const CountingScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 60),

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
    );
  }

  Widget _buildInfoChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: _white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _white.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: _white.withOpacity(0.8)),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _white.withOpacity(0.85),
            ),
          ),
        ],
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
          width: 480,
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
              const SizedBox(height: 24),

              Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),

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
              const SizedBox(height: 24),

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
                    const Text(
                      'Open',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: _white.withOpacity(0.9),
                    ),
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
