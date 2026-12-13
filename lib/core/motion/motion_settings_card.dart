import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'motion_prefs.dart';

/// Profilo → «Animazioni e vibrazioni».
class MotionSettingsCard extends ConsumerWidget {
  const MotionSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final animations =
        ref.watch(motionAnimationsSettingProvider).valueOrNull ?? true;
    final haptics = ref.watch(motionHapticsSettingProvider).valueOrNull ?? true;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Card(
      key: const ValueKey('motion-settings'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Animazioni e vibrazioni',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            SwitchListTile(
              key: const ValueKey('motion-animations'),
              title: const Text('Animazioni'),
              subtitle: Text(
                reduced
                    ? 'Spente dalle impostazioni di accessibilità del telefono'
                    : 'Transizioni, contatori e festeggiamenti',
              ),
              value: animations,
              onChanged: (v) =>
                  saveMotionSetting(ref, MotionKeys.animations, v),
            ),
            SwitchListTile(
              key: const ValueKey('motion-haptics'),
              title: const Text('Vibrazioni'),
              subtitle: const Text(
                'Leggere sui pulsanti, più forti sui traguardi',
              ),
              value: haptics,
              onChanged: (v) => saveMotionSetting(ref, MotionKeys.haptics, v),
            ),
          ],
        ),
      ),
    );
  }
}
