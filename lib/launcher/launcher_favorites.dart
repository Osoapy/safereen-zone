import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'launcher_bridge.dart';

/// Favoritos da tela inicial. Segurar e arrastar muda a ordem; segurar e
/// soltar sem mover abre as ações do app.
class FavoritesColumn extends StatefulWidget {
  const FavoritesColumn({
    super.key,
    required this.apps,
    required this.spacing,
    required this.crossAxisAlignment,
    required this.itemBuilder,
    required this.onReorder,
    required this.onActions,
  });

  final List<AppEntry> apps;
  final double spacing;
  final CrossAxisAlignment crossAxisAlignment;
  final Widget Function(AppEntry app) itemBuilder;
  final ValueChanged<List<String>> onReorder;
  final ValueChanged<AppEntry> onActions;

  @override
  State<FavoritesColumn> createState() => _FavoritesColumnState();
}

class _FavoritesColumnState extends State<FavoritesColumn> {
  late List<AppEntry> _order = [...widget.apps];
  final _keys = <String, GlobalKey>{};
  int? _dragging;
  double _dy = 0;
  double _shift = 0;
  bool _moved = false;

  @override
  void didUpdateWidget(FavoritesColumn old) {
    super.didUpdateWidget(old);
    if (_dragging == null) _order = [...widget.apps];
  }

  GlobalKey _keyFor(AppEntry app) => _keys.putIfAbsent(app.key, GlobalKey.new);

  double _extent(int index) {
    final box =
        _keyFor(_order[index]).currentContext?.findRenderObject() as RenderBox?;
    return box?.size.height ?? 48;
  }

  void _start(int index) {
    HapticFeedback.mediumImpact();
    setState(() {
      _dragging = index;
      _dy = 0;
      _shift = 0;
      _moved = false;
    });
  }

  void _move(LongPressMoveUpdateDetails details) {
    final index = _dragging;
    if (index == null) return;
    if (details.offsetFromOrigin.distance > 10) _moved = true;
    var current = index;
    var dy = details.offsetFromOrigin.dy - _shift;
    // Passou da metade do vizinho: troca de lugar com ele.
    while (current < _order.length - 1 && dy > _extent(current + 1) / 2) {
      final step = _extent(current + 1);
      _order.insert(current + 1, _order.removeAt(current));
      _shift += step;
      dy -= step;
      current++;
      HapticFeedback.selectionClick();
    }
    while (current > 0 && dy < -_extent(current - 1) / 2) {
      final step = _extent(current - 1);
      _order.insert(current - 1, _order.removeAt(current));
      _shift -= step;
      dy += step;
      current--;
      HapticFeedback.selectionClick();
    }
    setState(() {
      _dragging = current;
      _dy = dy;
    });
  }

  void _end() {
    final index = _dragging;
    if (index == null) return;
    final app = _order[index];
    final moved = _moved;
    final changed = [
      for (var i = 0; i < _order.length; i++)
        if (_order[i].key != widget.apps[i].key) i,
    ].isNotEmpty;
    setState(() {
      _dragging = null;
      _dy = 0;
    });
    if (changed) {
      widget.onReorder([for (final a in _order) a.key]);
    } else if (!moved) {
      widget.onActions(app);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: widget.crossAxisAlignment,
    children: [
      for (var i = 0; i < _order.length; i++)
        GestureDetector(
          key: ValueKey(_order[i].key),
          onLongPressStart: (_) => _start(i),
          onLongPressMoveUpdate: _move,
          onLongPressEnd: (_) => _end(),
          onLongPressCancel: _end,
          child: Transform.translate(
            offset: Offset(0, i == _dragging ? _dy : 0),
            child: AnimatedScale(
              scale: i == _dragging ? 1.06 : 1,
              duration: const Duration(milliseconds: 120),
              child: AnimatedOpacity(
                opacity: _dragging == null || i == _dragging ? 1 : .55,
                duration: const Duration(milliseconds: 120),
                child: Padding(
                  key: _keyFor(_order[i]),
                  padding: EdgeInsets.symmetric(vertical: widget.spacing / 2),
                  child: widget.itemBuilder(_order[i]),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
