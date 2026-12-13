import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../../core/motion/motion_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../domain/services/fasting_insights.dart';
import '../../weight/application/weight_providers.dart';
import '../application/fasting_providers.dart';

/// Progressi: ore di digiuno per giorno negli ultimi 30 giorni, accanto alla
/// variazione di peso dello stesso periodo. Nessuna correlazione calcolata.
class FastingWeightCard extends ConsumerWidget {
  const FastingWeightCard({required this.profileId, super.key});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions =
        ref.watch(fastingHistoryProvider(profileId)).valueOrNull ?? const [];
    final measurements =
        ref.watch(bodyMeasurementsProvider(profileId)).valueOrNull ?? const [];
    final now = ref.watch(clockProvider).now();
    final trend = FastingWeightTrend.build(
      sessions: sessions,
      weights: [
        for (final m in measurements)
          if (m.weightKg != null) (m.measuredAt, m.weightKg!),
      ],
      now: now,
    );
    final theme = Theme.of(context);
    final change = trend.weightChangeKg;

    return Card(
      key: const ValueKey('fasting-weight-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Digiuno e peso · 30 giorni',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Apri Digiuno',
                  onPressed: () => context.push(AppRoutes.fasting),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (trend.fastingDays == 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Nessun digiuno concluso negli ultimi 30 giorni.',
                  key: ValueKey('fasting-weight-empty'),
                ),
              )
            else ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 140,
                // Le barre crescono dal basso alla prima comparsa.
                child: AnimatedFraction(
                  value: 1,
                  duration: const Duration(milliseconds: 900),
                  builder: (context, grow) => BarChart(
                    BarChartData(
                      maxY: _maxY(trend),
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      barTouchData: BarTouchData(enabled: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        bottomTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            interval: 8,
                            getTitlesWidget: (value, meta) => Text(
                              '${value.toInt()}h',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                      barGroups: [
                        for (var i = 0; i < trend.days.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: trend.days[i].minutes / 60 * grow,
                                width: 5,
                                color: trend.days[i].completed
                                    ? Colors.green
                                    : theme.colorScheme.primary.withValues(
                                        alpha: 0.5,
                                      ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Verde: obiettivo raggiunto',
                style: theme.textTheme.labelSmall,
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _Stat(
                  key: const ValueKey('fasting-weight-days'),
                  label: 'giorni con digiuno',
                  value: '${trend.fastingDays}',
                ),
                _Stat(
                  label: 'obiettivi raggiunti',
                  value: '${trend.completedDays}',
                ),
                _Stat(
                  label: 'media nei giorni di digiuno',
                  value: trend.fastingDays == 0
                      ? '–'
                      : '${trend.averageHoursOnFastingDays.toStringAsFixed(1)} h',
                ),
                _Stat(
                  key: const ValueKey('fasting-weight-change'),
                  label: 'peso nel periodo',
                  value: change == null
                      ? 'servono 2 pesate'
                      : '${change > 0 ? '+' : ''}${change.toStringAsFixed(1)} kg',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Il peso cambia per molti motivi: questo confronto non dimostra '
              'un effetto del digiuno.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static double _maxY(FastingWeightTrend trend) {
    final max = trend.days
        .map((d) => d.minutes / 60)
        .fold<double>(0, (a, b) => a > b ? a : b);
    return max < 16 ? 16 : (max / 8).ceil() * 8.0;
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
