import 'package:flutter/material.dart';

/// Lunghezza minima della password di un backup.
const int kBackupPasswordMinLength = 8;

/// Chiede la password di un backup cifrato. `null` se l'utente annulla.
Future<String?> promptBackupPassword(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (context) => const _PasswordDialog(),
  );
}

/// Scelta dell'utente prima dell'esportazione: [password] vuota = backup non
/// cifrato.
class BackupPasswordChoice {
  const BackupPasswordChoice(this.password);

  final String password;
}

/// Propone di proteggere il backup con una password. `null` se l'utente
/// annulla l'esportazione; una scelta con password vuota se sceglie di non
/// proteggerlo.
Future<BackupPasswordChoice?> promptNewBackupPassword(BuildContext context) {
  return showDialog<BackupPasswordChoice>(
    context: context,
    builder: (context) => const _NewPasswordDialog(),
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();
  bool _visible = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Backup protetto'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Inserisci la password scelta quando hai creato il backup.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('backup-password-field'),
            controller: _controller,
            obscureText: !_visible,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Password',
              suffixIcon: IconButton(
                tooltip: _visible ? 'Nascondi password' : 'Mostra password',
                icon: Icon(_visible ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _visible = !_visible),
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        FilledButton(
          key: const ValueKey('backup-password-confirm'),
          onPressed: _submit,
          child: const Text('Continua'),
        ),
      ],
    );
  }

  void _submit() {
    if (_controller.text.isEmpty) return;
    Navigator.of(context).pop(_controller.text);
  }
}

class _NewPasswordDialog extends StatefulWidget {
  const _NewPasswordDialog();

  @override
  State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _visible = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Proteggi il backup'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Il file contiene peso, pressione e profilo. Con una password '
              'solo chi la conosce potrà leggerlo. Non è recuperabile: se la '
              'dimentichi, il backup non si apre più.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('backup-new-password'),
              controller: _password,
              obscureText: !_visible,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText:
                    'Password (almeno $kBackupPasswordMinLength caratteri)',
                suffixIcon: IconButton(
                  tooltip: _visible ? 'Nascondi password' : 'Mostra password',
                  icon: Icon(
                    _visible ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(() => _visible = !_visible),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('backup-confirm-password'),
              controller: _confirm,
              obscureText: !_visible,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Ripeti la password',
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annulla'),
        ),
        TextButton(
          key: const ValueKey('backup-without-password'),
          onPressed: () =>
              Navigator.of(context).pop(const BackupPasswordChoice('')),
          child: const Text('Senza password'),
        ),
        FilledButton(
          key: const ValueKey('backup-protect'),
          onPressed: _submit,
          child: const Text('Proteggi'),
        ),
      ],
    );
  }

  void _submit() {
    final password = _password.text;
    if (password.length < kBackupPasswordMinLength) {
      setState(() => _error = 'Almeno $kBackupPasswordMinLength caratteri.');
      return;
    }
    if (password != _confirm.text) {
      setState(() => _error = 'Le due password non coincidono.');
      return;
    }
    Navigator.of(context).pop(BackupPasswordChoice(password));
  }
}
