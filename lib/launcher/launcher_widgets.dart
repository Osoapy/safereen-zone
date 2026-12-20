import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';
import 'launcher_bridge.dart';
import 'launcher_config.dart';
import 'launcher_search.dart';

FontWeight launcherWeight(String value) => switch (value) {
  'thin' => FontWeight.w200,
  'light' => FontWeight.w300,
  'bold' => FontWeight.w700,
  _ => FontWeight.w400,
};

/// Estilo de texto da tela inicial (fonte, cor e sombra escolhidas).
TextStyle launcherText(
  LauncherConfig config, {
  required double size,
  FontWeight weight = FontWeight.w400,
  double? height,
  double opacity = 1,
}) {
  final base = TextStyle(
    fontSize: size,
    fontWeight: weight,
    height: height,
    color: Color(config.textColor).withValues(alpha: opacity),
    shadows: config.textShadow
        ? const [Shadow(blurRadius: 10, color: Color(0x99000000))]
        : null,
    fontFamily: switch (config.font) {
      'condensed' => 'sans-serif-condensed',
      'serif' => 'serif',
      'mono' => 'monospace',
      _ => null,
    },
  );
  return config.font == 'app' ? GoogleFonts.fredoka(textStyle: base) : base;
}

String launcherCase(LauncherConfig config, String text) =>
    config.uppercase ? text.toUpperCase() : text;

/// Ícone do app no formato escolhido.
class AppIconView extends StatelessWidget {
  const AppIconView({
    super.key,
    required this.app,
    required this.config,
    required this.size,
  });

  final AppEntry app;
  final LauncherConfig config;
  final double size;

  @override
  Widget build(BuildContext context) {
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return SizedBox.square(
      dimension: size,
      child: FutureBuilder<Uint8List?>(
        future: LauncherBridge.icon(app, config, px),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null) return const SizedBox.shrink();
          final image = Image.memory(
            bytes,
            width: size,
            height: size,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          );
          return switch (config.iconShape) {
            'circle' => ClipOval(child: image),
            'squircle' => ClipRSuperellipse(
              borderRadius: BorderRadius.circular(size * .36),
              child: image,
            ),
            'rounded' => ClipRRect(
              borderRadius: BorderRadius.circular(size * .22),
              child: image,
            ),
            'square' => ClipRRect(
              borderRadius: BorderRadius.circular(size * .06),
              child: image,
            ),
            _ => image,
          };
        },
      ),
    );
  }
}

/// Relógio, data, próximo alarme e bateria.
class LauncherClock extends StatelessWidget {
  const LauncherClock({
    super.key,
    required this.config,
    required this.now,
    this.nextAlarm,
    this.battery,
    this.onClockTap,
    this.onDateTap,
  });

  final LauncherConfig config;
  final DateTime now;
  final DateTime? nextAlarm;
  final ({int level, bool charging})? battery;
  final VoidCallback? onClockTap;
  final VoidCallback? onDateTap;

  CrossAxisAlignment get _cross => switch (config.align) {
    'center' => CrossAxisAlignment.center,
    'right' => CrossAxisAlignment.end,
    _ => CrossAxisAlignment.start,
  };

  TextAlign get _textAlign => switch (config.align) {
    'center' => TextAlign.center,
    'right' => TextAlign.right,
    _ => TextAlign.left,
  };

