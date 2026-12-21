import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/core/widgets/ds_ui.dart';
import 'package:nyto_app/features/home/tab_motion.dart';

class _Counter extends StatefulWidget {
  const _Counter(this.label);
  final String label;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;
  @override
  Widget build(BuildContext context) => TextButton(onPressed: () => setState(() => taps++), child: Text('${widget.label} $taps'));
}

Widget _host(int index) => MaterialApp(
  home: Scaffold(
    body: FadeThroughTabs(index: index, children: const [_Counter('A'), _Counter('B')]),
  ),
);

void main() {
  test('the pill stretches mid-move and rests at the ends', () {
    expect(const TabGlide(0, 0).energy, closeTo(0, 1e-9));
    expect(const TabGlide(1, 1).energy, closeTo(0, 1e-9));
    expect(const TabGlide(0.5, 0.5).energy, closeTo(1, 1e-9));
  });

  testWidgets('tabs keep their state across switches', (tester) async {
    await tester.pumpWidget(_host(0));
    await tester.tap(find.text('A 0'));
    await tester.pump();
    expect(find.text('A 1'), findsOneWidget);

    await tester.pumpWidget(_host(1));
    await tester.pumpAndSettle();
    expect(find.text('B 0'), findsOneWidget);
    expect(find.text('A 1'), findsNothing, reason: 'hidden tab is offstage');

    await tester.pumpWidget(_host(0));
    await tester.pumpAndSettle();
    expect(find.text('A 1'), findsOneWidget, reason: 'state survived the round trip');
  });

  testWidgets('a fast load never shows a skeleton', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: DsSkeleton(width: 100))));
    double opacity() => tester
        .widget<FadeTransition>(find.descendant(of: find.byType(AnimatedOpacity), matching: find.byType(FadeTransition)))
        .opacity
        .value;
    expect(opacity(), 0);
    await tester.pump(DsSkeleton.revealDelay);
    await tester.pump(const Duration(milliseconds: 300));
    expect(opacity(), 1);
    await tester.pumpWidget(const SizedBox());
  });
}
