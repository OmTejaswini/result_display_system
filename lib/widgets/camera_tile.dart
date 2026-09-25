import 'package:flutter/material.dart';
import '../models/camera_feed.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';

class CameraTile extends StatelessWidget {
  final CameraFeed cameraFeed;
  final bool isFullscreen;
  final VoidCallback onTap;

  const CameraTile({
    super.key,
    required this.cameraFeed,
    required this.isFullscreen,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: cameraFeed.isOnline ? const Color(0xFF42A5F5).withOpacity(0.3) : const Color(0xFFEF5350).withOpacity(0.5),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 8,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Stack(
          children: [
            // Camera feed image
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: cameraFeed.isOnline
                  ? CachedNetworkImage(
                      imageUrl: cameraFeed.currentImageUrl,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => _buildLoadingWidget(),
                      errorWidget: (context, url, error) => _buildErrorWidget(),
                      httpHeaders: const {
                        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
                      },
                    )
                  : _buildOfflineWidget(),
            ),
            
            // Top info bar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.6),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: cameraFeed.isOnline ? const Color(0xFF66BB6A) : const Color(0xFFEF5350),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        cameraFeed.controlUnitName,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: isFullscreen ? 16 : 12,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: cameraFeed.isOnline ? const Color(0xFF66BB6A) : const Color(0xFFEF5350),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: cameraFeed.isOnline ? const Color(0xFF66BB6A) : const Color(0xFFEF5350),
                            blurRadius: 4,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
            // Bottom info bar
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withOpacity(0.6),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.videocam,
                      color: Colors.white,
                      size: isFullscreen ? 20 : 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      cameraFeed.ipAddress,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isFullscreen ? 14 : 10,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      DateFormat('HH:mm:ss').format(cameraFeed.lastUpdate),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isFullscreen ? 14 : 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
            // Fullscreen indicator
            if (isFullscreen)
              Positioned(
                top: 50,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.fullscreen_exit,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            
            // Image count badge
            if (!isFullscreen)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF42A5F5).withOpacity(0.9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${cameraFeed.imageCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineWidget() {
    return Container(
      color: const Color(0xFFF5F5F5),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.signal_wifi_off,
              color: const Color(0xFFEF5350).withOpacity(0.5),
              size: isFullscreen ? 80 : 40,
            ),
            const SizedBox(height: 8),
            Text(
              'OFFLINE',
              style: TextStyle(
                color: const Color(0xFFEF5350).withOpacity(0.7),
                fontSize: isFullscreen ? 24 : 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Container(
      color: const Color(0xFFF5F5F5),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              color: const Color(0xFFFFB74D).withOpacity(0.5),
              size: isFullscreen ? 80 : 40,
            ),
            const SizedBox(height: 8),
            Text(
              'ERROR',
              style: TextStyle(
                color: const Color(0xFFFFB74D).withOpacity(0.7),
                fontSize: isFullscreen ? 24 : 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingWidget() {
    return Container(
      color: const Color(0xFFF8F9FA),
      child: Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(const Color(0xFF42A5F5).withOpacity(0.7)),
        ),
      ),
    );
  }
}