  @override
  Widget build(BuildContext context) {
    final weight = launcherWeight(config.clockWeight);
    final size = config.clockSize;
    final clock = switch (config.clockStyle) {
      'none' => null,
      'stacked' => Column(
        crossAxisAlignment: _cross,
        children: [
          Text(
            formatClock(now, h24: config.clock24h).split(':')[0],
            style: launcherText(
              config,
              size: size,
              weight: weight,
              height: .92,
            ),
          ),
          Text(
            now.minute.toString().padLeft(2, '0'),
            style: launcherText(
              config,
              size: size,
              weight: weight,
              height: .92,
            ),
          ),
        ],
      ),
      'analog' => SizedBox.square(
        dimension: size * 2,
        child: CustomPaint(
          painter: _AnalogClockPainter(
            time: now,
            color: Color(config.textColor),
            seconds: config.clockSeconds,
            shadow: config.textShadow,
          ),
        ),
      ),
      _ => Text(
        formatClock(now, h24: config.clock24h, seconds: config.clockSeconds),
        textAlign: _textAlign,
        style: launcherText(config, size: size, weight: weight, height: 1),
      ),
    };

    final info = <String>[
      if (config.showNextAlarm && nextAlarm != null)
        '⏰ ${formatClock(nextAlarm!, h24: config.clock24h)}',
      if (config.showBattery && battery != null)
        '${battery!.charging ? '⚡' : '🔋'} ${battery!.level}%',
    ];

    final small = launcherText(
      config,
      size: (size * .26).clamp(13, 22),
      opacity: .9,
    );
    return Column(
      crossAxisAlignment: _cross,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (clock != null)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClockTap,
            child: clock,
          ),
        if (config.showDate)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDateTap,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                launcherCase(
                  config,
                  formatLauncherDate(now, config.dateFormat),
                ),
                textAlign: _textAlign,
                style: small,
              ),
            ),
          ),
        if (info.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              info.join('   '),
              textAlign: _textAlign,
              style: small.copyWith(fontSize: (small.fontSize ?? 16) * .9),
            ),
          ),
      ],
    );
  }
}

class _AnalogClockPainter extends CustomPainter {
  _AnalogClockPainter({
    required this.time,
    required this.color,
    required this.seconds,
    required this.shadow,
  });

  final DateTime time;
  final Color color;
  final bool seconds;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 2;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    if (shadow) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
    canvas.drawCircle(center, radius, paint..strokeWidth = 2);
    for (var i = 0; i < 12; i++) {
      final angle = i * math.pi / 6;
      final outer = center + Offset(math.sin(angle), -math.cos(angle)) * radius;
      final inner =
          center +
          Offset(math.sin(angle), -math.cos(angle)) *
              (radius - (i % 3 == 0 ? 12 : 6));
      canvas.drawLine(inner, outer, paint..strokeWidth = i % 3 == 0 ? 3 : 1.5);
    }
    void hand(double turns, double length, double width) {
      final angle = turns * 2 * math.pi;
      canvas.drawLine(
        center,
        center + Offset(math.sin(angle), -math.cos(angle)) * length,
        paint..strokeWidth = width,
      );
    }

    final minutes = time.minute + time.second / 60;
    hand(((time.hour % 12) + minutes / 60) / 12, radius * .5, 4.5);
    hand(minutes / 60, radius * .75, 3);
    if (seconds) hand(time.second / 60, radius * .82, 1.2);
    canvas.drawCircle(center, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_AnalogClockPainter old) =>
      old.time != time || old.color != color || old.seconds != seconds;
}

/// Linha de app (favoritos e gaveta em lista).
class AppRow extends StatelessWidget {
  const AppRow({
    super.key,
    required this.app,
    required this.config,
    required this.fontSize,
    required this.showIcon,
    required this.onTap,
    required this.onLongPress,
    this.weight = FontWeight.w400,
    this.height,
  });

