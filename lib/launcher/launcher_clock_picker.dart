import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'launcher_config.dart';
import 'launcher_widgets.dart';

/// Uma versão do relógio: estilo, peso e segundos.
class ClockVariant {
  const ClockVariant(
    this.name,
    this.style,
    this.weight, {
    this.seconds = false,
  });

  final String name;
  final String style;
  final String weight;
  final bool seconds;

  bool matches(LauncherConfig c) =>
      c.clockStyle == style &&
      (style == 'analog' || c.clockWeight == weight) &&
      c.clockSeconds == seconds;

  void apply(LauncherConfig c) {
    c
      ..clockStyle = style
      ..clockSeconds = seconds;
    if (style != 'analog') c.clockWeight = weight;
  }
}

const clockVariants = [
  ClockVariant('Digital', 'digital', 'regular'),
  ClockVariant('Digital fino', 'digital', 'thin'),
  ClockVariant('Digital negrito', 'digital', 'bold'),
  ClockVariant('Com segundos', 'digital', 'light', seconds: true),
  ClockVariant('Empilhado', 'stacked', 'regular'),
  ClockVariant('Empilhado fino', 'stacked', 'thin'),
  ClockVariant('Empilhado negrito', 'stacked', 'bold'),
  ClockVariant('Analógico', 'analog', 'regular'),
  ClockVariant('Analógico com segundos', 'analog', 'regular', seconds: true),
];

/// Pop-up com as versões do relógio. Devolve a escolhida (ou null).
Future<ClockVariant?> showClockPicker(
  BuildContext context, {
  required LauncherConfig config,
  required DateTime now,
  VoidCallback? onMore,
}) {
  HapticFeedback.mediumImpact();
  return showModalBottomSheet<ClockVariant>(
    context: context,
    backgroundColor: const Color(0xF2141218),
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) =>
        _ClockPicker(config: config, now: now, onMore: onMore),
  );
}

class _ClockPicker extends StatelessWidget {
  const _ClockPicker({required this.config, required this.now, this.onMore});

  final LauncherConfig config;
  final DateTime now;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                'Estilo do relógio',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.15,
                ),
                itemCount: clockVariants.length,
                itemBuilder: (context, i) => _VariantCard(
                  variant: clockVariants[i],
                  config: config,
                  now: now,
                  selected: clockVariants[i].matches(config),
                ),
              ),
            ),
            if (onMore != null)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onMore!();
                },
                icon: const Icon(Icons.tune_rounded, color: Colors.white70),
                label: const Text(
                  'Mais opções do relógio',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VariantCard extends StatelessWidget {
  const _VariantCard({
    required this.variant,
    required this.config,
    required this.now,
    required this.selected,
  });

  final ClockVariant variant;
  final LauncherConfig config;
  final DateTime now;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    // Prévia com as cores do usuário, num tamanho que cabe no cartão.
    final preview = config.copy()
      ..align = 'center'
      ..showDate = false
      ..showBattery = false
      ..clockSize = variant.style == 'analog' ? 30 : 38;
    variant.apply(preview);

    return Material(
      color: Colors.white.withValues(alpha: selected ? .16 : .06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? Colors.white : Colors.white12,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pop(context, variant),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: FittedBox(
                    child: LauncherClock(config: preview, now: now),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                variant.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
