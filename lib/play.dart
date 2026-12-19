import 'dart:math';

import 'package:flutter/services.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'library.dart';
import 'mobile_game.dart';
import 'model.dart';
import 'session.dart';
import 'ui.dart';
import 'review.dart';

Future<void> _share(
  BuildContext context,
  Session s,
  VoidCallback savePgn,
  String key,
) async {
  final g = s.game, f = g.frames[s.displayed];
  if (key == 'file') {
    savePgn();
    return;
  }
  try {
    await Clipboard.setData(
      ClipboardData(text: key == 'fen' ? f.pos.fen : exportPgn(g)),
    );
    if (context.mounted) {
      toast(context, key == 'fen' ? '已复制当前局面' : '已复制 PGN 棋谱');
    }
  } on PlatformException {
    if (context.mounted) toast(context, '无法写入剪贴板');
  }
}

Widget _gameHeading(BuildContext context, Session s, VoidCallback savePgn) {
  final c = Theme.of(context).colorScheme, g = s.game;
  final leave = IconButton(
    onPressed: s.leave,
    tooltip: g.review ? '返回新对局' : '保存并返回',
    icon: Icon(Icons.close_rounded),
  );
  return Row(
    children: [
      Container(
        width: 3,
        height: 22,
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(
          color: c.accent,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            g.review
                ? '对局复盘'
                : g.options.ai
                ? 'AI 对练'
                : '双人对弈',
            style: c.titleStyle,
          ),
        ),
      ),
      IconButton(
        onPressed: () => s.favorite(g),
        tooltip: g.favorite ? '取消收藏' : '收藏棋局',
        icon: Icon(
          g.favorite ? Icons.star_rounded : Icons.star_border_rounded,
          color: g.favorite ? c.gold : c.muted,
        ),
      ),
      PopupMenuButton<String>(
        tooltip: '复制或导出',
        icon: const Icon(Icons.ios_share_rounded, size: 21),
        onOpened: () {
          if (s.replaying) s.togglePlayback();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'fen', child: Text('复制当前局面 FEN')),
          PopupMenuItem(value: 'pgn', child: Text('复制棋谱 PGN')),
          PopupMenuItem(value: 'file', child: Text('导出 PGN 文件')),
        ],
        onSelected: (key) => _share(context, s, savePgn, key),
      ),
      leave,
    ],
  );
}

