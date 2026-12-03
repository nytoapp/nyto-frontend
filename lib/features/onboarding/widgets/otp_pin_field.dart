import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

/// Six-box OTP input. One hidden field drives the boxes, so paste, SMS
/// autofill and backspace all behave like a normal text field; focus
/// advances box by box as digits arrive.
class OtpPinField extends StatefulWidget {
  const OtpPinField({
    super.key,
    required this.controller,
    this.onChanged,
    this.onCompleted,
    this.hasError = false,
    this.enabled = true,
    this.autofocus = true,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onCompleted;

  /// Red outline after a rejected code.
  final bool hasError;
  final bool enabled;
  final bool autofocus;

  static const length = 6;

  @override
  State<OtpPinField> createState() => _OtpPinFieldState();
}

class _OtpPinFieldState extends State<OtpPinField> {
  final FocusNode _focus = FocusNode();
  String _last = '';

  @override
  void initState() {
    super.initState();
    _last = widget.controller.text;
    widget.controller.addListener(_onText);
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant OtpPinField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
      _last = widget.controller.text;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  void _onText() {
    final text = widget.controller.text;
    // Selection-only changes also notify; only real edits count.
    if (text == _last) return;
    _last = text;
    widget.onChanged?.call(text);
    if (text.length >= OtpPinField.length) widget.onCompleted?.call();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    final focused = _focus.hasFocus;
    final filled = text.length;

    return Semantics(
      textField: true,
      label: 'Six digit code',
      value: '$filled of ${OtpPinField.length} digits entered',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? _focus.requestFocus : null,
        child: Stack(
          children: [
            ExcludeSemantics(
              child: Row(
                children: List.generate(OtpPinField.length, (i) {
                  final char = filled > i ? text[i] : '';
                  final active = focused &&
                      widget.enabled &&
                      (filled == i ||
                          (filled >= OtpPinField.length &&
                              i == OtpPinField.length - 1));
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: i < OtpPinField.length - 1 ? NytoSpace.xs : 0,
                      ),
                      child: _Box(
                        char: char,
                        active: active,
                        error: widget.hasError,
                        // A small gap after the third box reads as "123 456".
                        gapAfter: i == 2,
                      ),
                    ),
                  );
                }),
              ),
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  focusNode: _focus,
                  controller: widget.controller,
                  enabled: widget.enabled,
                  autofocus: widget.autofocus,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: OtpPinField.length,
                  showCursor: false,
                  enableInteractiveSelection: false,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.char,
    required this.active,
    required this.error,
    required this.gapAfter,
  });

  final String char;
  final bool active;
  final bool error;
  final bool gapAfter;

  @override
  Widget build(BuildContext context) {
    final hasChar = char.isNotEmpty;
    final Color border;
    final double width;
    if (error) {
      border = NytoColors.danger;
      width = 1.5;
    } else if (active) {
      border = NytoColors.cta;
      width = 1.5;
    } else if (hasChar) {
      border = NytoColors.borderStrong;
      width = 1;
    } else {
      border = NytoColors.border;
      width = 1;
    }

    return Padding(
      padding: EdgeInsets.only(right: gapAfter ? NytoSpace.xxs : 0),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(NytoRadius.sm + 2),
          color: NytoColors.surfaceElevated,
          border: Border.all(color: border, width: width),
        ),
        child: hasChar
            ? Text(
                char,
                style: NytoText.code.copyWith(letterSpacing: 0, fontSize: 24),
              )
            : active
                ? Container(
                    width: 2,
                    height: 24,
                    decoration: BoxDecoration(
                      color: NytoColors.cta,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  )
                : null,
      ),
    );
  }
}
