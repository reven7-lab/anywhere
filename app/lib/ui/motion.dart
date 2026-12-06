import 'package:material_ui/material_ui.dart';

/// The app's motion language. Every component asks `Motion.of(context)` for
/// its timings so reduced motion turns all of them off in one place.
@immutable
class Motion {
  const Motion._(this.reduced);

  static Motion of(BuildContext context) =>
      Motion._(MediaQuery.disableAnimationsOf(context));

  /// True when the device asks for reduced motion: every duration is zero.
  final bool reduced;

  static const Duration _micro = Duration(milliseconds: 120);
  static const Duration _short = Duration(milliseconds: 200);
  static const Duration _medium = Duration(milliseconds: 280);
  static const Duration _long = Duration(milliseconds: 360);

  /// Emphasized decelerate, for things arriving.
  static const Curve enter = Cubic(0.05, 0.7, 0.1, 1.0);

  /// Emphasized accelerate, for things leaving.
  static const Curve exit = Cubic(0.3, 0.0, 0.8, 0.15);

  /// For things changing in place.
  static const Curve change = Curves.easeInOutCubic;

  /// Press feedback and toggles.
  Duration get micro => _resolve(_micro);

  /// State changes, fades, and revealed inline panels.
  Duration get short => _resolve(_short);

  /// Page pushes and Inbox ↔ Spaces.
  Duration get medium => _resolve(_medium);

  /// Sheets and the welcome entrance.
  Duration get long => _resolve(_long);

  /// Leaving is quicker than arriving.
  Duration exitOf(Duration enterDuration) => enterDuration * 0.75;

  /// Sheet timing for `showModalBottomSheet`.
  AnimationStyle get sheet => AnimationStyle(
    duration: long,
    reverseDuration: exitOf(long),
    curve: enter,
    reverseCurve: exit,
  );

  Duration _resolve(Duration normal) => reduced ? Duration.zero : normal;
}

/// X-axis shared-axis transition: the incoming page fades in from 24dp to the
/// right while the outgoing one fades out 24dp to the left; back reverses it.
/// Used for routes and for the shell's in-place page switches alike.
class SharedAxisTransition extends StatelessWidget {
  const SharedAxisTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  static const double _shift = 24;

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Same widget structure with and without reduced motion, so toggling it
    // never remounts the page.
    final reduced = Motion.of(context).reduced;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        if (reduced) return Opacity(opacity: 1, child: child);
        final inT = Motion.enter.transform(animation.value);
        final outT = Motion.enter.transform(secondaryAnimation.value);
        // Fade-through: the old page clears in the first 30%, the new one
        // fills in over the rest, so they never blur into each other.
        final inOpacity = const Interval(0.3, 1).transform(animation.value);
        final outOpacity =
            1 - const Interval(0, 0.3).transform(secondaryAnimation.value);
        return Opacity(
          opacity: inOpacity * outOpacity,
          child: Transform.translate(
            offset: Offset(_shift * (1 - inT) - _shift * outT, 0),
            child: child,
          ),
        );
      },
    );
  }
}

class SharedAxisPageTransitionsBuilder extends PageTransitionsBuilder {
  const SharedAxisPageTransitionsBuilder();

  @override
  Duration get transitionDuration => Motion._medium;

  @override
  Duration get reverseTransitionDuration => Motion._medium * 0.75;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => SharedAxisTransition(
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
  );
}

