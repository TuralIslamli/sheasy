import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:sheasy/core/theme/tokens.dart';

/// Above and under a line, as in a SnackBar without an action.
const _line = EdgeInsets.symmetric(vertical: 14);

/// Shows [text] at the bottom of the screen in place of the message that is
/// there. The only `showSnackBar` of the app (TECH-106 rule 4); not for an open
/// bottom sheet, which would cover it.
void showMessage(
  ScaffoldMessengerState messenger,
  String text, {
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
}) {
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(
      // The action is not given to the SnackBar: with large text that one gives
      // the text 60 % of the width and cuts a long action. Here the action goes
      // under the text when it does not fit next to it.
      padding: action == null
          ? null
          : const EdgeInsets.symmetric(horizontal: AppSpace.s4),
      content: action == null
          ? Text(text)
          : TextButtonTheme(
              data: TextButtonThemeData(
                  style: TextButton.styleFrom(
                      padding: _line,
                      minimumSize: const Size(48, AppSize.touchTargetMin),
                      alignment: AlignmentDirectional.centerStart)),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.s4,
                children: [
                  Padding(padding: _line, child: Text(text)),
                  action,
                ],
              ),
            ),
      duration: duration,
      // A screen reader needs the time to reach the action.
      persist: action != null &&
          MediaQuery.accessibleNavigationOf(messenger.context),
    ));
}

/// Height the message takes above the bar, the keyboard or the safe area,
/// with its margin; 0 without a message.
double messageHeight(ScaffoldState scaffold) {
  var height = 0.0;
  void visit(Element e, bool inMessage) {
    // Not the SnackBar itself: that one grows while it appears.
    if (inMessage && e.widget is Dismissible) {
      height = e.size!.height;
    } else {
      e.visitChildren((c) => visit(c, inMessage || e.widget is SnackBar));
    }
  }

  visit(scaffold.context as Element, false);
  return height;
}

/// Keeps messages [AppSpace.s2] above the [PinnedBlock] of the Scaffold in
/// [child] (TECH-106 rule 3).
class MessageAboveBlock extends StatefulWidget {
  const MessageAboveBlock({super.key, required this.child});

  final Widget child;

  @override
  State<MessageAboveBlock> createState() => _MessageAboveBlockState();
}

class _MessageAboveBlockState extends State<MessageAboveBlock> {
  double? _block;

  void _onHeight(double height) {
    if (mounted) setState(() => _block = height);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final block = _block;
    return Theme(
      data: block == null
          ? theme
          : theme.copyWith(
              snackBarTheme: theme.snackBarTheme.copyWith(
                insetPadding: theme.snackBarTheme.insetPadding!
                    .copyWith(bottom: block + AppSpace.s2),
              ),
            ),
      child: widget.child,
    );
  }
}

/// The buttons pinned to the bottom of the safe area under [MessageAboveBlock].
class PinnedBlock extends SingleChildRenderObjectWidget {
  const PinnedBlock({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPinnedBlock(
      context.findAncestorStateOfType<_MessageAboveBlockState>()!._onHeight);
}

class _RenderPinnedBlock extends RenderProxyBox {
  _RenderPinnedBlock(this._onHeight);

  final ValueChanged<double> _onHeight;
  double? _height;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == _height) return;
    final height = _height = size.height;
    WidgetsBinding.instance.addPostFrameCallback((_) => _onHeight(height));
  }
}
