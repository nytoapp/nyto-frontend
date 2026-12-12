import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Subtle press feedback — scales to 0.97 on touch, springs back.
/// Wrap any tappable card/button. Keeps its own tap handling (no InkWell).
class NytoPressable extends StatefulWidget {
  const NytoPressable({super.key, required this.child, required this.onTap, this.haptic = true, this.scale = 0.97});

  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;
  final double scale;

  @override
  State<NytoPressable> createState() => _NytoPressableState();
}

class _NytoPressableState extends State<NytoPressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: enabled
          ? () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Soft staggered entrance — fade + 14px rise. Plays once when first built.
class NytoReveal extends StatefulWidget {
  const NytoReveal({super.key, required this.child, this.index = 0, this.step = const Duration(milliseconds: 55), this.offset = 14});

  final Widget child;
  final int index;
  final Duration step;
  final double offset;

  @override
  State<NytoReveal> createState() => _NytoRevealState();
}

class _NytoRevealState extends State<NytoReveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _a;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    final delay = widget.step * widget.index.clamp(0, 8);
    Future<void>.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Reduced motion: show content immediately, no fade or rise.
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, (1 - _a.value) * widget.offset), child: child),
      ),
    );
  }
}

/// Text whose letters rise into place one after another, the same motion as
/// the NYTO wordmark on the splash. For the big moments only (a booking
/// confirmed, a section hero), so it stays special.
///
/// Words keep wrapping like normal text. Screen readers hear the phrase once,
/// and with "reduce motion" on it renders as plain text.
class NytoRiseText extends StatefulWidget {
  const NytoRiseText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign = TextAlign.start,
    this.delay = Duration.zero,
    this.letterStep = const Duration(milliseconds: 28),
  });

  final String text;
  final TextStyle style;
  final TextAlign textAlign;

  /// Wait before the first letter moves.
  final Duration delay;

  /// Gap between one letter starting and the next.
  final Duration letterStep;

  @override
  State<NytoRiseText> createState() => _NytoRiseTextState();
}

class _NytoRiseTextState extends State<NytoRiseText> with SingleTickerProviderStateMixin {
  static const _letterDuration = Duration(milliseconds: 520);

  late final AnimationController _c;
  late final List<List<String>> _words;
  late final int _letters;

  @override
  void initState() {
    super.initState();
    _words = [for (final w in widget.text.split(' ')) w.characters.toList()];
    _letters = _words.fold(0, (n, w) => n + w.length);
    final total = widget.letterStep * (_letters > 0 ? _letters - 1 : 0) + _letterDuration;
    _c = AnimationController(vsync: this, duration: total);
    Future<void>.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  WrapAlignment get _alignment => switch (widget.textAlign) {
    TextAlign.center => WrapAlignment.center,
    TextAlign.right || TextAlign.end => WrapAlignment.end,
    _ => WrapAlignment.start,
  };

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text(widget.text, style: widget.style, textAlign: widget.textAlign);
    }
    final totalMs = _c.duration!.inMilliseconds;
    final space = (widget.style.fontSize ?? 16) * 0.26;
    var index = 0;
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: Wrap(
          alignment: _alignment,
          spacing: space,
          children: [
            for (final word in _words)
              Row(mainAxisSize: MainAxisSize.min, children: [for (final letter in word) _letter(letter, index++, totalMs)]),
          ],
        ),
      ),
    );
  }

  Widget _letter(String letter, int i, int totalMs) {
    final start = (widget.letterStep.inMilliseconds * i) / totalMs;
    final end = (widget.letterStep.inMilliseconds * i + _letterDuration.inMilliseconds) / totalMs;
    final t = CurvedAnimation(
      parent: _c,
      curve: Interval(start.clamp(0.0, 1.0), end.clamp(0.0, 1.0), curve: Curves.easeOutBack),
    );
    final fade = CurvedAnimation(
      parent: _c,
      curve: Interval(start.clamp(0.0, 1.0), end.clamp(0.0, 1.0), curve: Curves.easeOut),
    );
    final height = (widget.style.fontSize ?? 16) * 0.55;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Opacity(
        opacity: fade.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - t.value) * height), child: child),
      ),
      child: Text(letter, style: widget.style),
    );
  }
}
