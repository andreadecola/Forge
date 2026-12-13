import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion_prefs.dart';

/// Durate comuni: brevi, mai un'attesa per l'utente.
abstract final class MotionDurations {
  static const quick = Duration(milliseconds: 220);
  static const medium = Duration(milliseconds: 380);
  static const slow = Duration(milliseconds: 700);
}

/// Entrata morbida (dissolvenza e piccola salita) alla prima comparsa.
/// [index] sfasa l'entrata per gli elementi di una lista.
class Entrance extends StatefulWidget {
  const Entrance({
    required this.child,
    this.index = 0,
    this.offset = 24,
    super.key,
  });

  final Widget child;
  final int index;
  final double offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  static const _step = 60;
  static const _maxDelay = 360;

  late final AnimationController _controller;
  late final Animation<double> _value;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final delay = math.min(widget.index * _step, _maxDelay);
    final total = delay + MotionDurations.medium.inMilliseconds;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    _value = CurvedAnimation(
      parent: _controller,
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MotionPrefs.animate(context)) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _value,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _value.value,
        child: Transform.translate(
          offset: Offset(0, (1 - _value.value) * widget.offset),
          child: child,
        ),
      ),
    );
  }
}

/// Numero che sale fino al valore invece di apparire di colpo.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({
    required this.value,
    this.format,
    this.style,
    this.duration = MotionDurations.slow,
    super.key,
  });

  final num value;
  final String Function(num value)? format;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    String text(num v) =>
        format?.call(v) ??
        (value is int ? '${v.round()}' : v.toStringAsFixed(1));
    if (!MotionPrefs.animate(context)) return Text(text(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) =>
          Text(text(value is int ? v.round() : v), style: style),
    );
  }
}

/// Valore 0..1 che si riempie in modo fluido (barre e anelli).
class AnimatedFraction extends StatelessWidget {
  const AnimatedFraction({
    required this.value,
    required this.builder,
    this.duration = MotionDurations.slow,
    super.key,
  });

  final double value;
  final Widget Function(BuildContext context, double value) builder;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    if (!MotionPrefs.animate(context)) return builder(context, target);
    // Alla prima comparsa si riempie da zero; poi scorre al nuovo valore.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: target),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => builder(context, v),
    );
  }
}

/// Barra di avanzamento che scorre fino al valore.
class AnimatedProgressBar extends StatelessWidget {
  const AnimatedProgressBar({
    required this.value,
    this.minHeight = 6,
    this.color,
    this.backgroundColor,
    super.key,
  });

  final double value;
  final double minHeight;
  final Color? color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return AnimatedFraction(
      value: value,
      builder: (context, v) => ClipRRect(
        borderRadius: BorderRadius.circular(minHeight),
        child: LinearProgressIndicator(
          value: v,
          minHeight: minHeight,
          color: color,
          backgroundColor: backgroundColor,
        ),
      ),
    );
  }
}

/// Piccolo «battito» ogni volta che [trigger] cambia (es. un secondo del
/// conto alla rovescia o una serie spuntata).
class PulseOnChange extends StatefulWidget {
  const PulseOnChange({
    required this.trigger,
    required this.child,
    this.scale = 1.18,
    this.enabled = true,
    super.key,
  });

  final Object? trigger;
  final Widget child;
  final double scale;
  final bool enabled;

  @override
  State<PulseOnChange> createState() => _PulseOnChangeState();
}

class _PulseOnChangeState extends State<PulseOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: MotionDurations.medium,
  );

  @override
  void didUpdateWidget(PulseOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled &&
        oldWidget.trigger != widget.trigger &&
        MotionPrefs.animate(context)) {
      _controller.forward(from: 0);
    }
  }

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
        // Sale in fretta e torna dolcemente.
        final t = _controller.value;
        final bump = t < 0.3
            ? t / 0.3
            : 1 - Curves.easeOut.transform((t - 0.3) / 0.7);
        return Transform.scale(
          scale: 1 + (widget.scale - 1) * (_controller.isAnimating ? bump : 0),
          child: child,
        );
      },
    );
  }
}

/// Comparsa con rimbalzo (icone dei traguardi).
class PopIn extends StatelessWidget {
  const PopIn({
    required this.child,
    this.duration = const Duration(milliseconds: 650),
    super.key,
  });

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (!MotionPrefs.animate(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.elasticOut,
      child: child,
      builder: (context, v, child) =>
          Transform.scale(scale: v.clamp(0.0, 1.3), child: child),
    );
  }
}

/// Cambio di contenuto con dissolvenza e piccolo scorrimento laterale.
/// [contentKey] identifica il contenuto (es. indice dell'esercizio).
class SlideSwitcher extends StatelessWidget {
  const SlideSwitcher({
    required this.contentKey,
    required this.child,
    this.forward = true,
    super.key,
  });

  final Object contentKey;
  final Widget child;
  final bool forward;

  @override
  Widget build(BuildContext context) {
    if (!MotionPrefs.animate(context)) return child;
    return AnimatedSwitcher(
      duration: MotionDurations.medium,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey(contentKey);
        final dx = (forward ? 1 : -1) * (incoming ? 0.12 : -0.12);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(dx, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(contentKey), child: child),
    );
  }
}
