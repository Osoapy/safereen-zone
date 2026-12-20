import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'launcher_bridge.dart';
import 'launcher_config.dart';
import 'launcher_search.dart';
import 'launcher_widgets.dart';

/// Gaveta de apps: busca no topo, mais usados, lista/grade e barra A–Z.
class LauncherDrawer extends StatefulWidget {
  const LauncherDrawer({
    super.key,
    required this.config,
    required this.apps,
    required this.search,
    required this.searchFocus,
    required this.onClose,
    required this.onLaunch,
    required this.onAppMenu,
  });

  final LauncherConfig config;
  final List<AppEntry> apps;
  final TextEditingController search;
  final FocusNode searchFocus;
  final VoidCallback onClose;
  final void Function(AppEntry app, Rect from) onLaunch;
  final void Function(AppEntry app) onAppMenu;

  @override
  State<LauncherDrawer> createState() => _LauncherDrawerState();
}

class _LauncherDrawerState extends State<LauncherDrawer> {
  final _scroll = ScrollController();
  double _pull = 0;
  String? _letter;
  double _letterY = 0;

  LauncherConfig get config => widget.config;

  @override
  void initState() {
    super.initState();
    widget.search.addListener(_onSearch);
  }

  @override
  void didUpdateWidget(LauncherDrawer old) {
    super.didUpdateWidget(old);
    if (old.search != widget.search) {
      old.search.removeListener(_onSearch);
      widget.search.addListener(_onSearch);
    }
  }

  void _onSearch() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  @override
  void dispose() {
    widget.search.removeListener(_onSearch);
    _scroll.dispose();
    super.dispose();
  }

  double get _rowExtent =>
      math.max(
        config.drawerIcons ? config.iconSize : 0,
        config.drawerFontSize * 1.45,
      ) +
      18;

  double get _gridExtent =>
      config.iconSize + (config.drawerFontSize * .7).clamp(11, 16) * 1.5 + 26;

