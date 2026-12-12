import 'package:flutter/material.dart';
import '../services/camera_service.dart';
import '../widgets/camera_view.dart';

class CameraWindow extends StatelessWidget {
  const CameraWindow({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CameraView(
        cameraService: CameraService.instance,
      ),
    );
  }
}
