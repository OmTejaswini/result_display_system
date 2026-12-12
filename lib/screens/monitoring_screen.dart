import 'package:flutter/material.dart';
import '../services/camera_service.dart';
import '../widgets/camera_view.dart';

class MonitoringScreen extends StatelessWidget {
  const MonitoringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: CameraView(cameraService: CameraService.instance));
  }
}
