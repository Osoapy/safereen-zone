import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../theme/app_colors.dart';
import '../widgets/notice.dart';

enum DrawTool {
  pen('Caneta', Icons.edit_rounded),
  marker('Marcador', Icons.brush_rounded),
  highlighter('Marca-texto', Icons.border_color_rounded),
  eraser('Borracha', Icons.auto_fix_normal_rounded);

  const DrawTool(this.label, this.icon);
  final String label;
  final IconData icon;
}

class DrawStroke {
  DrawStroke(this.tool, this.color, this.width, this.points);

  factory DrawStroke.fromJson(Map<String, dynamic> json) {
    final flat = (json['p'] as List<dynamic>).cast<num>();
    return DrawStroke(
      DrawTool.values.byName(json['t'] as String),
      Color((json['c'] as num).toInt()),
      (json['w'] as num).toDouble(),
      [
        for (var i = 0; i + 1 < flat.length; i += 2)
          Offset(flat[i].toDouble(), flat[i + 1].toDouble()),
      ],
    );
  }

  final DrawTool tool;
  final Color color;
  final double width;
  final List<Offset> points;

  Map<String, dynamic> toJson() => {
    't': tool.name,
    'c': color.toARGB32(),
    'w': width,
    'p': [
      for (final point in points) ...[point.dx.round(), point.dy.round()],
    ],
  };
}

String encodeStrokes(List<DrawStroke> strokes) => jsonEncode(strokes);

List<DrawStroke> decodeStrokes(String? json) => json == null
    ? []
    : [
        for (final stroke in jsonDecode(json) as List<dynamic>)
          DrawStroke.fromJson(stroke as Map<String, dynamic>),
      ];

/// Folha de desenho. O tamanho é fixo; a tela só muda a escala.
class DrawingPage extends StatefulWidget {
  const DrawingPage({super.key, this.strokes, required this.onSave});

  final String? strokes;
  final Future<void> Function(Uint8List image, String strokes) onSave;

  static const sheet = Size(900, 1200);

  @override
  State<DrawingPage> createState() => _DrawingPageState();
}

class _DrawingPageState extends State<DrawingPage> {
  static const _colors = [
    Color(0xFF1F1B2E),
    Color(0xFFD93025),
    Color(0xFFE8833A),
    Color(0xFFF2C230),
    Color(0xFF2E9E5B),
    Color(0xFF2B7DE9),
    Color(0xFF7A4FD0),
    Color(0xFFD65A9A),
    Color(0xFF8A5A3C),
    Color(0xFF8D8D97),
  ];

  late final List<DrawStroke> _strokes = decodeStrokes(widget.strokes);
  final _redo = <DrawStroke>[];
  DrawStroke? _current;
  DrawTool _tool = DrawTool.pen;
  Color _color = _colors.first;
  double _width = 6;
  bool _changed = false;
  bool _saving = false;

  void _start(Offset point) {
    final factor = switch (_tool) {
      DrawTool.pen => 1.0,
      DrawTool.marker => 2.2,
      DrawTool.highlighter => 5.0,
      DrawTool.eraser => 5.0,
    };
    setState(
      () => _current = DrawStroke(_tool, _color, _width * factor, [point]),
    );
  }

  void _move(Offset point) {
    final current = _current;
    if (current == null || (current.points.last - point).distance < 3) return;
    setState(() => current.points.add(point));
  }

  void _end() {
    final current = _current;
    if (current == null) return;
    setState(() {
      _strokes.add(current);
      _redo.clear();
      _current = null;
      _changed = true;
    });
  }

  static Uint8List _jpeg(Uint8List png) =>
      img.encodeJpg(img.decodePng(png)!, quality: 80);

  Future<Uint8List> _render() async {
    final recorder = ui.PictureRecorder();
    _Sheet(_strokes, null).paint(Canvas(recorder), DrawingPage.sheet);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      DrawingPage.sheet.width.round(),
      DrawingPage.sheet.height.round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    final png = data!.buffer.asUint8List();
    // Desenhos muito carregados só cabem no documento em JPEG.
    return png.length < 300 * 1024 ? png : compute(_jpeg, png);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_changed) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(await _render(), encodeStrokes(_strokes));
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showNotice(context, 'Não foi possível salvar o desenho: $error');
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Descartar as mudanças?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Continuar desenhando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_changed,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) _confirmLeave();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Desenho'),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Desfazer',
            onPressed: _strokes.isEmpty
                ? null
                : () => setState(() {
                    _redo.add(_strokes.removeLast());
                    _changed = true;
                  }),
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'Refazer',
            onPressed: _redo.isEmpty
                ? null
                : () => setState(() {
                    _strokes.add(_redo.removeLast());
                    _changed = true;
                  }),
            icon: const Icon(Icons.redo_rounded),
          ),
          IconButton(
            tooltip: 'Salvar desenho',
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : const Icon(Icons.check_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: GestureDetector(
                      onPanDown: (details) => _start(details.localPosition),
                      onPanUpdate: (details) => _move(details.localPosition),
                      onPanEnd: (_) => _end(),
                      onPanCancel: _end,
                      child: CustomPaint(
                        size: DrawingPage.sheet,
                        painter: _Sheet(_strokes, _current),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<DrawTool>(
              showSelectedIcon: false,
              segments: [
                for (final tool in DrawTool.values)
                  ButtonSegment(
                    value: tool,
                    icon: Icon(tool.icon),
                    tooltip: tool.label,
                  ),
              ],
              selected: {_tool},
              onSelectionChanged: (value) =>
                  setState(() => _tool = value.first),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final color in _colors)
                    GestureDetector(
                      onTap: () => setState(() => _color = color),
                      child: Container(
                        width: 34,
                        height: 34,
                        margin: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == _color
                                ? AppColors.orange
                                : AppColors.sand,
                            width: color == _color ? 4 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Slider(
              value: _width,
              min: 2,
              max: 24,
              label: 'Espessura',
              onChanged: (value) => setState(() => _width = value),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Sheet extends CustomPainter {
  const _Sheet(this.strokes, this.current);

  final List<DrawStroke> strokes;
  final DrawStroke? current;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = Colors.white);
    // Camada à parte: a borracha apaga os traços, não o papel.
    canvas.saveLayer(bounds, Paint());
    for (final stroke in [...strokes, ?current]) {
      final paint = Paint()
        ..color = stroke.tool == DrawTool.highlighter
            ? stroke.color.withValues(alpha: .35)
            : stroke.color
        ..strokeWidth = stroke.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..blendMode = stroke.tool == DrawTool.eraser
            ? BlendMode.clear
            : BlendMode.srcOver;
      final points = stroke.points;
      if (points.length == 1) {
        canvas.drawPoints(ui.PointMode.points, points, paint);
        continue;
      }
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length - 1; i++) {
        final middle = (points[i] + points[i + 1]) / 2;
        path.quadraticBezierTo(
          points[i].dx,
          points[i].dy,
          middle.dx,
          middle.dy,
        );
      }
      path.lineTo(points.last.dx, points.last.dy);
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Sheet old) => true;
}
