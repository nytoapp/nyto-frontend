import 'package:flutter/material.dart';
import 'package:nyto_app/core/theme/app_theme.dart';

/// App-wide: when a page's content scrolls up under the status bar, fade a
/// linen strip in behind the clock and battery so they stay readable.
///
/// Installed once in [MaterialApp.builder]. A page with a dark hero that
/// handles its own status bar wraps its body in [NytoStatusBarOptOut].
class NytoStatusBarVeil extends StatefulWidget {
  const NytoStatusBarVeil({super.key, required this.child});

  final Widget child;

  /// Hides the strip on every route change, before the new page scrolls.
  static final RouteObserver<ModalRoute<void>> observer = _ResetObserver();

  @override
  State<NytoStatusBarVeil> createState() => _NytoStatusBarVeilState();
}

final ValueNotifier<bool> _veilShown = ValueNotifier(false);

class _ResetObserver extends RouteObserver<ModalRoute<void>> {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _veilShown.value = false;
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _veilShown.value = false;
    super.didPop(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _veilShown.value = false;
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

class _NytoStatusBarVeilState extends State<NytoStatusBarVeil> {
  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final topInset = MediaQuery.paddingOf(context).top;
    final box = n.context?.findRenderObject();
    if (box is! RenderBox || !box.attached) return false;
    final scrollTop = box.localToGlobal(Offset.zero).dy;
    // Only when the scrollable itself reaches under the status bar and its
    // content has moved up into that band.
    final show = scrollTop < topInset &&
        n.metrics.axisDirection == AxisDirection.down &&
        n.metrics.pixels > 4;
    if (_veilShown.value != show) _veilShown.value = show;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: IgnorePointer(
              child: ValueListenableBuilder<bool>(
                valueListenable: _veilShown,
                builder: (context, show, _) => AnimatedOpacity(
                  opacity: show ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: const ColoredBox(color: NytoColors.ground),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps the app-wide veil off a page that manages its own status bar
/// (e.g. a dark hero that the strip would cut across).
class NytoStatusBarOptOut extends StatelessWidget {
  const NytoStatusBarOptOut({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) => n.depth == 0,
      child: child,
    );
  }
}

