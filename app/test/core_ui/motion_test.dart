import 'package:anywhere/bridge/types.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/motion.dart';
import 'package:anywhere/ui/status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget home) => MaterialApp(
  theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
  home: home,
);

void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

double _dx(WidgetTester tester, Finder finder) =>
    tester.getTopLeft(finder).dx;

void main() {
  testWidgets('pushed pages slide in from the right on the shared X axis', (
    tester,
  ) async {
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
        home: const Scaffold(body: Text('first')),
      ),
    );
    navKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('second'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_dx(tester, find.text('second')), greaterThan(0));
    expect(_dx(tester, find.text('first')), lessThan(0));

    await tester.pumpAndSettle();
    expect(_dx(tester, find.text('second')), 0);
  });

  testWidgets('reduced motion puts a pushed page in place on the first frame', (
    tester,
  ) async {
    _reduceMotion(tester);
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
        home: const Scaffold(body: Text('first')),
      ),
    );
    navKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('second'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_dx(tester, find.text('second')), 0);
  });

  testWidgets('a status change cross-fades the old glyph into the new one', (
    tester,
  ) async {
    Widget glyph(FfiInboxBucket b) =>
        _app(Center(child: StatusGlyph(bucket: b)));
    await tester.pumpWidget(glyph(FfiInboxBucket.idle));
    await tester.pumpWidget(glyph(FfiInboxBucket.done));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.bySemanticsLabel('Idle'), findsOneWidget);
    expect(find.bySemanticsLabel('Done'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Idle'), findsNothing);
  });

  testWidgets('the needs-you halo breathes a few times, then rests', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const Center(child: StatusGlyph(bucket: FfiInboxBucket.needsYou))),
    );
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.hasRunningAnimations, isTrue);
    // pumpAndSettle only returns once the halo has stopped.
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion keeps the halo still and swaps glyphs at once', (
    tester,
  ) async {
    _reduceMotion(tester);
    Widget glyph(FfiInboxBucket b) =>
        _app(Center(child: StatusGlyph(bucket: b)));
    await tester.pumpWidget(glyph(FfiInboxBucket.needsYou));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(glyph(FfiInboxBucket.done));
    await tester.pump();
    expect(find.bySemanticsLabel('Needs attention'), findsNothing);
  });

  testWidgets('Entrance lifts a row into place, later rows a little later', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const Column(
          children: <Widget>[
            Entrance(index: 0, child: Text('a')),
            Entrance(index: 3, child: Text('b')),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));
    double opacity(String t) => tester
        .widget<Opacity>(
          find.ancestor(of: find.text(t), matching: find.byType(Opacity)).first,
        )
        .opacity;
    expect(opacity('a'), greaterThan(opacity('b')));
    await tester.pumpAndSettle();
    expect(opacity('a'), 1);
    expect(opacity('b'), 1);
  });

  testWidgets('Motion.of resolves every duration to zero under reduced motion', (
    tester,
  ) async {
    _reduceMotion(tester);
    late Motion motion;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) {
            motion = Motion.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(motion.reduced, isTrue);
    expect(motion.medium, Duration.zero);
    expect(motion.exitOf(motion.long), Duration.zero);
  });

  testWidgets('SharedAxisStack slides a page over the base, back again, and '
      'the base keeps its state', (tester) async {
    Widget host({Widget? top, int depth = 0}) => _app(
      SharedAxisStack(
        base: const _Counter(),
        top: top,
        depth: depth,
      ),
    );
    await tester.pumpWidget(host());
    await tester.tap(find.text('count 0'));
    await tester.pump();
    expect(find.text('count 1'), findsOneWidget);

    await tester.pumpWidget(
      host(top: const Text('space', key: ValueKey<String>('space')), depth: 1),
    );
    await tester.pump(const Duration(milliseconds: 60));
    // Mid-way both pages are drawn: the base moving left, the page from the right.
    expect(_dx(tester, find.text('space')), greaterThan(0));
    expect(find.text('count 1'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('count 1'), findsNothing);

    await tester.pumpWidget(host());
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('space'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('space'), findsNothing);
    expect(find.text('count 1'), findsOneWidget);
  });

  testWidgets('Reveal rises a strip in and lets it go quicker', (tester) async {
    Widget host(bool shown) => _app(
      Align(
        alignment: Alignment.bottomCenter,
        child: Reveal(child: shown ? const Text('strip') : null),
      ),
    );
    await tester.pumpWidget(host(false));
    await tester.pumpWidget(host(true));
    await tester.pump(const Duration(milliseconds: 50));
    final midY = tester.getTopLeft(find.text('strip')).dy;
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('strip')).dy, lessThan(midY));

    await tester.pumpWidget(host(false));
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    expect(find.text('strip'), findsNothing);
  });

  testWidgets('PressScale shrinks while pressed and lets the tap through', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        Center(
          child: PressScale(
            child: TextButton(onPressed: () => taps++, child: const Text('go')),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(tester.getCenter(find.text('go')));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 0.98);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(taps, 1);
  });
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _n = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => setState(() => _n++),
      child: Text('count $_n'),
    ),
  );
}
