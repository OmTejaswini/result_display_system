import 'package:flutter/material.dart';
import '../screens/counting_screen.dart';

class CountingWindow extends StatelessWidget {
  const CountingWindow({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: CountingScreen(),
    );
  }
}
