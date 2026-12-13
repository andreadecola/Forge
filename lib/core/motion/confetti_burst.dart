import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion_prefs.dart';

/// Pioggia di coriandoli che parte una volta sola alla comparsa e finisce
/// da sola (circa 2 secondi). Non intercetta i tocchi. Non parte se le
/// animazioni sono spente.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    this.particles = 70,
    this.duration = const Duration(milliseconds: 2200),
    this.seed = 7,
    super.key,
  });

  final int particles;
  final Duration duration;
  final int seed;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Particle> _particles;
  bool _started = false;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    final random = math.Random(widget.seed);
    _particles = List.generate(widget.particles, (_) => _Particle(random));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _enabled = MotionPrefs.animate(context);
    if (_enabled) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      scheme.primary,
      scheme.secondary,
      const Color(0xFF22C55E),
      const Color(0xFFF59E0B),
      const Color(0xFFEC4899),
      const Color(0xFF3D85FF),
    ];
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => _controller.isCompleted
            ? const SizedBox.shrink()
            : CustomPaint(
                size: Size.infinite,
                painter: _ConfettiPainter(
                  particles: _particles,
                  progress: _controller.value,
                  colors: colors,
                ),
              ),
      ),
    );
  }
}

class _Particle {
  _Particle(math.Random r)
    : x = r.nextDouble(),
      drift = (r.nextDouble() - 0.5) * 0.35,
      speed = 0.75 + r.nextDouble() * 0.6,
      delay = r.nextDouble() * 0.25,
      spin = (r.nextDouble() - 0.5) * 14,
      size = 6 + r.nextDouble() * 6,
      color = r.nextInt(6),
      round = r.nextBool();

  final double x;
  final double drift;
  final double speed;
  final double delay;
  final double spin;
  final double size;
  final int color;
  final bool round;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({
    required this.particles,
    required this.progress,
    required this.colors,
  });

  final List<_Particle> particles;
  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in particles) {
      final t = ((progress - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (t <= 0) continue;
      // Cade dall'alto con un po' di deriva e ondeggiamento.
      final y = -20 + (size.height + 40) * t * p.speed;
      final x =
          size.width * (p.x + p.drift * t) +
          math.sin(t * math.pi * 4 + p.spin) * 12;
      final fade = t > 0.8 ? (1 - t) / 0.2 : 1.0;
      paint.color = colors[p.color % colors.length].withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * p.spin);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2.4, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.5,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}

/// Mostra i coriandoli sopra tutta la schermata e fa vibrare il telefono:
/// per i traguardi raggiunti da un'azione (step superato, digiuno finito).
void celebrate(BuildContext context) {
  ForgeHaptics.success(context);
  if (!MotionPrefs.animate(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _SelfRemovingConfetti(onDone: () => entry.remove()),
  );
  overlay.insert(entry);
}

class _SelfRemovingConfetti extends StatefulWidget {
  const _SelfRemovingConfetti({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_SelfRemovingConfetti> createState() => _SelfRemovingConfettiState();
}

class _SelfRemovingConfettiState extends State<_SelfRemovingConfetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2300),
    );
    _controller.forward().whenCompleteOrCancel(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const Positioned.fill(child: ConfettiBurst());
}

/// Schermata di traguardo: coriandoli sopra [child] e una vibrazione alla
/// comparsa. Con [enabled] falso mostra solo [child].
class Celebration extends StatefulWidget {
  const Celebration({required this.child, this.enabled = true, super.key});

  final Widget child;
  final bool enabled;

  @override
  State<Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<Celebration> {
  @override
  void initState() {
    super.initState();
    if (!widget.enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ForgeHaptics.success(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Stack(
      children: [
        widget.child,
        const Positioned.fill(child: ConfettiBurst()),
      ],
    );
  }
}
