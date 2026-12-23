import 'package:flutter/material.dart';

/// The part of the screen that stays visible above every bottom sheet
/// (`M-appointment-detail.md`): a tap there closes it.
const sheetTopGap = 56.0;

/// Size limit of every sheet with `isScrollControlled`. Goes with
/// `useSafeArea`: a notch may be higher than the gap (TECH-134).
BoxConstraints sheetConstraints(BuildContext context) => BoxConstraints(
    maxWidth: 640, // the Material default, which `constraints` replaces
    maxHeight: MediaQuery.sizeOf(context).height - sheetTopGap);