/// Lifts a newly built row 6dp into place while it fades in. Rows in one
/// batch start [step] apart by [index], capped at the sixth row.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    this.index = 0,
    this.step = const Duration(milliseconds: 30),
    required this.child,
  });

  final int index;
  final Duration step;
  final Widget child;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final motion = Motion.of(context);
    if (motion.reduced) {
      _controller.value = 1;
      return;
    }
    final delay = widget.step * widget.index.clamp(0, 5);
    _controller.duration = motion.short + delay;
    _delayFraction =
        delay.inMicroseconds / _controller.duration!.inMicroseconds;
    _controller.forward();
  }

  double _delayFraction = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = Interval(
          _delayFraction,
          1,
          curve: Motion.enter,
        ).transform(_controller.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 6 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Keeps [base] mounted and slides [top] over it on the shared X axis. A new
/// top at the same or a deeper [depth] arrives from the right; a shallower
/// one, or no top (back to [base]), arrives from the left. [top] needs a key that
/// changes whenever it stands for a different page.
class SharedAxisStack extends StatefulWidget {
  const SharedAxisStack({
    super.key,
    required this.base,
    this.top,
    this.depth = 0,
  });

  final Widget base;
  final Widget? top;
  final int depth;

  @override
  State<SharedAxisStack> createState() => _SharedAxisStackState();
}

class _SharedAxisStackState extends State<SharedAxisStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
  )..addStatusListener(_onStatus);
  bool _forward = true;
  bool _baseLeaving = false;
  Widget? _topLeaving;

  bool get _moving => _baseLeaving || _topLeaving != null;

  void _onStatus(AnimationStatus status) {
    if (status.isCompleted && _moving) {
      setState(() {
        _baseLeaving = false;
        _topLeaving = null;
      });
    }
  }

  @override
  void didUpdateWidget(SharedAxisStack old) {
    super.didUpdateWidget(old);
    final top = widget.top;
    if (old.top?.key == top?.key && (old.top == null) == (top == null)) return;
    _forward = top != null && (old.top == null || widget.depth >= old.depth);
    _baseLeaving = old.top == null;
    _topLeaving = old.top;
    final motion = Motion.of(context);
    if (motion.reduced) {
      _baseLeaving = false;
      _topLeaving = null;
      _controller.value = 1;
      return;
    }
    _controller.duration = _forward
        ? motion.medium
        : motion.exitOf(motion.medium);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _layer(Key key, Widget child, {bool? entering}) {
    Animation<double> animation = kAlwaysCompleteAnimation;
    Animation<double> secondary = kAlwaysDismissedAnimation;
    if (entering == true) {
      if (_forward) {
        animation = _controller;
      } else {
        secondary = ReverseAnimation(_controller);
      }
    } else if (entering == false) {
      if (_forward) {
        secondary = _controller;
      } else {
        animation = ReverseAnimation(_controller);
      }
    }
    return SharedAxisTransition(
      key: key,
      animation: animation,
      secondaryAnimation: secondary,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = widget.top;
    final baseShown = top == null || _baseLeaving;
    final leaving = _topLeaving;
    final bool? baseEntering = _baseLeaving
        ? false
        : (_moving && top == null ? true : null);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        _layer(
          const ValueKey<String>('shared-axis-base'),
          Offstage(
            offstage: !baseShown,
            child: TickerMode(enabled: baseShown, child: widget.base),
          ),
          entering: baseEntering,
        ),
        if (leaving != null && leaving.key != top?.key)
          _layer(
            ValueKey<Object?>(('shared-axis', leaving.key)),
            leaving,
            entering: false,
          ),
        if (top != null)
          _layer(
            ValueKey<Object?>(('shared-axis', top.key)),
            top,
            entering: _moving ? true : null,
          ),
      ],
    );
  }
}

/// Shows [child] by rising 8dp while fading in and hides it (null) with a
/// quicker fade; the space it takes eases open and shut.
class Reveal extends StatelessWidget {
  const Reveal({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    final switcher = AnimatedSwitcher(
      duration: motion.short,
      reverseDuration: motion.exitOf(motion.short),
      switchInCurve: Motion.enter,
      switchOutCurve: Motion.exit,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.bottomCenter,
        children: <Widget>[...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, 8 * (1 - animation.value)),
            child: child,
          ),
        ),
      ),
      child: child ?? const SizedBox(width: double.infinity),
    );
    // AnimatedSize asserts on a zero duration, so reduced motion skips it.
    if (motion.reduced) return switcher;
    return AnimatedSize(
      duration: motion.short,
      curve: Motion.change,
      alignment: Alignment.bottomCenter,
      child: switcher,
    );
  }
}

/// Shrinks [child] to 0.98 while a finger is down on it. It only listens, so
/// taps, long-presses and swipes still reach the widgets inside.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child});

  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.98 : 1,
        duration: Motion.of(context).micro,
        curve: Motion.change,
        child: widget.child,
      ),
    );
  }
}
