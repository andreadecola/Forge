import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/motion/confetti_burst.dart';
import '../../../data/repositories/forge_providers.dart' show clockProvider;
import '../../../domain/entities/fasting_session.dart';
import '../application/fasting_providers.dart';

/// Azioni condivise tra card della Home e pagina Digiuno: avviso iniziale,
/// avvio, scelta degli orari, conclusione.
abstract final class FastingActions {
  static const safetyText =
      'Il digiuno non è adatto a tutti. Evitalo o chiedi prima al medico se '
      'sei in gravidanza o allatti, hai il diabete o prendi farmaci per la '
      'glicemia, hai avuto disturbi alimentari, sei minorenne o hai altre '
      'condizioni di salute.\n\nForge tiene solo il tempo: non è un consiglio '
      'medico. Se ti senti male, interrompi e mangia.';

  static Future<bool> _ensureSafetyAccepted(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final store = ref.read(fastingPreferencesStoreProvider);
    if ((await store.load()).safetyNoticeAccepted) return true;
    if (!context.mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('fasting-safety-dialog'),
        title: const Text('Prima di iniziare'),
        content: const SingleChildScrollView(child: Text(safetyText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            key: const ValueKey('fasting-safety-accept'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ho capito'),
          ),
        ],
      ),
    );
    if (accepted != true) return false;
    await store.acceptSafetyNotice();
    return true;
  }

  static Future<bool> _confirmLongFast(
    BuildContext context,
    int targetMinutes,
  ) async {
    if (targetMinutes <= FastingSession.longFastWarningMinutes) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Digiuno lungo'),
        content: const Text(
          'Oltre le 24 ore il digiuno è più impegnativo: fallo solo se lo '
          'conosci bene o sei seguito da un professionista.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continua'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  static Future<void> start(
    BuildContext context,
    WidgetRef ref, {
    required int profileId,
    required FastingProtocol protocol,
    required int targetMinutes,
    DateTime? startedAt,
  }) async {
    if (!await _ensureSafetyAccepted(context, ref)) return;
    if (!context.mounted) return;
    if (!await _confirmLongFast(context, targetMinutes)) return;
    if (!context.mounted) return;
    await _guard(
      context,
      () => ref
          .read(fastingControllerProvider)
          .start(
            profileId: profileId,
            protocol: protocol,
            targetMinutes: targetMinutes,
            startedAt: startedAt,
          ),
    );
  }

  static Future<void> end(
    BuildContext context,
    WidgetRef ref,
    FastingSession session,
  ) async {
    final now = ref.read(clockProvider).now();
    final reached = session.reachedTarget(now);
    if (!reached) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Terminare il digiuno?'),
          content: const Text(
            'Non hai ancora raggiunto l\'obiettivo. Va benissimo fermarsi '
            'prima: verrà salvato come interrotto.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Continua'),
            ),
            FilledButton(
              key: const ValueKey('fasting-end-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Termina'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!context.mounted) return;
    // Obiettivo raggiunto: si festeggia.
    if (reached) celebrate(context);
    await _guard(
      context,
      () => ref.read(fastingControllerProvider).end(session),
    );
  }

  /// Chiede un orario di oggi; se è nel futuro si intende ieri. `null` se
  /// l'utente annulla.
  static Future<DateTime?> pickPastTime(
    BuildContext context,
    WidgetRef ref, {
    required DateTime initial,
    required String helpText,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: helpText,
    );
    if (picked == null) return null;
    final now = ref.read(clockProvider).now();
    var value = DateTime(
      now.year,
      now.month,
      now.day,
      picked.hour,
      picked.minute,
    );
    if (value.isAfter(now)) {
      value = DateTime(
        now.year,
        now.month,
        now.day - 1,
        picked.hour,
        picked.minute,
      );
    }
    return value;
  }

  static Future<void> _guard(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on ArgumentError catch (error) {
      if (!context.mounted) return;
      _show(context, error.message?.toString() ?? 'Valore non valido.');
    } on StateError catch (error) {
      if (!context.mounted) return;
      _show(context, error.message);
    } catch (_) {
      if (!context.mounted) return;
      _show(context, 'Non è stato possibile salvare il digiuno.');
    }
  }

  static void _show(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static String formatClock(DateTime value, DateTime now) {
    final hh = value.hour.toString().padLeft(2, '0');
    final mm = value.minute.toString().padLeft(2, '0');
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(value.year, value.month, value.day);
    final diff = day.difference(today).inDays;
    final prefix = switch (diff) {
      0 => 'oggi',
      1 => 'domani',
      -1 => 'ieri',
      _ => '${value.day}/${value.month}',
    };
    return '$prefix alle $hh:$mm';
  }
}
