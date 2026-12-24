import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Cores e fundos das notas. Guardamos a chave; o tom depende do tema.
abstract final class NoteStyle {
  static const colors = <String, ({String name, Color light, Color dark})>{
    '': (name: 'Padrão', light: Color(0xFFFFFBF4), dark: Color(0xFF27252E)),
    'coral': (name: 'Coral', light: Color(0xFFFAAFA8), dark: Color(0xFF77172E)),
    'peach': (
      name: 'Pêssego',
      light: Color(0xFFF39F76),
      dark: Color(0xFF692B17),
    ),
    'sand': (name: 'Areia', light: Color(0xFFFFF8B8), dark: Color(0xFF7C4A03)),
    'mint': (name: 'Menta', light: Color(0xFFE2F6D3), dark: Color(0xFF264D3B)),
    'sage': (name: 'Sálvia', light: Color(0xFFB4DDD3), dark: Color(0xFF0C625D)),
    'fog': (name: 'Neblina', light: Color(0xFFD4E4ED), dark: Color(0xFF256377)),
    'storm': (
      name: 'Tempestade',
      light: Color(0xFFAECCDC),
      dark: Color(0xFF284255),
    ),
    'dusk': (
      name: 'Crepúsculo',
      light: Color(0xFFD3BFDB),
      dark: Color(0xFF472E5B),
    ),
    'blossom': (
      name: 'Flor',
      light: Color(0xFFF6E2DD),
      dark: Color(0xFF6C394F),
    ),
    'clay': (name: 'Argila', light: Color(0xFFE9E3D4), dark: Color(0xFF4B443A)),
    'chalk': (name: 'Giz', light: Color(0xFFEFEFF1), dark: Color(0xFF232427)),
  };

  static const backgrounds = <String, ({String name, IconData icon})>{
    '': (name: 'Nenhum', icon: Icons.block_rounded),
    'lines': (name: 'Pautado', icon: Icons.notes_rounded),
    'grid': (name: 'Quadriculado', icon: Icons.grid_4x4_rounded),
    'dots': (name: 'Pontilhado', icon: Icons.grain_rounded),
    'food': (name: 'Comida', icon: Icons.restaurant_rounded),
    'music': (name: 'Música', icon: Icons.music_note_rounded),
    'travel': (name: 'Viagem', icon: Icons.flight_rounded),
    'places': (name: 'Lugares', icon: Icons.landscape_rounded),
    'party': (name: 'Festa', icon: Icons.celebration_rounded),
  };

  static Color color(String key) {
    final found = colors[key] ?? colors['']!;
    return AppColors.dark ? found.dark : found.light;
  }
}

/// Cor e desenho de fundo de uma nota.
class NoteSurface extends StatelessWidget {
  const NoteSurface({
    super.key,
    required this.color,
    required this.background,
    required this.child,
  });

  final String color;
  final String background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final icon = NoteStyle.backgrounds[background]?.icon;
    final pattern = const {'lines', 'grid', 'dots'}.contains(background);
    final tint = AppColors.ink.withValues(alpha: .09);
    return ColoredBox(
      color: NoteStyle.color(color),
      child: background.isEmpty || icon == null
          ? child
          : Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: pattern
                        ? CustomPaint(painter: _Pattern(background, tint))
                        : Align(
                            alignment: Alignment.bottomRight,
                            child: FittedBox(
                              child: Icon(icon, size: 110, color: tint),
                            ),
                          ),
                  ),
                ),
                child,
              ],
            ),
    );
  }
}

class _Pattern extends CustomPainter {
  const _Pattern(this.kind, this.color);

  final String kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 24.0;
    final paint = Paint()..color = color;
    canvas.clipRect(Offset.zero & size);
    for (var y = gap; y < size.height; y += gap) {
      if (kind == 'dots') {
        for (var x = gap / 2; x < size.width; x += gap) {
          canvas.drawCircle(Offset(x, y), 1.6, paint);
        }
      } else {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    }
    if (kind != 'grid') return;
    for (var x = gap; x < size.width; x += gap) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_Pattern old) => old.kind != kind || old.color != color;
}
