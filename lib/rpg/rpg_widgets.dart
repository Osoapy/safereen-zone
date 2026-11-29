import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'rpg_models.dart';
import 'rpg_theme.dart';

/// Fundo noturno com estrelas discretas.
class RpgBackground extends StatelessWidget {
  const RpgBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: RpgColors.backgroundGradient),
    child: CustomPaint(painter: _StarsPainter(), child: child),
  );
}

class _StarsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final dx = random.nextDouble() * size.width;
      final dy = random.nextDouble() * size.height;
      final r = random.nextDouble() * 1.3 + .2;
      paint.color = (i % 5 == 0 ? RpgColors.gold : RpgColors.parchment)
          .withValues(alpha: random.nextDouble() * .25 + .05);
      canvas.drawCircle(Offset(dx, dy), r, paint);
    }
    // Brilho roxo no topo.
    final glow = Paint()
      ..shader =
          RadialGradient(
            colors: [
              RpgColors.royal.withValues(alpha: .45),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * .8, -40),
              radius: size.width * .9,
            ),
          );
    canvas.drawRect(Offset.zero & size, glow);
  }

  @override
  bool shouldRepaint(_StarsPainter oldDelegate) => false;
}

/// Divisória ornamental: ——— ◆ ———
class RpgDivider extends StatelessWidget {
  const RpgDivider({super.key, this.width = 180});
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Row(
      children: [
        Expanded(child: _line(Alignment.centerRight)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Transform.rotate(
            angle: math.pi / 4,
            child: Container(width: 7, height: 7, color: RpgColors.gold),
          ),
        ),
        Expanded(child: _line(Alignment.centerLeft)),
      ],
    ),
  );

  Widget _line(Alignment toward) => Container(
    height: 1.2,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: toward == Alignment.centerRight
            ? Alignment.centerLeft
            : Alignment.centerRight,
        end: toward,
        colors: [Colors.transparent, RpgColors.gold],
      ),
    ),
  );
}

/// Moldura com borda dourada fina.
class RpgFrame extends StatelessWidget {
  const RpgFrame({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.radius = 22,
    this.padding = EdgeInsets.zero,
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          RpgColors.gold.withValues(alpha: .75),
          RpgColors.royal.withValues(alpha: .6),
          RpgColors.gold.withValues(alpha: .45),
        ],
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .45),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    padding: const EdgeInsets.all(1.2),
    child: Material(
      color: color ?? RpgColors.abyss,
      borderRadius: BorderRadius.circular(radius - 1),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        splashColor: RpgColors.gold.withValues(alpha: .12),
        highlightColor: RpgColors.gold.withValues(alpha: .06),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Estado vazio caprichado, com ícone flutuando.
class RpgEmptyState extends StatefulWidget {
  const RpgEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<RpgEmptyState> createState() => _RpgEmptyStateState();
}

class _RpgEmptyStateState extends State<RpgEmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - value)),
            child: child,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _float,
              builder: (context, child) => Transform.translate(
                offset: Offset(
                  0,
                  -8 * Curves.easeInOut.transform(_float.value),
                ),
                child: child,
              ),
              child: Container(
                width: 118,
                height: 118,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      RpgColors.royal.withValues(alpha: .9),
                      RpgColors.plum.withValues(alpha: .2),
                    ],
                  ),
                  border: Border.all(
                    color: RpgColors.gold.withValues(alpha: .55),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: RpgColors.amethyst.withValues(alpha: .35),
                      blurRadius: 40,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Icon(widget.icon, size: 52, color: RpgColors.gold),
              ),
            ),
            const SizedBox(height: 26),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: RpgText.title(size: 22, color: RpgColors.gold),
            ),
            const SizedBox(height: 10),
            const RpgDivider(width: 140),
            const SizedBox(height: 12),
            Text(
              widget.message,
              textAlign: TextAlign.center,
              style: RpgText.body(
                size: 17,
                color: RpgColors.parchmentDim,
                style: FontStyle.italic,
              ),
            ),
            if (widget.actionLabel != null) ...[
              const SizedBox(height: 26),
              FilledButton.icon(
                onPressed: widget.onAction,
                icon: const Icon(Icons.add_rounded),
                label: Text(widget.actionLabel!),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Entrada escalonada (fade + subida) para itens de lista/grade.
class RpgStaggered extends StatelessWidget {
  const RpgStaggered({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 380 + math.min(index, 10) * 70),
    curve: Curves.easeOutCubic,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, 28 * (1 - value)),
        child: child,
      ),
    ),
    child: child,
  );
}

Future<bool> rpgConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Excluir',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.local_fire_department_rounded,
          color: RpgColors.blood,
          size: 36,
        ),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: RpgColors.blood,
              foregroundColor: RpgColors.parchment,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirm),
          ),
        ],
      ),
    ) ??
    false;

/// Diálogo de categoria: nome + grade de ícones.
Future<({String name, String icon})?> showCategoryDialog(
  BuildContext context, {
  String initialName = '',
  String initialIcon = 'person',
  bool editing = false,
}) {
  final name = TextEditingController(text: initialName);
  var icon = initialIcon;
  return showDialog<({String name, String icon})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(editing ? 'Editar categoria' : 'Nova categoria'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.words,
                  style: RpgText.body(),
                  decoration: const InputDecoration(
                    labelText: 'Nome (ex.: Tavernas, Deuses)',
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final entry in RpgIcons.all.entries)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: icon == entry.key
                              ? RpgColors.gold
                              : RpgColors.plum.withValues(alpha: .6),
                          border: Border.all(
                            color: RpgColors.gold.withValues(alpha: .4),
                          ),
                        ),
                        child: IconButton(
                          tooltip: entry.key,
                          onPressed: () => setState(() => icon = entry.key),
                          icon: Icon(
                            entry.value,
                            color: icon == entry.key
                                ? RpgColors.ink
                                : RpgColors.parchment,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final value = name.text.trim();
              if (value.isEmpty) return;
              Navigator.pop(context, (name: value, icon: icon));
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  ).whenComplete(name.dispose);
}

/// Avatar da ficha: imagem ou ícone da categoria sobre gradiente.
class RpgPortrait extends StatelessWidget {
  const RpgPortrait({
    super.key,
    required this.entry,
    required this.fallbackIcon,
    this.iconSize = 48,
  });

  final RpgEntry entry;
  final IconData fallbackIcon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    if (entry.image != null) {
      return Image.memory(
        entry.image!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        width: double.infinity,
        height: double.infinity,
      );
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [RpgColors.royal, RpgColors.plum, RpgColors.abyss],
        ),
      ),
      child: Center(
        child: Icon(
          fallbackIcon,
          size: iconSize,
          color: RpgColors.gold.withValues(alpha: .7),
        ),
      ),
    );
  }
}
