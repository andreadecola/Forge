import 'package:flutter/material.dart';

import '../../../core/motion/motion_widgets.dart';
import '../../../domain/entities/fasting_session.dart';
import '../../../domain/services/fasting_insights.dart';

/// Anello di avanzamento del digiuno con tempo trascorso e mancante.
class FastingRing extends StatelessWidget {
  const FastingRing({
    required this.session,
    required this.now,
    this.size = 150,
    super.key,
  });

  final FastingSession session;
  final DateTime now;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final elapsed = session.elapsed(now);
    final reached = session.reachedTarget(now);
    final remaining = session.targetEndAt.difference(now);
    final color = reached ? Colors.green : theme.colorScheme.primary;
    return Semantics(
      label:
          'Digiuno: ${formatFastingDuration(elapsed)} trascorse'
          '${reached ? ', obiettivo raggiunto' : ''}',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: AnimatedFraction(
                value: session.progress(now),
                duration: const Duration(milliseconds: 300),
                builder: (context, v) => CircularProgressIndicator(
                  value: v,
                  strokeWidth: size / 13,
                  strokeCap: StrokeCap.round,
                  color: color,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(size / 8),
              child: FittedBox(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatFastingDuration(elapsed),
                      key: const ValueKey('fasting-elapsed'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      reached
                          ? 'Obiettivo raggiunto'
                          : 'mancano ${formatFastingDuration(remaining)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
