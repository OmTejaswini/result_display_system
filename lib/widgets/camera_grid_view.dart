import 'package:flutter/material.dart';
import '../models/camera_feed.dart';
import 'camera_tile.dart';

class CameraGridView extends StatelessWidget {
  final List<CameraFeed> cameraFeeds;
  final int columns;
  final int rows;
  final int? selectedCameraIndex;
  final Function(int?) onCameraSelect;

  const CameraGridView({
    super.key,
    required this.cameraFeeds,
    required this.columns,
    required this.rows,
    this.selectedCameraIndex,
    required this.onCameraSelect,
  });

  @override
  Widget build(BuildContext context) {
    // If a camera is selected, show only that camera in fullscreen
    if (selectedCameraIndex != null) {
      return CameraTile(
        cameraFeed: cameraFeeds[selectedCameraIndex!],
        isFullscreen: true,
        onTap: () => onCameraSelect(null),
      );
    }

    // Build 4x4 grid that fits the screen without scrolling
    return Column(
      children: List.generate(rows, (rowIndex) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: rowIndex > 0 ? 8 : 0),
            child: Row(
              children: List.generate(columns, (colIndex) {
                final int cameraIndex = rowIndex * columns + colIndex;

                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: colIndex > 0 ? 8 : 0),
                    child: _buildGridCell(cameraIndex),
                  ),
                );
              }),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildGridCell(int cameraIndex) {
    // Check if camera exists for this grid position
    if (cameraIndex < cameraFeeds.length) {
      return CameraTile(
        cameraFeed: cameraFeeds[cameraIndex],
        isFullscreen: false,
        onTap: () => onCameraSelect(cameraIndex),
      );
    }

    // Empty cell placeholder for positions beyond available cameras
    return _buildEmptyCell(cameraIndex + 1);
  }

  Widget _buildEmptyCell(int cellNumber) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFE0E0E0),
          width: 2,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.videocam_off_outlined,
              color: Colors.grey.shade400,
              size: 32,
            ),
            const SizedBox(height: 8),
            Text(
              'Slot $cellNumber',
              style: TextStyle(
                color: Colors.grey.shade400,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'No Camera',
              style: TextStyle(
                color: Colors.grey.shade300,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}