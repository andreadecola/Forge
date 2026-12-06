import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/activity_level.dart';
import '../../../../core/privacy/privacy_providers.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/utils/age_calculator.dart';
import '../../../../domain/entities/user_profile.dart';
import '../../../../domain/services/body_metrics_service.dart';
import '../../../pressure/application/pressure_providers.dart';
import '../../../weight/application/weight_providers.dart';

/// Riepilogo dei dati di salute nella Home: peso e variazione in evidenza,
/// il resto (BMI, BMR, TDEE, pressione) a richiesta. Di default i valori sono
/// nascosti: chi guarda lo schermo non vede peso o pressione finché
/// l'utente non tocca l'occhio.
class HealthSummaryCard extends ConsumerStatefulWidget {
  const HealthSummaryCard({required this.profile, super.key});

  final UserProfile profile;

  @override
  ConsumerState<HealthSummaryCard> createState() => _HealthSummaryCardState();
}

class _HealthSummaryCardState extends ConsumerState<HealthSummaryCard> {
  static const String _mask = '••••';
  bool _detailsOpen = false;

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final profileId = profile.id!;
    final hidden = ref.watch(hideSensitiveValuesProvider).valueOrNull ?? true;
    final weight = ref.watch(latestWeightProvider(profileId)).valueOrNull;
    final pressure = ref.watch(latestPressureProvider(profileId)).valueOrNull;
    final currentWeight = weight?.weightKg;

    double? bmi;
    double? bmr;
    double? tdee;
    double? difference;
    if (currentWeight != null) {
      bmi = BodyMetricsService.calculateBmi(
        weightKg: currentWeight,
        heightCm: profile.heightCm,
      );
      bmr = BodyMetricsService.calculateBmr(
        weightKg: currentWeight,
        heightCm: profile.heightCm,
        age: calculateAge(profile.birthDate),
        biologicalSexForFormula: profile.biologicalSexForFormula,
      );
      tdee = BodyMetricsService.calculateTdee(
        bmr: bmr,
        activityFactor: ActivityFactors.factorFor(profile.activityLevel),
      );
      difference = BodyMetricsService.calculateWeightDifference(
        initialWeight: profile.initialWeightKg,
        currentWeight: currentWeight,
      );
    }

    String shown(String? value, {String missing = 'Non disponibile'}) =>
        value == null ? missing : (hidden ? _mask : value);

    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Il tuo peso',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const ValueKey('health-toggle-visibility'),
                  tooltip: hidden ? 'Mostra i dati' : 'Nascondi i dati',
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => ref
                      .read(privacySettingsServiceProvider)
                      .setHideSensitiveValues(!hidden),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                key: const ValueKey('health-open-progress'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => context.go(AppRoutes.progress),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _row(
                        context,
                        'Peso attuale',
                        currentWeight == null
                            ? null
                            : shown('${currentWeight.toStringAsFixed(1)} kg'),
                        big: true,
                        missing: 'Aggiungi il primo peso',
                      ),
                      _row(
                        context,
                        'Variazione',
                        difference == null
                            ? null
                            : shown(
                                '${difference >= 0 ? '+' : ''}${difference.toStringAsFixed(1)} kg',
                              ),
                        leading: difference == null || hidden
                            ? null
                            : Icon(
                                difference == 0
                                    ? Icons.remove
                                    : difference < 0
                                    ? Icons.arrow_downward
                                    : Icons.arrow_upward,
                                size: 18,
                                color: muted,
                              ),
                        hint: difference == null
                            ? null
                            : 'rispetto al peso iniziale',
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('health-toggle-details'),
                onPressed: () => setState(() => _detailsOpen = !_detailsOpen),
                icon: Icon(
                  _detailsOpen ? Icons.expand_less : Icons.expand_more,
                ),
                label: Text(
                  _detailsOpen ? 'Nascondi dettagli' : 'Mostra dettagli',
                ),
              ),
            ),
            if (_detailsOpen)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                child: Column(
                  children: [
                    _row(
                      context,
                      'BMI',
                      bmi == null ? null : shown(bmi.toStringAsFixed(1)),
                      hint: 'indice di massa corporea',
                    ),
                    _row(
                      context,
                      'BMR stimato',
                      bmr == null
                          ? null
                          : shown('${bmr.toStringAsFixed(0)} kcal/giorno'),
                      hint: bmr == null && currentWeight != null
                          ? 'Imposta il parametro sesso nel profilo per stimarlo'
                          : 'calorie a riposo',
                    ),
                    _row(
                      context,
                      'TDEE stimato',
                      tdee == null
                          ? null
                          : shown('${tdee.toStringAsFixed(0)} kcal/giorno'),
                      hint: 'calorie con la tua attività',
                    ),
                    _row(
                      context,
                      'Ultima pressione',
                      pressure == null
                          ? null
                          : shown(
                              '${pressure.systolic}/${pressure.diastolic} mmHg',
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

  Widget _row(
    BuildContext context,
    String label,
    String? value, {
    bool big = false,
    String missing = 'Non disponibile',
    Widget? leading,
    String? hint,
  }) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodyMedium),
                if (hint != null)
                  Text(
                    hint,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
          if (leading != null) ...[leading, const SizedBox(width: 4)],
          Flexible(
            child: Text(
              value ?? missing,
              textAlign: TextAlign.end,
              style: value == null
                  ? theme.textTheme.bodyMedium?.copyWith(color: muted)
                  : (big
                        ? theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          )
                        : theme.textTheme.bodyLarge),
            ),
          ),
        ],
      ),
    );
  }
}
