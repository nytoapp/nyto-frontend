import 'package:flutter/material.dart';

/// Centered text whose lines come out even, so a wrap never strands a
/// single word on the last line. Finds the narrowest width that keeps the
/// same number of lines the text needs at full width.
class NytoBalancedText extends StatelessWidget {
  const NytoBalancedText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign = TextAlign.center,
  });

  final String text;
  final TextStyle style;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final max = box.maxWidth;
        TextPainter lay(double w) => TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: dir,
              textScaler: scaler,
              textAlign: textAlign,
            )..layout(maxWidth: w);
        final full = lay(max);
        final lines = full.computeLineMetrics().length;
        var width = max;
        if (lines > 1) {
          var lo = max / lines, hi = max;
          for (var i = 0; i < 12; i++) {
            final mid = (lo + hi) / 2;
            if (lay(mid).computeLineMetrics().length > lines) {
              lo = mid;
            } else {
              hi = mid;
            }
          }
          width = hi.ceilToDouble();
        }
        return Center(
          child: SizedBox(
            width: width,
            child: Text(text, style: style, textAlign: textAlign),
          ),
        );
      },
    );
  }
}
