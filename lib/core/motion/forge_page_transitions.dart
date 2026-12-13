import 'package:flutter/material.dart';

import 'motion_prefs.dart';

/// Passaggio tra le pagine: la nuova entra salendo e comparendo, quella
/// sotto si scurisce appena. Senza animazioni il cambio è immediato.
class ForgePageTransitionsBuilder extends PageTransitionsBuilder {
  const ForgePageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!MotionPrefs.animate(context)) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final behind = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.85).animate(behind),
      child: FadeTransition(
        opacity: enter,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(enter),
          child: child,
        ),
      ),
    );
  }
}

/// Dissolvenza leggera quando si cambia scheda nella barra in basso.
class FadeOnTabChange extends StatefulWidget {
  const FadeOnTabChange({required this.index, required this.child, super.key});

  final int index;
  final Widget child;

  @override
  State<FadeOnTabChange> createState() => _FadeOnTabChangeState();
}

class _FadeOnTabChangeState extends State<FadeOnTabChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  @override
  void didUpdateWidget(FadeOnTabChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index && MotionPrefs.animate(context)) {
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
    final curve = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    return FadeTransition(
      opacity: Tween<double>(begin: 0.2, end: 1).animate(curve),
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.985, end: 1).animate(curve),
        child: widget.child,
      ),
    );
  }
}
