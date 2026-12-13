import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../data/repositories/repository_providers.dart';
import '../application/fasting_providers.dart';

/// Avviso discreto durante l'allenamento se si è a digiuno da molte ore.
/// Non blocca nulla e si può chiudere.
class FastedWorkoutBanner extends ConsumerStatefulWidget {
  const FastedWorkoutBanner({super.key});

  /// Da quante ore di digiuno compare l'avviso.
  static const thresholdHours = 12;

  @override
  ConsumerState<FastedWorkoutBanner> createState() =>
      _FastedWorkoutBannerState();
}

class _FastedWorkoutBannerState extends ConsumerState<FastedWorkoutBanner> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    final profileId = ref.watch(currentProfileProvider).valueOrNull?.id;
    if (profileId == null) return const SizedBox.shrink();
    final fast = ref.watch(activeFastProvider(profileId)).valueOrNull;
    if (fast == null) return const SizedBox.shrink();
    final hours = fast.elapsed(ref.read(clockProvider).now()).inHours;
    if (hours < FastedWorkoutBanner.thresholdHours) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('fasted-workout-banner'),
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: scheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Sei a digiuno da $hours ore: bevi acqua, valuta un\'intensità '
                'più bassa e fermati se ti gira la testa.',
                style: TextStyle(color: scheme.onTertiaryContainer),
              ),
            ),
            IconButton(
              tooltip: 'Chiudi avviso',
              onPressed: () => setState(() => _dismissed = true),
              icon: Icon(Icons.close, color: scheme.onTertiaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}
