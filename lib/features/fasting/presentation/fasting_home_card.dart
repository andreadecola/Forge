import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_routes.dart';
import '../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../domain/entities/fasting_session.dart';
import '../application/fasting_providers.dart';
import 'fasting_actions.dart';
import 'fasting_ring.dart';
import 'fasting_ticker.dart';

/// Card del digiuno nella Home: anello e "Termina" se è in corso, altrimenti
/// avvio rapido con l'ultimo protocollo usato.
class FastingHomeCard extends ConsumerWidget {
  const FastingHomeCard({required this.profileId, super.key});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeFastProvider(profileId));
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('fasting-home-card'),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push(AppRoutes.fasting),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Digiuno', style: theme.textTheme.titleMedium),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 12),
              active.when(
                loading: () => const SizedBox(height: 48),
                error: (_, _) => const Text('Impossibile caricare il digiuno.'),
                data: (session) => session == null
                    ? _Idle(profileId: profileId)
                    : _Running(session: session),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Running extends ConsumerWidget {
  const _Running({required this.session});

  final FastingSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FastingTicker(
      active: true,
      builder: (context) {
        final now = ref.read(clockProvider).now();
        return Row(
          children: [
            FastingRing(session: session, now: now, size: 110),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.protocol.label,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Finisce ${FastingActions.formatClock(session.targetEndAt, now)}',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    key: const ValueKey('fasting-home-end'),
                    onPressed: () => FastingActions.end(context, ref, session),
                    icon: const Icon(Icons.restaurant_outlined),
                    label: const Text('Termina'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Idle extends ConsumerWidget {
  const _Idle({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(lastFastingProtocolProvider).valueOrNull;
    final protocol = prefs?.protocol ?? FastingProtocol.p16_8;
    final minutes = prefs?.targetMinutes ?? 16 * 60;
    final label = protocol == FastingProtocol.custom
        ? '${minutes ~/ 60} h'
        : protocol.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Nessun digiuno in corso.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('fasting-home-start'),
          onPressed: () => FastingActions.start(
            context,
            ref,
            profileId: profileId,
            protocol: protocol,
            targetMinutes: minutes,
          ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text('Inizia digiuno $label'),
        ),
      ],
    );
  }
}
