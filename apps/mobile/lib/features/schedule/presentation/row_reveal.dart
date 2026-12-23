import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';

/// Around the scrolling content of «İş qrafiki»: brings the row that a save has
/// changed above the message (TECH-106 rule 5).
class RowReveal extends StatefulWidget {
  const RowReveal({super.key, required this.child});

  final Widget child;

  static RowRevealState of(BuildContext context) =>
      context.findAncestorStateOfType<RowRevealState>()!;

  @override
  State<RowReveal> createState() => RowRevealState();
}

class RowRevealState extends State<RowReveal> {
  /// How many times the master has scrolled. Read it before the sheet opens.
  int get scrolls => _scrolls;
  int _scrolls = 0;

  /// Scrolls to [row] once the current changes are drawn: only as far as
  /// needed, and not at all when the master has scrolled [since].
  Future<void> reveal(BuildContext? Function() row, {required int since}) async {
    await WidgetsBinding.instance.endOfFrame;
    final target = row();
    if (!mounted || since != _scrolls || target == null || !target.mounted) {
      return;
    }
    final box = target.findRenderObject()! as RenderBox;
    final message = messageHeight(Scaffold.of(context));
    box.showOnScreen(
      rect: Offset.zero &
          Size(box.size.width,
              box.size.height + (message == 0 ? 0 : message + AppSpace.s2)),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<UserScrollNotification>(
        onNotification: (_) {
          _scrolls++;
          return false;
        },
        child: widget.child,
      );
}
