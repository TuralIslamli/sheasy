import 'dart:math';

import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/tokens.dart';

/// Size limit of every sheet with `isScrollControlled`; goes with
/// `useSafeArea`. The scrim left above it can always be tapped to close it: 56,
/// or a touch target (44) under the status bar (TECH-134).
BoxConstraints sheetConstraints(BuildContext context) {
  // Of the screen itself: a SafeArea or a sheet around [context] zeroes it.
  final screen = MediaQueryData.fromView(View.of(context));
  return BoxConstraints(
      maxWidth: 640, // the Material default, which `constraints` replaces
      maxHeight: screen.size.height -
          max(56, screen.viewPadding.top + AppSize.touchTargetMin));
}
