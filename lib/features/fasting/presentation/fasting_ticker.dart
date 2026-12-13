import 'dart:async';

import 'package:flutter/widgets.dart';

/// Ricostruisce [builder] ogni [interval] solo mentre [active] è vero:
/// nessun timer resta acceso quando non c'è un digiuno in corso.
class FastingTicker extends StatefulWidget {
  const FastingTicker({
    required this.active,
    required this.builder,
    this.interval = const Duration(seconds: 30),
    super.key,
  });

  final bool active;
  final Duration interval;
  final WidgetBuilder builder;

  @override
  State<FastingTicker> createState() => _FastingTickerState();
}

class _FastingTickerState extends State<FastingTicker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant FastingTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active ||
        oldWidget.interval != widget.interval) {
      _sync();
    }
  }

  void _sync() {
    _timer?.cancel();
    _timer = widget.active
        ? Timer.periodic(widget.interval, (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
