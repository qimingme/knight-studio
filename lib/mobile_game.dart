import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'review.dart';
import 'session.dart';
import 'ui.dart';

class MobileGame extends StatefulWidget {
  static const seatHeight = 44.0;
  const MobileGame(
    this.session, {
    super.key,
    required this.board,
    required this.top,
    required this.bottom,
    required this.meter,
    required this.practice,
    required this.onMenu,
  });

  final Session session;
  final Widget Function(double size) board;
  final Widget top, bottom;
  final Widget? meter;
  final ValueChanged<Exercise> practice;
  final VoidCallback onMenu;

  @override
  State<MobileGame> createState() => _MobileGameState();
}

class _MobileGameState extends State<MobileGame> {
  Session get session => widget.session;
  bool expanded = false;

  Future<void> _history(BuildContext context) async {
    final s = session;
    if (s.replaying) s.togglePlayback();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: ListenableBuilder(
            listenable: s,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                sectionTitle(
                  '本局着法',
                  icon: Icons.format_list_numbered_rounded,
                  trailing: IconButton(
                    tooltip: '关闭着法',
                    onPressed: () => Navigator.pop(sheet),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
                if (s.game.openingAt(s.displayed) case final opening?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      opening,
                      style: Theme.of(context).colorScheme.smallStyle,
                    ),
                  ),
                const SizedBox(height: 8),
                Flexible(
                  child: Moves(
                    s,
                    height: MediaQuery.sizeOf(sheet).height * .52,
                    onSelected: () => Navigator.pop(sheet),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final s = session, g = s.game;
    final c = Theme.of(context).colorScheme;
    final title = g.review
        ? '对局复盘'
        : g.options.ai
        ? 'AI 对练'
        : '双人对弈';
    final hint = s.hint;
    final turn = s.paused
        ? '已暂停'
        : '${sideName(g.pos.turn)}${g.pos.isCheck ? '被将军' : '走棋'}';
    final subtitle = g.review
        ? g.moveLabel(s.cursor)
        : hint != null
        ? '建议走 ${notation(g.pos, hint)}  ·  提示 ×${g.last.hints.length}'
        : !g.options.ai
        ? '第 ${g.pos.fullmoves} 回合  ·  $turn'
        : '第 ${g.pos.fullmoves} 回合';
    return Row(
      children: [
        IconButton(
          onPressed: s.leave,
          tooltip: g.review ? '返回新对局' : '保存并返回',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: c.titleStyle.copyWith(fontSize: 17, height: 1.25),
                  ),
                  Text(
                    subtitle,
                    style: c.smallStyle.copyWith(
                      fontSize: 12,
                      height: 1.35,
                      color: hint != null ? c.accent : c.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (g.review)
          IconButton(
            tooltip: '本局着法',
            onPressed: () => _history(context),
            icon: const Icon(Icons.format_list_numbered_rounded),
          ),
        IconButton(
          tooltip: g.favorite ? '取消收藏' : '收藏棋局',
          onPressed: () => s.favorite(g),
          icon: Icon(
            g.favorite ? Icons.star_rounded : Icons.star_border_rounded,
            color: g.favorite ? c.gold : c.muted,
          ),
        ),
        IconButton(
          tooltip: '更多操作',
          onPressed: widget.onMenu,
          icon: const Icon(Icons.more_horiz_rounded),
        ),
      ],
    );
  }

  Widget _toolbar(BuildContext context) {
    final s = session;
    final c = Theme.of(context).colorScheme;
    Widget tool(
      String label,
      IconData icon,
      VoidCallback? onTap, {
      String? tooltip,
      bool selected = false,
    }) {
      final color = onTap == null
          ? Theme.of(context).disabledColor
          : selected
          ? c.accent
          : c.ink;
      return Expanded(
        child: Tooltip(
          message: tooltip ?? label,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 3,
              children: [
                Icon(icon, color: color, size: 23),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: c.smallStyle.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: c.chrome,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: s.game.review
            ? reviewNavigation(s)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (s.game.assist) ...[
                    tool(
                      s.asking ? '分析中' : '提示',
                      Icons.lightbulb_outline_rounded,
                      s.canPlay && !s.asking
                          ? () => s.analyze(getHint: true)
                          : null,
                      selected: true,
                    ),
                    tool('撤销', Icons.undo_rounded, s.canUndo ? s.undo : null),
                  ],
                  tool('翻转', Icons.swap_vert_rounded, s.flip, tooltip: '翻转棋盘'),
                  tool(
                    '着法',
                    Icons.format_list_numbered_rounded,
                    () => _history(context),
                  ),
                  tool(
                    s.paused ? '继续' : '暂停',
                    s.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    s.paused ? s.resume : s.pause,
                    selected: s.paused,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _details(BuildContext context, {required bool canExpand}) {
    final s = session, g = s.game;
    final c = Theme.of(context).colorScheme;
    final retry = s.engineError == null
        ? null
        : TextButton.icon(
            onPressed: s.analyze,
            icon: const Icon(Icons.refresh),
            label: Text(s.engineError!),
          );
    if (g.review) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 14, right: 4),
            child: Row(
              children: [
                if (widget.meter case final meter?) Expanded(child: meter),
                if (canExpand)
                  Tooltip(
                    message: expanded ? '收起复盘' : '展开复盘',
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => setState(() => expanded = !expanded),
                      label: Text(expanded ? '收起' : '展开'),
                      icon: Icon(
                        expanded
                            ? Icons.unfold_less_rounded
                            : Icons.unfold_more_rounded,
                        size: 18,
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 10, height: 40),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Column(
                children: [?retry, Review(s, widget.practice, mobile: true)],
              ),
            ),
          ),
        ],
      );
    }
    if (retry != null) return Center(child: retry);
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxHeight - (widget.meter == null ? 0 : 36);
        final showOpening = available >= 92 && g.ply != 0;
        final rows =
            (available - (showOpening ? 38 : 0) - 8) ~/ Moves.rowHeight;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.meter != null)
                SizedBox(height: 36, child: Center(child: widget.meter)),
              if (showOpening)
                SizedBox(
                  height: 38,
                  child: Row(
                    spacing: 7,
                    children: [
                      Icon(Icons.menu_book_outlined, size: 17, color: c.accent),
                      Expanded(
                        child: Text(
                          g.openingAt(s.displayed) ?? '本局着法',
                          overflow: TextOverflow.ellipsis,
                          style: c.smallStyle,
                        ),
                      ),
                      Text('${g.ply} 手', style: c.smallStyle),
                    ],
                  ),
                ),
              if (g.ply == 0 && available >= 44)
                Expanded(
                  child: Center(
                    child: Text(
                      s.paused
                          ? '继续对局后即可走棋'
                          : g.aiTurn
                          ? '等待 AI 走棋'
                          : '轻点或拖动棋子开始对局',
                      style: c.smallStyle,
                    ),
                  ),
                )
              else if (rows > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Moves(s, height: rows * Moves.rowHeight),
                )
              else if (widget.meter == null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    g.ply == 0
                        ? '${sideName(g.pos.turn)}先行'
                        : g.moveLabel(g.ply),
                    style: c.labelStyle,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth, height = box.maxHeight;
      final landscape = width >= 500 && width > height;
      const toolbarHeight = 60.0, headerHeight = 50.0;
      final review = session.game.review;
      final minDetails = review ? 144.0 : 36.0;
      final remaining = height - toolbarHeight - headerHeight;
      final seatRoom = remaining - minDetails - MobileGame.seatHeight * 2;
      final seatsFit = seatRoom >= (review && !landscape ? width - 8 : 0);
      final showSeats = !expanded && seatsFit;
      final seatSpace = showSeats ? MobileGame.seatHeight * 2 : 0.0;
      final header = SizedBox(height: headerHeight, child: _header(context));
      final toolbar = SizedBox(height: toolbarHeight, child: _toolbar(context));
      final details = Expanded(
        child: _details(context, canExpand: !landscape || seatsFit),
      );
      if (landscape) {
        final size = min(height - 12, width - 292);
        return Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Row(
            spacing: 10,
            children: [
              widget.board(size),
              Expanded(
                child: Column(
                  children: [
                    header,
                    if (showSeats) ...[widget.top, widget.bottom],
                    details,
                    toolbar,
                  ],
                ),
              ),
            ],
          ),
        );
      }
      final room = max(0.0, remaining - seatSpace - minDetails);
      final size = min(width - 8, expanded ? min(room, height * .36) : room);
      return Column(
        children: [
          header,
          if (showSeats) widget.top,
          widget.board(size),
          if (showSeats) widget.bottom,
          details,
          toolbar,
        ],
      );
    },
  );
}
