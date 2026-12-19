import 'dart:math';

import 'package:flutter/services.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'library.dart';
import 'model.dart';
import 'session.dart';
import 'ui.dart';
import 'review.dart';

class Play extends StatelessWidget {
  const Play(
    this.session, {
    super.key,
    required this.savePgn,
    required this.loadPgn,
    required this.practice,
  });
  final Session session;
  final ValueChanged<Exercise> practice;
  final VoidCallback savePgn, loadPgn;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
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
    final compact = MediaQuery.sizeOf(context).width < 830;
    final view = SplitView(
      key: ValueKey((current?.id, g.review)),
      setup: current == null,
      withPlayers: true,
      board: (size) => Column(
        children: [
          _seat(context, g, side.opposite, active, true),
          PlayBoard(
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
          ),
          _seat(context, g, side, active, false),
        ],
      ),
      panel: current == null
          ? _setup(context)
          : pane(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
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
                          g.favorite
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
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
                          PopupMenuItem(
                            value: 'fen',
                            child: Text('复制当前局面 FEN'),
                          ),
                          PopupMenuItem(value: 'pgn', child: Text('复制棋谱 PGN')),
                          PopupMenuItem(
                            value: 'file',
                            child: Text('导出 PGN 文件'),
                          ),
                        ],
                        onSelected: (key) async {
                          if (key == 'file') {
                            savePgn();
                            return;
                          }
                          try {
                            await Clipboard.setData(
                              ClipboardData(
                                text: key == 'fen' ? f.pos.fen : exportPgn(g),
                              ),
                            );
                            if (context.mounted) {
                              toast(
                                context,
                                key == 'fen' ? '已复制当前局面' : '已复制 PGN 棋谱',
                              );
                            }
                          } on PlatformException {
                            if (context.mounted) toast(context, '无法写入剪贴板');
                          }
                        },
                      ),
                      IconButton(
                        onPressed: s.leave,
                        tooltip: g.review ? '返回新对局' : '保存并返回',
                        icon: Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  if (s.engineError != null)
                    TextButton.icon(
                      onPressed: s.analyze,
                      icon: Icon(Icons.refresh),
                      label: Text(s.engineError!),
                    ),
                  if (g.openingAt(s.displayed) case final opening?)
                    Row(
                      spacing: 7,
                      children: [
                        Icon(
                          Icons.menu_book_outlined,
                          color: c.accent,
                          size: 17,
                        ),
                        Expanded(child: Text(opening, style: c.smallStyle)),
                      ],
                    ),
                  if (s.showBar) _meter(context),
                  if (g.review) Review(s, practice) else _controls(context),
                ],
              ),
              padding: compact
                  ? 13
                  : g.review
                  ? 17
                  : 21,
            ),
    );
    if (current == null) return view;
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

  Widget _seat(
    BuildContext context,
    Game g,
    Side color,
    bool active,
    bool top,
  ) {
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
        final compact = box.maxWidth < 420;
        final quickActions =
            active &&
            compact &&
            g.assist &&
            box.maxWidth > 260 &&
            MediaQuery.sizeOf(ctx).height < 770;
        final tools = quickActions && !top;
        return SizedBox(
          height: 54,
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
                    if (captured.isNotEmpty)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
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
                      ),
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
                  box.maxWidth > 240)
                IconButton(
                  tooltip: '翻转棋盘 · F',
                  onPressed: s.flip,
                  icon: Icon(Icons.swap_vert_rounded, size: 21, color: c.muted),
                ),
              if (clocked)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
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
                )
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

    return pane(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          multiChoice(
            ['AI 对练', '本地双人'],
            p.ai ? 0 : 1,
            (i) => change(() => p.ai = i == 0),
            icons: const [Icons.memory_rounded, Icons.people_outline],
          ),
          const SizedBox(height: 23),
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
                        height: 76,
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
            const SizedBox(height: 22),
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
                        height: 54,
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
          const SizedBox(height: 9),
          action('开始对局', Icons.play_arrow_rounded, s.newGame, primary: true),
          if (resume != null) ...[
            const SizedBox(height: 10),
            Material(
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
            ),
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
      padding: MediaQuery.sizeOf(context).width < 930 ? 17 : 24,
      header: PanelCover(
        '新对局',
        detail: Tooltip(
          message: '导入 PGN 或 FEN',
          child: TextButton.icon(
            onPressed: loadPgn,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.file_open_outlined, size: 16),
            label: const Text('导入棋谱或局面', style: TextStyle(fontSize: 13)),
          ),
        ),
      ),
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

  Widget _meter(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final s = session, score = s.evaluation;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        spacing: 7,
        children: [
          Row(
            children: [
              Text('白方参考胜率', style: c.smallStyle),
              const Spacer(),
              if (score != null && s.live?.source == 'Lichess 云端')
                Text('云端  ', style: c.smallStyle),
              Text(
                score?.label ?? (s.paused ? '已暂停' : '分析中…'),
                style: c.figures,
              ),
            ],
          ),
          ClipRRect(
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
          ),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final s = session, g = s.game;
    final mobile = MediaQuery.sizeOf(context).width < 830;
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
        const SizedBox(height: 10),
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
        const SizedBox(height: 12),
        if (!mobile)
          Moves(
            s,
            height: min(220, max(116, MediaQuery.sizeOf(context).height * .23)),
          ),
        if (g.assist) ...[
          const SizedBox(height: 12),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '建议走 ${notation(g.pos, hint)}   ·   ${hint.uci}    提示 ×${g.last.hints.length}',
                style: c.labelStyle,
              ),
            ),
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
        if (mobile) Moves(s, height: 114) else const Divider(),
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
              onPressed: s.paused
                  ? null
                  : () async {
                      final side = g.options.ai ? g.human : g.pos.turn;
                      if (await confirm(
                            context,
                            '${sideName(side)}认输？',
                            '本局将结束并进入复盘。',
                            '确认认输',
                          ) &&
                          s.current == g) {
                        s.end();
                      }
                    },
              child: Text('认输', style: TextStyle(color: c.red)),
            ),
          ],
        ),
      ],
    );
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