class Play extends StatelessWidget {
  const Play(
    this.session, {
    super.key,
    required this.savePgn,
    required this.loadPgn,
    required this.practice,
    required this.phone,
    required this.preferences,
    required this.toggleTheme,
    required this.navigate,
  });
  final Session session;
  final bool phone;
  final VoidCallback preferences, toggleTheme;
  final ValueChanged<int> navigate;
  final ValueChanged<Exercise> practice;
  final VoidCallback savePgn, loadPgn;
  @override
  Widget build(BuildContext context) {
    final s = session, prefs = s.prefs;
    final current = s.current;
    final g =
        current ??
        Game(
          options: prefs,
          human: prefs.ai && prefs.color == 1 ? Side.black : Side.white,
        );
    final side = current == null ? g.human : s.orientation;
    final f = g.frames[current == null ? 0 : s.displayed];
    final active = current != null && !g.review;
    Widget board(double size) => PlayBoard(
      pos: f.pos,
      size: size,
      side: side,
      settings: prefs,
      last: f.move,
      onMove: s.canPlay ? s.play : null,
      arrow: current == null ? null : s.arrow,
      cover: active && s.paused
          ? FilledButton.icon(
              icon: Icon(Icons.play_arrow_rounded),
              onPressed: s.resume,
              label: Text('继续对局'),
            )
          : null,
    );
    if (current == null) {
      if (phone) return _setup(context);
      return SplitView(
        setup: true,
        board: (size) => Column(
          children: [
            _seat(context, g, side.opposite, top: true),
            board(size),
            _seat(context, g, side, top: false),
          ],
        ),
        panel: _setup(context),
      );
    }
    final view = phone
        ? MobileGame(
            s,
            key: ValueKey((g.id, g.review)),
            board: board,
            top: _seat(context, g, side.opposite, top: true),
            bottom: _seat(context, g, side, top: false),
            meter: s.showBar ? _meter(context, compact: true) : null,
            practice: practice,
            onMenu: () => _gameMenu(context),
          )
        : LayoutBuilder(
            key: ValueKey((g.id, g.review)),
            builder: (ctx, constraints) => _layout(ctx, constraints, board),
          );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF): s.flip,
        if (g.review) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              s.jump(s.cursor - 1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              s.jump(s.cursor + 1),
          const SingleActivator(LogicalKeyboardKey.home): () => s.jump(0),
          const SingleActivator(LogicalKeyboardKey.end): () => s.jump(g.ply),
          const SingleActivator(
            LogicalKeyboardKey.space,
            includeRepeats: false,
          ): s.togglePlayback,
        } else ...{
          const SingleActivator(
            LogicalKeyboardKey.keyH,
            includeRepeats: false,
          ): () =>
              s.analyze(getHint: true),
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true): s.undo,
          const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): s.undo,
        },
      },
      child: Focus(autofocus: true, child: view),
    );
  }

  static const _seatHeight = 48.0;

  Widget _layout(
    BuildContext context,
    BoxConstraints box,
    Widget Function(double) board,
  ) {
    final s = session, g = s.game;
    final width = box.maxWidth, height = box.maxHeight;
    final beside = width >= 540 && (width >= height + 72 || width >= 1100);
    final minControls = beside ? 96.0 : 162.0;
    final double size, panelWidth, panelHeight;
    final gap = (width * .022).clamp(14.0, 32.0);
    if (beside) {
      final space = width - 2 * (width * .016).clamp(10.0, 28.0) - gap;
      final room = max(0.0, height - 2 * (height * .018).clamp(5.0, 16.0));
      // Give the board the full height whenever the controls still fit.
      panelWidth = (space - room).clamp(
        width < 800 ? 300.0 : 324.0,
        (width * .34).clamp(324.0, 446.0),
      );
      size = min(room, space - panelWidth);
      panelHeight = room - 2 * _seatHeight;
    } else {
      final space = width - (width < 500 ? 8 : 20);
      final room = height - 2 * _seatHeight;
      size = min(space, max(240.0, room - minControls));
      panelWidth = min(space, max(size, 540.0));
      panelHeight = room - size;
    }
    final quick =
        !g.review && g.assist && panelHeight < 235 && (beside || size >= 240);
    final top = _seat(
      context,
      g,
      s.orientation.opposite,
      top: true,
      quickActions: quick,
    );
    final bottom = _seat(
      context,
      g,
      s.orientation,
      top: false,
      quickActions: quick,
    );
    final panel = _gamePanel(
      context,
      compact: !beside || panelHeight < 420,
      quickActions: quick,
    );
    if (!beside) {
      final position = SizedBox(
        width: size,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [top, board(size), bottom],
        ),
      );
      final controls = Column(
        children: [
          SizedBox(width: panelWidth, child: panel),
          const SizedBox(height: 8),
        ],
      );
      if (panelHeight < minControls) {
        return SingleChildScrollView(
          child: Column(children: [position, controls]),
        );
      }
      return Column(
        children: [
          position,
          Expanded(child: SingleChildScrollView(child: controls)),
        ],
      );
    }
    // Keep both clocks visible while moves or review details scroll between them.
    final controls = panelHeight < minControls
        ? SingleChildScrollView(child: Column(children: [top, panel, bottom]))
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              top,
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: panelHeight),
                child: SingleChildScrollView(child: panel),
              ),
              bottom,
            ],
          );
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: gap,
        children: [
          board(size),
          SizedBox(width: panelWidth, child: controls),
        ],
      ),
    );
  }

  Widget _gamePanel(
    BuildContext context, {
    required bool compact,
    required bool quickActions,
  }) {
    final s = session, g = s.game;

    return pane(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _gameHeading(context, s, savePgn),
          if (s.engineError != null)
            TextButton.icon(
              onPressed: s.analyze,
              icon: Icon(Icons.refresh),
              label: Text(s.engineError!),
            ),
          if (g.review || !compact) ?_opening(context),
          if (s.showBar) _meter(context, compact: compact),
          if (g.review)
            Review(s, practice)
          else
            _controls(context, compact: compact, quickActions: quickActions),
        ],
      ),
      padding: compact ? 10 : 16,
    );
  }

  Widget? _opening(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final s = session, g = s.game;
    final opening = g.openingAt(s.displayed);
    if (opening == null) return null;
    return Row(
      spacing: 7,
      children: [
        Icon(Icons.menu_book_outlined, color: c.accent, size: 17),
        Expanded(child: Text(opening, style: c.smallStyle)),
      ],
    );
  }

  Widget _seat(
    BuildContext context,
    Game g,
    Side color, {
    required bool top,
    bool quickActions = false,
  }) {
    final active = session.current != null && !g.review;
    final c = Theme.of(context).colorScheme;
    final s = session;
    final bot = g.options.ai && g.human != color;
    final turn = active && g.pos.turn == color && !s.paused;
    final index = s.current == null ? 0 : s.displayed;
    final time = active
        ? s.remaining(color)
        : g.frames[index].clocks[color.index];
    final seconds = (time / 1000).ceil();
    final clock =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    final advantage = g.frames[index].material * (color == Side.white ? 1 : -1);
    final captured = g.captures(color, index).toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final clocked = !g.options.ai && !g.imported;
    final urgent = turn && time < 30000;
    return LayoutBuilder(
      builder: (ctx, box) {
        final captures = FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: c.night ? const Color(0xffc3c6cc) : c.line,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final k in captured)
                  SizedBox(width: 14, child: piece(k, 15)),
              ],
            ),
          ),
        );
        final clockWidget = Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: urgent
                ? c.red
                : turn
                ? c.accent
                : c.line,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            clock,
            style: TextStyle(
              color: urgent
                  ? c.onError
                  : turn
                  ? c.onPrimary
                  : c.ink,
              fontWeight: FontWeight.w700,
              fontSize: 19,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
        if (phone) {
          final status = s.paused
              ? '已暂停'
              : g.pos.isCheck
              ? '将军'
              : bot
              ? 'AI 思考中'
              : '轮到你走棋';
          return SizedBox(
            height: MobileGame.seatHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                spacing: 8,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color == Side.white
                          ? const Color(0xfff4eee0)
                          : const Color(0xff303b50),
                      border: Border.all(
                        color: turn ? c.accent : c.line,
                        width: turn ? 1.8 : 1,
                      ),
                    ),
                    child: piece(
                      color == Side.white
                          ? PieceKind.whiteKing
                          : PieceKind.blackKing,
                      22,
                    ),
                  ),
                  Expanded(
                    child: Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            g.name(color),
                            style: c.labelStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (bot && box.maxWidth >= 340 && captured.isEmpty)
                          Text(levels[g.options.level], style: c.smallStyle),
                        if (captured.isNotEmpty)
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: box.maxWidth * .18,
                            ),
                            child: captures,
                          ),
                        if (advantage > 0)
                          Text(
                            '+$advantage',
                            style: c.smallStyle.copyWith(
                              color: c.accent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (clocked)
                    clockWidget
                  else if (active && (turn || (s.paused && !top)))
                    tag(
                      status,
                      color: s.paused
                          ? c.muted
                          : g.pos.isCheck
                          ? c.red
                          : c.success,
                      icon: s.paused ? Icons.pause_rounded : Icons.circle,
                    )
                  else if (g.name(color) != sideName(color))
                    Text(sideName(color), style: c.smallStyle),
                ],
              ),
            ),
          );
        }
        final compact = box.maxWidth < 420;
        final tools = quickActions && !top;
        return SizedBox(
          height: _seatHeight,
          child: Row(
            spacing: compact ? 5 : 10,
            children: [
              if (box.maxWidth > 305 && !tools)
                Container(
                  width: 35,
                  height: 35,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: turn ? c.accent : c.line,
                      width: 1.2,
                    ),
                    color: turn ? c.tint : c.raised,
                  ),
                  child: Icon(
                    bot ? Icons.memory_rounded : Icons.person_outline_rounded,
                    color: turn || bot ? c.accent : c.muted,
                    size: 20,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            g.name(color),
                            style: c.labelStyle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (bot && box.maxWidth > 295)
                          Text(
                            '·  ${levels[g.options.level]}',
                            style: c.smallStyle,
                          ),
                        if (turn) Icon(Icons.circle, size: 8, color: c.accent),
                        if (advantage > 0)
                          Text(
                            '+$advantage',
                            style: TextStyle(
                              color: c.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                    if (captured.isNotEmpty) captures,
                  ],
                ),
              ),
              if (tools) ...[
                IconButton(
                  tooltip: '提示',
                  onPressed: s.canPlay && !s.asking
                      ? () => s.analyze(getHint: true)
                      : null,
                  icon: const Icon(Icons.lightbulb_outline, size: 20),
                ),
                IconButton(
                  tooltip: '撤销',
                  onPressed: s.canUndo ? s.undo : null,
                  icon: const Icon(Icons.undo_rounded, size: 21),
                ),
              ],
              if (top == quickActions &&
                  s.current != null &&
                  box.maxWidth >= 240)
                IconButton(
                  tooltip: '翻转棋盘 · F',
                  onPressed: s.flip,
                  icon: Icon(Icons.swap_vert_rounded, size: 21, color: c.muted),
                ),
              if (clocked)
                clockWidget
              else if (box.maxWidth > 260 || !tools) ...[
                Container(
                  height: 13,
                  width: 13,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color == Side.white
                        ? Colors.white
                        : const Color(0xff10141c),
                    border: Border.all(color: c.muted),
                  ),
                ),
                if (!tools) Text(sideName(color), style: c.smallStyle),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _setup(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final s = session, p = s.prefs;
    final resume = s.library.recentGame;
    final pending = s.library.exercises.where(
      (e) => !e.game.mastered.contains(e.ply),
    );
    void change(VoidCallback update) {
      update();
      s.preferencesChanged();
    }

    final start = action(
      '开始对局',
      Icons.play_arrow_rounded,
      s.newGame,
      primary: true,
    );
    final importButton = Tooltip(
      message: '导入 PGN 或 FEN',
      child: TextButton.icon(
        onPressed: loadPgn,
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size(0, phone ? 44 : 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: const Icon(Icons.file_open_outlined, size: 16),
        label: const Text('导入棋谱或局面', style: TextStyle(fontSize: 13)),
      ),
    );
    final resumeTile = resume == null
        ? null
        : Material(
            color: c.paper,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => s.open(resume),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  spacing: 12,
                  children: [
                    thumbnail(resume, p, 56),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 5,
                        children: [
                          Text(
                            '继续上局 · ${resume.displayTitle}',
                            style: c.labelStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '第 ${resume.pos.fullmoves} 回合   ·   ${sideName(resume.pos.turn)}走棋',
                            style: c.smallStyle,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.muted),
                  ],
                ),
              ),
            ),
          );
    Widget options({bool landscape = false, bool short = false}) => pane(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (phone && resumeTile != null) ...[
            resumeTile,
            const SizedBox(height: 12),
          ],
          multiChoice(
            ['AI 对练', '本地双人'],
            p.ai ? 0 : 1,
            (i) => change(() => p.ai = i == 0),
            icons: const [Icons.memory_rounded, Icons.people_outline],
          ),
          SizedBox(height: phone ? 15 : 23),
          if (p.ai) ...[
            sectionTitle(
              '对手难度',
              trailing: Text(
                'Lv. ${p.level + 1}  /  5',
                style: c.smallStyle.copyWith(
                  color: c.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 11),
            Row(
              spacing: 7,
              children: [
                for (final (i, kind) in const [
                  PieceKind.blackPawn,
                  PieceKind.blackKnight,
                  PieceKind.blackBishop,
                  PieceKind.blackRook,
                  PieceKind.blackQueen,
                ].indexed)
                  Expanded(
                    child: choiceTile(
                      p.level == i,
                      SizedBox(
                        height: phone ? 68 : 76,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 6,
                          children: [
                            Image(
                              image: pieces[kind]!,
                              width: 33,
                              height: 33,
                              color: p.level == i ? c.accent : c.muted,
                              filterQuality: FilterQuality.high,
                            ),
                            Text(
                              levels[i],
                              style: c.smallStyle.copyWith(
                                color: p.level == i ? c.accent : c.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      () => change(() => p.level = i),
                    ),
                  ),
              ],
            ),
            SizedBox(height: phone ? 14 : 22),
            Text('执棋颜色', style: c.labelStyle),
            const SizedBox(height: 11),
            Row(
              spacing: 8,
              children: [
                for (int i = 0; i < 3; i++)
                  Expanded(
                    child: choiceTile(
                      p.color == i,
                      SizedBox(
                        height: phone ? 48 : 54,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 7,
                          children: [
                            if (i == 2)
                              Icon(
                                Icons.shuffle_rounded,
                                size: 21,
                                color: p.color == 2 ? c.accent : c.muted,
                              )
                            else
                              _disc(i == 0),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  ['执白', '执黑', '随机'][i],
                                  style: c.labelStyle.copyWith(
                                    fontSize: 14,
                                    color: p.color == i ? c.accent : c.ink,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      () => change(() => p.color = i),
                    ),
                  ),
              ],
            ),
          ] else ...[
            Text('每方用时 · 分钟', style: c.labelStyle),
            const SizedBox(height: 12),
            multiChoice(
              ['1', '3', '5', '10', '15', '30'],
              [1, 3, 5, 10, 15, 30].indexOf(p.minutes),
              (i) => change(() => p.minutes = [1, 3, 5, 10, 15, 30][i]),
            ),
            const SizedBox(height: 24),
            Text('每步加秒', style: c.labelStyle),
            const SizedBox(height: 12),
            multiChoice(
              ['0', '2', '3', '5', '10', '30'],
              [0, 2, 3, 5, 10, 30].indexOf(p.increment),
              (i) => change(() => p.increment = [0, 2, 3, 5, 10, 30][i]),
            ),
          ],
          const SizedBox(height: 11),
          Row(
            children: [
              Icon(
                p.ai
                    ? Icons.analytics_outlined
                    : Icons.tips_and_updates_outlined,
                size: 19,
                color: c.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.ai ? '显示参考胜率' : '允许提示、撤销和评估',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
              Switch(
                value: p.ai ? p.bar : p.assist,
                onChanged: (v) => change(() {
                  if (p.ai) {
                    p.bar = v;
                  } else {
                    p.assist = v;
                  }
                }),
              ),
            ],
          ),
          if (!phone) ...[const SizedBox(height: 9), start],
          if (!phone && resumeTile != null) ...[
            const SizedBox(height: 10),
            resumeTile,
          ],
          if (pending.isNotEmpty) ...[
            const SizedBox(height: 9),
            TextButton.icon(
              onPressed: () => practice(pending.first),
              icon: const Icon(Icons.track_changes_rounded, size: 19),
              label: Text('错题本 · ${pending.length} 处待订正'),
            ),
          ],
        ],
      ),
      padding: phone
          ? 14
          : MediaQuery.sizeOf(context).width < 930
          ? 17
          : 24,
      header: landscape
          ? null
          : short
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 14, 0),
              child: sectionTitle('新对局', trailing: importButton),
            )
          : PanelCover('新对局', detail: importButton),
    );
    if (!phone) return options();
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 520 && box.maxWidth > box.maxHeight) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              spacing: 14,
              children: [
                SizedBox(
                  width: 178,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [
                        Text('新对局', style: c.titleStyle),
                        importButton,
                        start,
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: options(landscape: true),
                  ),
                ),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: options(short: box.maxHeight < 535),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: start,
            ),
          ],
        );
      },
    );
  }

  Widget _disc(bool white) => Container(
    height: 20,
    width: 20,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: white ? const Color(0xffd2caba) : const Color(0xff828895),
      ),
      gradient: RadialGradient(
        center: const Alignment(-.36, -.48),
        radius: .87,
        colors: white
            ? const [Color(0xffffffff), Color(0xfff5f3ec), Color(0xffbab6b0)]
            : const [Color(0xff545b66), Color(0xff1b1f28), Color(0xff090c10)],
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x35000000),
          blurRadius: 3,
          offset: Offset(0, 2),
        ),
      ],
    ),
  );

  Widget _meter(BuildContext context, {required bool compact}) {
    final c = Theme.of(context).colorScheme;
    final s = session, score = s.evaluation;
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 9,
        color: score == null ? c.line : const Color(0xff050810),
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 240),
          widthFactor: (score?.white ?? 0) / 100,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xfff4eee0),
              border: Border.all(color: c.line),
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(9),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: phone
          ? EdgeInsets.zero
          : compact
          ? const EdgeInsets.only(bottom: 7)
          : const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          Row(
            children: [
              Text('白方参考胜率', style: c.smallStyle),
              if (compact)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: bar,
                  ),
                )
              else
                const Spacer(),
              if (score != null && s.live?.source == 'Lichess 云端')
                Text('云端  ', style: c.smallStyle),
              Text(
                score?.label ?? (s.paused ? '已暂停' : '分析中…'),
                style: c.figures,
              ),
            ],
          ),
          if (!compact) bar,
        ],
      ),
    );
  }

  Widget _controls(
    BuildContext context, {
    required bool compact,
    required bool quickActions,
  }) {
    final c = Theme.of(context).colorScheme;
    final s = session, g = s.game;
    final status = s.paused
        ? '已暂停'
        : g.aiTurn
        ? 'AI 思考中…'
        : g.options.ai
        ? '轮到你走棋'
        : '轮到${sideName(g.pos.turn)}';
    final hint = s.hint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact) const SizedBox(height: 6),
        Row(
          children: [
            tag(
              g.pos.isCheck ? '将军 · $status' : status,
              color: g.pos.isCheck
                  ? c.red
                  : s.paused
                  ? c.muted
                  : c.success,
              icon: g.pos.isCheck
                  ? Icons.warning_amber_rounded
                  : s.paused
                  ? Icons.pause
                  : Icons.circle,
            ),
            const Spacer(),
            Text(
              '第 ${g.pos.fullmoves} 回合',
              style: c.labelStyle.copyWith(color: c.muted, fontSize: 14),
            ),
          ],
        ),
        if (!compact) ...[
          const SizedBox(height: 12),
          Moves(
            s,
            height: (MediaQuery.sizeOf(context).height - 540).clamp(
              92.0,
              330.0,
            ),
          ),
        ],
        if (g.assist && (!quickActions || hint != null)) ...[
          const SizedBox(height: 12),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '建议走 ${notation(g.pos, hint)}   ·   ${hint.uci}    提示 ×${g.last.hints.length}',
                style: c.labelStyle,
              ),
            ),
          if (!quickActions)
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: action(
                    s.asking ? '分析中…' : '提示',
                    Icons.lightbulb_outline,
                    s.canPlay && !s.asking
                        ? () => s.analyze(getHint: true)
                        : null,
                  ),
                ),
                Expanded(
                  child: action(
                    '撤销',
                    Icons.undo_rounded,
                    s.canUndo ? s.undo : null,
                  ),
                ),
              ],
            ),
        ],
        const SizedBox(height: 14),
        if (compact) ...[
          ?_opening(context),
          const SizedBox(height: 6),
          Moves(s, height: 114),
        ] else
          const Divider(),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: s.paused ? s.resume : s.pause,
              icon: Icon(s.paused ? Icons.play_arrow : Icons.pause, size: 18),
              label: Text(s.paused ? '继续' : '暂停'),
            ),
            TextButton(
              onPressed: s.canPlay ? () => _draw(context) : null,
              child: Text(g.options.ai ? '申请和棋' : '和棋'),
            ),
            TextButton(
              onPressed: s.paused ? null : () => _resign(context),
              child: Text('认输', style: TextStyle(color: c.red)),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _resign(BuildContext context) async {
    final s = session, g = s.game;
    final side = g.options.ai ? g.human : g.pos.turn;
    if (await confirm(context, '${sideName(side)}认输？', '本局将结束并进入复盘。', '确认认输') &&
        s.current == g) {
      s.end();
    }
  }

  Future<void> _gameMenu(BuildContext context) async {
    final s = session, g = s.game;
    if (s.replaying) s.togglePlayback();
    final c = Theme.of(context).colorScheme;
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) {
        Widget item(
          IconData icon,
          String title,
          VoidCallback? tap, {
          bool danger = false,
        }) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          textColor: danger ? c.red : c.ink,
          iconColor: danger ? c.red : c.muted,
          enabled: tap != null,
          onTap: tap == null ? null : () => Navigator.pop(sheet, tap),
        );
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (g.review)
                  item(Icons.swap_vert_rounded, '翻转棋盘', s.flip)
                else ...[
                  item(
                    Icons.handshake_outlined,
                    g.options.ai ? '申请和棋' : '和棋',
                    s.canPlay ? () => _draw(context) : null,
                  ),
                  item(
                    Icons.flag_outlined,
                    '认输',
                    s.paused ? null : () => _resign(context),
                    danger: true,
                  ),
                ],
                const Divider(height: 1),
                item(
                  Icons.content_copy_rounded,
                  '复制当前局面 FEN',
                  () => _share(context, s, savePgn, 'fen'),
                ),
                item(
                  Icons.copy_all_outlined,
                  '复制棋谱 PGN',
                  () => _share(context, s, savePgn, 'pgn'),
                ),
                item(Icons.ios_share_rounded, '导出 PGN 文件', savePgn),
                const Divider(height: 1),
                item(Icons.tune_rounded, '偏好设置', preferences),
                item(
                  c.night
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                  c.night ? '切换浅色' : '切换深色',
                  toggleTheme,
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      for (final (i, label) in const ['训练', '棋谱', '统计'].indexed)
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop<VoidCallback>(
                              sheet,
                              () => navigate(i + 1),
                            ),
                            child: Text(label),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (context.mounted && s.current == g) action?.call();
  }

  Future<void> _draw(BuildContext context) async {
    final s = session, g = s.game;
    final claims = g.prospectiveClaims();
    final claim = g.claim;
    if (g.options.ai && claims.isEmpty && claim == null) {
      toast(context, '尚未满足三次重复或 50 回合规则');
      return;
    }
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('和棋'),
        children: [
          if (!g.options.ai)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, '协议和棋'),
              child: Text('双方确认同意和棋'),
            ),
          if (claim != null)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, claim),
              child: Text('按 $claim 申请'),
            ),
          for (final item in claims.entries)
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(ctx, '${item.value} · 拟走 ${item.key}'),
              child: Text('拟走 ${item.key} · ${item.value}'),
            ),
        ],
      ),
    );
    if (reason != null && s.current == g) s.end(tie: reason);
  }
}
