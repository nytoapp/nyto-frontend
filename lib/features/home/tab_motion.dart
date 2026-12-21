import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Keeps every tab alive (like [IndexedStack]) but moves between them with a
/// fade-through: the old tab lets go fast, the new one rises in softly.
///
/// Hidden tabs are [Offstage] and have their tickers paused, so they keep
/// their scroll position and state without costing frames.
class FadeThroughTabs extends StatefulWidget {
  const FadeThroughTabs({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<FadeThroughTabs> createState() => _FadeThroughTabsState();
}

class _FadeThroughTabsState extends State<FadeThroughTabs> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 340), value: 1);
  late int _current = widget.index;
  int? _previous;

  @override
  void didUpdateWidget(FadeThroughTabs old) {
    super.didUpdateWidget(old);
    if (widget.index == _current) return;
    _previous = _current;
    _current = widget.index;
    _c.forward(from: 0).whenCompleteOrCancel(() {
      if (mounted) setState(() => _previous = null);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = reduce ? 1.0 : _c.value;
        // Outgoing tab is gone in the first third; incoming eases in after it.
        final outT = (t / 0.35).clamp(0.0, 1.0);
        final inT = Curves.easeOutCubic.transform(((t - 0.18) / 0.82).clamp(0.0, 1.0));
        return Stack(fit: StackFit.expand, children: [for (var i = 0; i < widget.children.length; i++) _layer(i, inT, outT)]);
      },
    );
  }

  Widget _layer(int i, double inT, double outT) {
    final isCurrent = i == _current;
    final isLeaving = i == _previous && outT < 1;
    final visible = isCurrent || isLeaving;
    final opacity = isCurrent ? inT : (isLeaving ? 1 - outT : 0.0);
    final dy = isCurrent ? (1 - inT) * 14 : 0.0;
    final scale = isCurrent ? 0.985 + 0.015 * inT : 1.0;
    // Every layer keeps the same widget shape whatever its state; changing
    // wrapper types would rebuild the tab and lose its scroll and state.
    return KeyedSubtree(
      key: ValueKey(i),
      child: Offstage(
        offstage: !visible,
        child: TickerMode(
          enabled: visible,
          child: IgnorePointer(
            ignoring: !isCurrent,
            child: Opacity(
              opacity: opacity,
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(scale: scale, child: widget.children[i]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the tab bar's pill is, as a fractional tab position, plus how far
/// through the move it is. Drives both the liquid pill and the sweep line.
class TabGlide {
  const TabGlide(this.position, this.progress);

  final double position;

  /// 0 → 1 through a move; 1 when resting.
  final double progress;

  /// Peaks mid-move: the pill stretches and the sweep line shows.
  double get energy => math.sin(progress * math.pi);
}

/// Animates [TabGlide] between tab indices.
class TabGlideBuilder extends StatefulWidget {
  const TabGlideBuilder({super.key, required this.index, required this.builder});

  final int index;
  final Widget Function(BuildContext context, TabGlide glide) builder;

  @override
  State<TabGlideBuilder> createState() => _TabGlideBuilderState();
}

class _TabGlideBuilderState extends State<TabGlideBuilder> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 460), value: 1);
  late double _from = widget.index.toDouble();
  late double _to = widget.index.toDouble();

  @override
  void didUpdateWidget(TabGlideBuilder old) {
    super.didUpdateWidget(old);
    if (widget.index == old.index) return;
    // Start from wherever the pill is now, so quick double taps stay smooth.
    _from = _positionAt(_c.value);
    _to = widget.index.toDouble();
    _c.forward(from: 0);
  }

  double _positionAt(double v) => _from + (_to - _from) * Curves.easeOutBack.transform(v);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final v = reduce ? 1.0 : _c.value;
        return widget.builder(context, TabGlide(_positionAt(v), v));
      },
    );
  }
}
