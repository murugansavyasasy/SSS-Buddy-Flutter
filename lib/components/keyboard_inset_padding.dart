import 'package:flutter/material.dart';

/// Lifts [child] above the keyboard, but only while a text field has focus.
///
/// Use it as a Scaffold body with `resizeToAvoidBottomInset: false`. Some
/// Samsung keyboards leave a stale bottom inset after they close, and a
/// normal Scaffold then keeps the page squashed into the top half of the
/// screen. Here the inset only counts while a text field is focused, so
/// typing behaves as before (the page shrinks and the field scrolls into
/// view), and a leftover inset with nothing focused is ignored.
class KeyboardInsetPadding extends StatefulWidget {
  final Widget child;

  const KeyboardInsetPadding({super.key, required this.child});

  @override
  State<KeyboardInsetPadding> createState() => _KeyboardInsetPaddingState();
}

class _KeyboardInsetPaddingState extends State<KeyboardInsetPadding> {
  bool _textFocused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChange);
    _textFocused = _isTextFocused();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChange);
    super.dispose();
  }

  static bool _isTextFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  void _onFocusChange() {
    final focused = _isTextFocused();
    if (focused != _textFocused && mounted) {
      setState(() => _textFocused = focused);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = _textFocused ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: widget.child,
    );
  }
}
