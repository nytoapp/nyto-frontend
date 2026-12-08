import 'package:flutter/material.dart';
import 'package:nyto_app/core/theme/nyto_tokens.dart';
import 'package:nyto_app/core/widgets/nyto_ui.dart';

String _titleCase(String v) => v
    .split(RegExp(r'(?<=[ \-])'))
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
    .join();

/// A dinner invitation with their name on it: shows, rather than tells,
/// how tablemates will see them. Decorative only, never tappable.
class PlaceCardPreview extends StatelessWidget {
  const PlaceCardPreview({super.key, required this.name});

  final String name;

  static const cream = Color(0xFFF3EADB);

  @override
  Widget build(BuildContext context) {
    final shown = _titleCase(name.trim());
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Your tablemates will see you as $shown',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduce ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          // Tips up from the table into a standing place card.
          final m = Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateX((1 - t) * 1.1);
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: m,
              child: child,
            ),
          );
        },
        child: _card(shown, reduce),
      ),
    );
  }

  Widget _card(String shown, bool reduce) {
    return Container(
      height: 196,
      decoration: BoxDecoration(
        gradient: NytoGradients.cinematic,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF16301F).withValues(alpha: 0.28),
            blurRadius: 30,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            // Soft candle-light glow, top right.
            Positioned(
              right: -60,
              top: -70,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      cream.withValues(alpha: 0.16),
                      cream.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            if (!reduce) const Positioned.fill(child: _Sheen()),
            // Engraved inner frame.
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: cream.withValues(alpha: 0.22),
                      width: 0.8,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
              child: Column(
                children: [
                  Text(
                    'A SEAT IS SET FOR',
                    style: NytoText.caption.copyWith(
                      fontSize: 10.5,
                      letterSpacing: 2.4,
                      color: cream.withValues(alpha: 0.62),
                    ),
                  ),
                  const Spacer(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (c, a) =>
                        FadeTransition(opacity: a, child: c),
                    child: FittedBox(
                      key: ValueKey(shown),
                      fit: BoxFit.scaleDown,
                      child: Text(
                        shown,
                        maxLines: 1,
                        style: NytoText.display.copyWith(
                          fontSize: 44,
                          height: 1.05,
                          letterSpacing: -0.5,
                          color: cream,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  const _SeatRow(),
                  const SizedBox(height: 10),
                  Text(
                    'First name only. Your surname stays private.',
                    style: NytoText.caption.copyWith(
                      fontSize: 11.5,
                      color: cream.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Six seats, one of them theirs.
class _SeatRow extends StatelessWidget {
  const _SeatRow();

  @override
  Widget build(BuildContext context) {
    const cream = PlaceCardPreview.cream;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 6; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: i == 2
                ? Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: cream,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: cream.withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  )
                : Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: cream.withValues(alpha: 0.4),
                        width: 1,
                      ),
                    ),
                  ),
          ),
      ],
    );
  }
}

/// One slow pass of light across the card, then rest.
class _Sheen extends StatefulWidget {
  const _Sheen();

  @override
  State<_Sheen> createState() => _SheenState();
}

class _SheenState extends State<_Sheen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          // Sweep during the first third, rest for the remainder.
          final p = (_c.value / 0.34).clamp(0.0, 1.0);
          final x = -1.6 + Curves.easeInOutSine.transform(p) * 3.2;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(x - 0.6, -1),
                end: Alignment(x + 0.6, 1),
                colors: [
                  Colors.white.withValues(alpha: 0),
                  Colors.white.withValues(alpha: 0.07),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