  bool _onScroll(ScrollNotification notification) {
    // Puxar para baixo com a lista no topo fecha a gaveta.
    if (notification is OverscrollNotification &&
        notification.overscroll < 0 &&
        notification.dragDetails != null) {
      _pull -= notification.overscroll;
      if (_pull > 70) {
        _pull = 0;
        widget.onClose();
      }
    } else if (notification is ScrollEndNotification ||
        (notification is ScrollUpdateNotification &&
            (notification.scrollDelta ?? 0) > 0)) {
      _pull = 0;
    }
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null &&
        widget.searchFocus.hasFocus) {
      widget.searchFocus.unfocus();
    }
    return false;
  }

  void _jumpTo(String letter, Map<String, int> index, double y) {
    var target = index[letter];
    if (target == null) {
      // Letra sem app: vai para a próxima que tem.
      for (final next in alphabet.skip(alphabet.indexOf(letter))) {
        if (index[next] != null) {
          target = index[next];
          break;
        }
      }
    }
    if (letter != _letter) HapticFeedback.selectionClick();
    setState(() {
      _letter = letter;
      _letterY = y;
    });
    if (target == null || !_scroll.hasClients) return;
    final offset = config.drawerLayout == 'grid'
        ? (target ~/ config.gridColumns) * _gridExtent
        : target * _rowExtent;
    _scroll.jumpTo(math.min(offset, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.search.text.trim();
    final searching = query.isNotEmpty;
    final list = searching
        ? searchApps(widget.apps, config, query)
        : visibleApps(widget.apps, config);
    final frequent = !searching && config.showFrequent
        ? frequentApps(widget.apps, config, count: config.gridColumns + 1)
        : const <AppEntry>[];
    final showBar =
        !searching && config.alphabetBar && config.drawerSort == 'az';
    final index = showBar ? letterIndex(list, config) : const <String, int>{};
    // O teclado entra por _KeyboardInset: assim a gaveta não é reconstruída
    // (nem a lista reordenada) a cada quadro da animação do teclado.
    final bottom = MediaQuery.viewPaddingOf(context).bottom + 16;
    final textColor = Color(config.textColor);

    final content = searching && list.isEmpty
        ? ListView(
            padding: EdgeInsets.fromLTRB(8, 8, 8, bottom),
            children: [
              _SearchAction(
                config: config,
                icon: Icons.travel_explore_rounded,
                text: 'Buscar "$query" na web',
                onTap: () => LauncherBridge.webSearch(query),
              ),
              _SearchAction(
                config: config,
                icon: Icons.shop_rounded,
                text: 'Buscar "$query" na Play Store',
                onTap: () => LauncherBridge.storeSearch(query),
              ),
            ],
          )
        : config.drawerLayout == 'grid' && !searching
        ? GridView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(8, 4, 8, bottom),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: config.gridColumns,
              mainAxisExtent: _gridExtent,
            ),
            itemCount: list.length,
            itemBuilder: (context, i) => AppTile(
              app: list[i],
              config: config,
              onTap: (rect) => widget.onLaunch(list[i], rect),
              onLongPress: () => widget.onAppMenu(list[i]),
            ),
          )
        : ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(12, 4, 12, bottom),
            itemExtent: _rowExtent,
            itemCount: list.length,
            itemBuilder: (context, i) => AppRow(
              app: list[i],
              config: config,
              fontSize: config.drawerFontSize,
              showIcon: config.drawerIcons,
              onTap: (rect) => widget.onLaunch(list[i], rect),
              onLongPress: () => widget.onAppMenu(list[i]),
            ),
          );

    final bar = showBar
        ? _AlphabetBar(
            present: index.keys.toSet(),
            color: textColor,
            active: _letter,
            onLetter: (letter, y) => _jumpTo(letter, index, y),
            onEnd: () => setState(() => _letter = null),
          )
        : null;
    final left = config.alphabetSide == 'left';

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
            child: TextField(
              controller: widget.search,
              focusNode: widget.searchFocus,
              textInputAction: TextInputAction.search,
              cursorColor: textColor,
              style: TextStyle(color: textColor, fontSize: 18),
              decoration: InputDecoration(
                hintText: 'Buscar apps',
                hintStyle: TextStyle(color: textColor.withValues(alpha: .6)),
                prefixIcon: Icon(Icons.search_rounded, color: textColor),
                suffixIcon: searching
                    ? IconButton(
                        tooltip: 'Limpar busca',
                        onPressed: widget.search.clear,
                        icon: Icon(Icons.close_rounded, color: textColor),
                      )
                    : null,
                filled: true,
                fillColor: textColor.withValues(alpha: .12),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(
                    color: textColor.withValues(alpha: .4),
                  ),
                ),
              ),
              onSubmitted: (_) {
                if (config.enterOpensFirst && list.isNotEmpty) {
                  widget.onLaunch(list.first, Rect.zero);
                } else if (list.isEmpty && query.isNotEmpty) {
                  LauncherBridge.webSearch(query);
                }
              },
            ),
          ),
          if (frequent.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final app in frequent)
                    Expanded(
                      child: AppTile(
                        app: app,
                        config: config,
                        showLabel: config.drawerLayout == 'grid',
                        onTap: (rect) => widget.onLaunch(app, rect),
                        onLongPress: () => widget.onAppMenu(app),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: Stack(
                children: [
                  Row(
                    children: [
                      if (bar != null && left) bar,
                      Expanded(child: _KeyboardInset(child: content)),
                      if (bar != null && !left) bar,
                    ],
                  ),
                  if (_letter != null)
                    Positioned(
                      top: (_letterY - 36).clamp(0, double.infinity),
                      left: left ? 46 : null,
                      right: left ? null : 46,
                      child: Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: textColor.withValues(alpha: .92),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _letter!,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            color: textColor.computeLuminance() > .5
                                ? Colors.black
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchAction extends StatelessWidget {
  const _SearchAction({
    required this.config,
    required this.icon,
    required this.text,
    required this.onTap,
  });

  final LauncherConfig config;
  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    leading: Icon(icon, color: Color(config.textColor)),
    title: Text(text, style: launcherText(config, size: 17)),
    onTap: onTap,
  );
}

/// Barra A–Z: tocar ou arrastar pula para a letra.
class _AlphabetBar extends StatelessWidget {
  const _AlphabetBar({
    required this.present,
    required this.color,
    required this.active,
    required this.onLetter,
    required this.onEnd,
  });

  final Set<String> present;
  final Color color;
  final String? active;
  final void Function(String letter, double y) onLetter;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = constraints.maxHeight;
      void at(Offset position) {
        final i = (position.dy / height * alphabet.length).floor().clamp(
          0,
          alphabet.length - 1,
        );
        onLetter(alphabet[i], position.dy);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) => at(details.localPosition),
        onTapUp: (_) => onEnd(),
        onVerticalDragStart: (details) => at(details.localPosition),
        onVerticalDragUpdate: (details) => at(details.localPosition),
        onVerticalDragEnd: (_) => onEnd(),
        onVerticalDragCancel: onEnd,
        child: SizedBox(
          width: 30,
          child: Column(
            children: [
              for (final letter in alphabet)
                Expanded(
                  child: Center(
                    child: Text(
                      letter,
                      style: TextStyle(
                        fontSize: letter == active ? 15 : 11,
                        fontWeight: letter == active
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: color.withValues(
                          alpha: present.contains(letter) ? .9 : .3,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Afasta o conteúdo do teclado; só este widget depende da altura dele.
class _KeyboardInset extends StatelessWidget {
  const _KeyboardInset({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: child,
  );
}
