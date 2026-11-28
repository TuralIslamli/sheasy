import 'package:flutter/material.dart';

class StepIndicator extends StatelessWidget {
  final int currentStep;
  final int totalSteps;

  const StepIndicator({
    super.key,
    required this.currentStep,
    this.totalSteps = 4,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      height: 8,
      child: Row(
        children: _buildDots(),
      ),
    );
  }

  List<Widget> _buildDots() {
    final items = <Widget>[];
    for (int i = 0; i < totalSteps; i++) {
      if (i > 0) items.add(const SizedBox(width: 6));
      if (i == currentStep) {
        items.add(
          Expanded(
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        );
      } else {
        items.add(
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: const Color(0x59FFFFFF), // 35% white
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
      }
    }
    return items;
  }
}
