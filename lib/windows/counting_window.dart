import 'package:flutter/material.dart';
import '../screens/counting_screen.dart';

class CountingWindow extends StatelessWidget {
  final List<String> allowedCuIds;

  const CountingWindow({
    super.key,
    this.allowedCuIds = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CountingScreen(allowedCuIds: allowedCuIds),
    );
  }
}