  final AppEntry app;
  final LauncherConfig config;
  final double fontSize;
  final bool showIcon;
  final FontWeight weight;
  final double? height;
  final void Function(Rect from) onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final label = launcherCase(config, config.labelFor(app.key, app.label));
    final align = config.align;
    final text = Flexible(
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: launcherText(config, size: fontSize, weight: weight),
      ),
    );
    final icon = showIcon
        ? AppIconView(app: app, config: config, size: config.iconSize)
        : null;
    return Builder(
      builder: (context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onTap(_rectOf(context)),
        onLongPress: onLongPress,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisAlignment: switch (align) {
                'center' => MainAxisAlignment.center,
                'right' => MainAxisAlignment.end,
                _ => MainAxisAlignment.start,
              },
              children: align == 'right'
                  ? [
                      text,
                      if (icon != null) ...[const SizedBox(width: 16), icon],
                    ]
                  : [
                      if (icon != null) ...[icon, const SizedBox(width: 16)],
                      text,
                    ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ícone com nome embaixo (gaveta em grade e linha de mais usados).
class AppTile extends StatelessWidget {
  const AppTile({
    super.key,
    required this.app,
    required this.config,
    required this.onTap,
    required this.onLongPress,
    this.showLabel = true,
  });

  final AppEntry app;
  final LauncherConfig config;
  final bool showLabel;
  final void Function(Rect from) onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => onTap(_rectOf(context)),
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconView(app: app, config: config, size: config.iconSize),
            if (showLabel) ...[
              const SizedBox(height: 6),
              Text(
                launcherCase(config, config.labelFor(app.key, app.label)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: launcherText(
                  config,
                  size: (config.drawerFontSize * .7).clamp(11, 16),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

Rect _rectOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return Rect.zero;
  final ratio = MediaQuery.devicePixelRatioOf(context);
  final origin = box.localToGlobal(Offset.zero);
  return Rect.fromLTWH(
    origin.dx * ratio,
    origin.dy * ratio,
    box.size.width * ratio,
    box.size.height * ratio,
  );
}

/// Menu de um app (toque longo).
Future<void> showAppActions(
  BuildContext context, {
  required AppEntry app,
  required LauncherConfig config,
  required Future<void> Function(void Function(LauncherConfig)) update,
}) async {
  final favorite = config.favorites.contains(app.key);
  final hidden = config.hidden.contains(app.key);
  final action = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.cream,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: AppIconView(app: app, config: config, size: 40),
            title: Text(
              config.labelFor(app.key, app.label),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(app.package),
          ),
          const Divider(height: 8),
          ListTile(
            leading: Icon(
              favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: AppColors.orange,
            ),
            title: Text(
              favorite ? 'Tirar dos favoritos' : 'Adicionar aos favoritos',
            ),
            onTap: () => Navigator.pop(context, 'favorite'),
          ),
          ListTile(
            leading: const Icon(Icons.edit_rounded, color: AppColors.purple),
            title: const Text('Renomear'),
            onTap: () => Navigator.pop(context, 'rename'),
          ),
          ListTile(
            leading: Icon(
              hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
              color: AppColors.purple,
            ),
            title: Text(hidden ? 'Mostrar na gaveta' : 'Ocultar da gaveta'),
            onTap: () => Navigator.pop(context, 'hide'),
          ),
          ListTile(
            leading: const Icon(
              Icons.info_outline_rounded,
              color: AppColors.muted,
            ),
            title: const Text('Informações do app'),
            onTap: () => Navigator.pop(context, 'info'),
          ),
          if (!app.system)
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
              ),
              title: const Text(
                'Desinstalar',
                style: TextStyle(color: Colors.redAccent),
              ),
              onTap: () => Navigator.pop(context, 'uninstall'),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'favorite':
      await update((c) {
        favorite ? c.favorites.remove(app.key) : c.favorites.add(app.key);
      });
    case 'rename':
      final name = await askAppName(context, app, config);
      if (name == null) return;
      await update((c) {
        if (name.trim().isEmpty || name.trim() == app.label) {
          c.renamed.remove(app.key);
        } else {
          c.renamed[app.key] = name.trim();
        }
      });
    case 'hide':
      await update((c) {
        hidden ? c.hidden.remove(app.key) : c.hidden.add(app.key);
      });
    case 'info':
      await LauncherBridge.appInfo(app);
    case 'uninstall':
      await LauncherBridge.uninstall(app);
  }
}

/// Novo nome (vazio = nome original).
Future<String?> askAppName(
  BuildContext context,
  AppEntry app,
  LauncherConfig config,
) {
  final controller = TextEditingController(
    text: config.labelFor(app.key, app.label),
  );
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Renomear app'),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: app.label),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('Nome original'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: const Text('Salvar'),
        ),
      ],
    ),
  );
}

/// Escolher um app da lista (gestos e favoritos).
Future<AppEntry?> pickApp(
  BuildContext context,
  List<AppEntry> apps,
  LauncherConfig config, {
  String title = 'Escolher app',
}) {
  var query = '';
  return showModalBottomSheet<AppEntry>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cream,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final list = query.isEmpty
            ? ([...apps]..sort(
                (a, b) => foldText(
                  config.labelFor(a.key, a.label),
                ).compareTo(foldText(config.labelFor(b.key, b.label))),
              ))
            : searchApps(apps, config.copy()..hiddenInSearch = true, query);
        return SizedBox(
          height: MediaQuery.sizeOf(context).height * .8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Buscar app',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                  onChanged: (value) => setState(() => query = value),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final app = list[index];
                    return ListTile(
                      leading: AppIconView(app: app, config: config, size: 36),
                      title: Text(config.labelFor(app.key, app.label)),
                      onTap: () => Navigator.pop(context, app),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
