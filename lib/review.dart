import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'session.dart';
import 'ui.dart';

class Moves extends StatefulWidget {
  static const rowHeight = 38.0;
  const Moves(this.session, {super.key, required this.height, this.onSelected});
  final Session session;
  final VoidCallback? onSelected;
  final double height;
  @override
  State<Moves> createState() => _MovesState();
}

class _MovesState extends State<Moves> {
  final scroll = ScrollController();
  (int, double)? last;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final s = widget.session, g = s.game;
    final offset = g.frames.first.pos.turn == Side.white ? 0 : 1;
    final target = (s.cursor, widget.height);
    if (target != last) {
      last = target;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scroll.hasClients || last != target) return;
        final y = ((target.$1 + offset - 1) ~/ 2) * Moves.rowHeight;
        final top = scroll.offset,
            bottom = top + scroll.position.viewportDimension;
        if (y < top || y + Moves.rowHeight > bottom) {
          final start = y < top
              ? y
              : y + Moves.rowHeight - scroll.position.viewportDimension;
          scroll.jumpTo(start.clamp(0.0, scroll.position.maxScrollExtent));
        }
      });
    }
    return Container(
      height: widget.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.paper,
        borderRadius: BorderRadius.circular(13),
      ),
      child: g.ply == 0
          ? Center(child: Text('走出第一步，棋谱将显示在这里', style: c.smallStyle))
          : Scrollbar(
              controller: scroll,
              child: ListView.builder(
                controller: scroll,
                primary: false,
                itemExtent: Moves.rowHeight,
                itemCount: (g.ply + offset + 1) ~/ 2,
                itemBuilder: (ctx, row) {
                  final i = row * 2 + 1 - offset;
                  return ColoredBox(
                    color: row.isEven ? c.paper : c.surface,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 42,
                          child: Center(
                            child: Text(
                              '${g.frames.first.pos.fullmoves + row}.',
                              style: c.smallStyle,
                            ),
                          ),
                        ),
                        for (final n in [i, i + 1]) Expanded(child: _move(n)),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _move(int i) {
    final c = Theme.of(context).colorScheme;
    final s = widget.session, g = s.game;
    if (i < 1 || i > g.ply) return const SizedBox();
    final used = g.frames[i - 1].hints.isNotEmpty;
    final loss = g.loss(i), selected = s.cursor == i;
    final rank = loss == null ? 0 : grade(loss);
    return Material(
      color: selected ? c.tint : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7),
        side: BorderSide(
          color: selected ? c.accent.withValues(alpha: .7) : Colors.transparent,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: g.review
            ? () {
                s.jump(i);
                widget.onSelected?.call();
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  g.frames[i].san,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: selected ? c.accent : c.ink,
                  ),
                ),
              ),
              if (rank > 0)
                Text(
                  ['', '?!', '?', '??'][rank],
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: selected ? c.accent : c.gradesColor[rank],
                  ),
                ),
              if (g.frames[i].note.isNotEmpty)
                Icon(
                  Icons.sticky_note_2_outlined,
                  size: 14,
                  color: selected ? c.accent : c.accent,
                ),
              if (used)
                Icon(
                  Icons.lightbulb_rounded,
                  size: 14,
                  color: selected ? c.accent : c.gold,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget reviewNavigation(Session s) {
  final g = s.game, i = s.cursor;
  Widget jump(String label, IconData icon, int target) => IconButton(
    tooltip: label,
    constraints: const BoxConstraints(minWidth: 34, minHeight: 40),
    padding: const EdgeInsets.all(4),
    onPressed: target >= 0 && target <= g.ply && target != i
        ? () => s.jump(target)
        : null,
    icon: Icon(icon),
  );
  return Builder(
    builder: (context) {
      final c = Theme.of(context).colorScheme;
      return Row(
        children: [
          for (final control in [
            jump('初始局面', Icons.first_page_rounded, 0),
            jump('上一手 · ←', Icons.chevron_left, i - 1),
            IconButton.filled(
              style: IconButton.styleFrom(foregroundColor: c.onPrimary),
              onPressed: g.ply == 0 ? null : s.togglePlayback,
              tooltip: s.replaying ? '暂停播放' : '自动播放',
              icon: Icon(
                s.replaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: g.ply == 0 ? c.muted : c.onPrimary,
              ),
            ),
            jump('下一手 · →', Icons.chevron_right, i + 1),
            jump('末局面', Icons.last_page_rounded, g.ply),
            TextButton(
              onPressed: s.toggleSpeed,
              style: TextButton.styleFrom(
                minimumSize: const Size(32, 40),
                padding: const EdgeInsets.symmetric(horizontal: 5),
              ),
              child: Text(s.fastReplay ? '2×' : '1×'),
            ),
          ])
            Expanded(child: Center(child: control)),
        ],
      );
    },
  );
}

class Review extends StatelessWidget {
  const Review(this.s, this.practice, {this.mobile = false, super.key});
  final bool mobile;
  final Session s;
  final ValueChanged<Exercise> practice;

  Future<void> study(BuildContext context) async {
    if (s.replaying) s.togglePlayback();
    final game = s.game;
    final index = max(0, s.cursor - 1);
    final line = s.variation(index);
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => _Variation(s, line),
      );
    } finally {
      if (context.mounted && s.current == game) s.endVariation();
    }
  }

  Future<void> editNote(BuildContext context) async {
    final game = s.game, index = s.cursor;
    s.jump(index);
    var draft = game.frames[index].note;
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('复盘笔记 · ${game.moveLabel(index)}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: TextFormField(
              autofocus: true,
              initialValue: draft,
              minLines: 3,
              maxLines: 6,
              maxLength: 500,
              onChanged: (value) => draft = value,
              decoration: const InputDecoration(hintText: '当时在想什么？下次要注意什么？'),
            ),
          ),
        ),
        actions: [
          if (game.frames[index].note.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: Text(
                '删除笔记',
                style: TextStyle(color: Theme.of(ctx).colorScheme.red),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, draft),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (value != null && context.mounted && s.current == game) {
      s.note(index, value);
    }
  }

  Future<void> overview(BuildContext context) async {
    if (s.replaying) s.togglePlayback();
    final game = s.game;
    final index = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('复盘重点'),
        content: SizedBox(
          width: 440,
          child: ListenableBuilder(
            listenable: s,
            builder: (context, _) {
              final c = Theme.of(context).colorScheme;
              final moves = game.keyMoves;
              final notes = game.notes.toList();
              final complete = game.frames.every((f) => f.score != null);
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      '${game.options.ai ? '我的' : '双方'}胜率损失 · 由高到低',
                      style: c.labelStyle,
                    ),
                    Text(
                      '按走棋方损失的百分点分级，5 为不精准，10 为失误，20 为严重失误。',
                      style: c.smallStyle,
                    ),
                    if (!complete)
                      Text(
                        s.engineError ?? '正在分析，列表会自动更新…',
                        style: c.smallStyle,
                      ),
                    if (moves.isEmpty && complete)
                      Text('没有损失达到 5 个百分点的着法。', style: c.smallStyle),
                    for (final i in moves)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: thumbnail(game, s.prefs, 48, at: i - 1),
                        title: Text(game.moveLabel(i), style: c.labelStyle),
                        subtitle: Text(
                          grades[grade(game.loss(i)!)],
                          style: c.smallStyle,
                        ),
                        trailing: tag(
                          '−${game.loss(i)!.toStringAsFixed(1)}',
                          color: c.gradesColor[grade(game.loss(i)!)],
                        ),
                        onTap: () => Navigator.pop(ctx, i),
                      ),
                    if (notes.isNotEmpty) ...[
                      const Divider(),
                      Text('我的笔记', style: c.labelStyle),
                      for (final i in notes)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(game.moveLabel(i)),
                          subtitle: Text(
                            game.frames[i].note,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.pop(ctx, i),
                        ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    if (index != null && context.mounted && s.current == game) s.jump(index);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final g = s.game, i = s.cursor;
    final count = g.frames.where((f) => f.score != null).length;
    final loss = g.loss(i),
        before = i > 0 ? g.frames[i - 1] : null,
        after = g.frames[i];
    final best = before?.score?.best;
    final original = s.library.games
        .where((item) => item.id == g.parent)
        .firstOrNull;
    final outcome = g.resultText;
    final values = g.frames.map((f) => f.score?.white).toList();
    final mistakes = <int>[], hints = <int>[];
    for (int n = 1; n <= g.ply; n++) {
      if ((g.loss(n) ?? 0) >= 5) mistakes.add(n);
      if (g.frames[n - 1].hints.isNotEmpty) hints.add(n);
    }
    Widget next(String label, List<int> indexes) => TextButton(
      onPressed: indexes.isEmpty
          ? null
          : () => s.jump(
              indexes.where((n) => n > i).firstOrNull ?? indexes.first,
            ),
      child: Text('$label  ${indexes.length}'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '$outcome · ${g.reason}',
                style: c.labelStyle.copyWith(color: c.accent),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text('$i / ${g.ply}   ', style: c.smallStyle),
            Text(
              count == values.length ? '分析完成' : '已分析 $count / ${values.length}',
              style: c.smallStyle.copyWith(
                color: count == values.length ? c.success : c.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            void choose(double dx) =>
                s.jump((dx / constraints.maxWidth * g.ply).round());
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTapDown: (d) => choose(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => choose(d.localPosition.dx),
                child: CustomPaint(
                  size: Size(constraints.maxWidth, mobile ? 52 : 68),
                  painter: _Chart(values, i, mistakes, c),
                ),
              ),
            );
          },
        ),
        if (!mobile) ...[
          reviewNavigation(s),
          Moves(s, height: MediaQuery.sizeOf(context).height >= 770 ? 114 : 76),
        ],
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () => overview(context),
              icon: const Icon(Icons.insights_rounded, size: 18),
              label: const Text('复盘重点'),
            ),
            next('失误', mistakes),
            next('提示', hints),
            IconButton(
              tooltip: after.note.isEmpty ? '写笔记' : '编辑笔记',
              onPressed: () => editNote(context),
              icon: Icon(
                after.note.isEmpty
                    ? Icons.note_add_outlined
                    : Icons.sticky_note_2,
                color: c.accent,
                size: 21,
              ),
            ),
          ],
        ),
        if (after.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: c.tint,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: () => editNote(context),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(after.note, style: c.labelStyle),
                ),
              ),
            ),
          ),
        const Divider(height: 12),
        if (before != null) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${number(before.pos)} ${after.san}',
                style: c.figures.copyWith(fontSize: 18),
              ),
              if (loss != null)
                tag(
                  loss < .05
                      ? grades[grade(loss)]
                      : '${grades[grade(loss)]}  −${loss.toStringAsFixed(1)}',
                  color: c.gradesColor[grade(loss)],
                ),
              if (before.hints.isNotEmpty)
                tag(
                  '提示 ×${before.hints.length}',
                  icon: Icons.lightbulb_outline,
                  color: c.gold,
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (loss != null)
            Text(
              '白方胜率   ${before.score!.label}   →   ${after.score!.label}',
              style: c.smallStyle,
            ),
          if (best != null &&
              before.score!.mate != null &&
              (before.score!.mate! > 0) == (before.pos.turn == Side.white) &&
              after.score != null &&
              after.score!.mate == null &&
              !after.pos.isCheckmate)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('可能错过强制将杀', style: TextStyle(color: c.gold)),
            ),
          if (g.mistakes.contains(i))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => practice((game: g, ply: i)),
                icon: Icon(
                  g.mastered.contains(i)
                      ? Icons.check_circle_outline
                      : Icons.track_changes_rounded,
                  size: 18,
                ),
                label: Text(g.mastered.contains(i) ? '已订正 · 再练一次' : '练习这一步'),
              ),
            ),
          if (best != null)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: s.togglePreview,
                  icon: Icon(
                    s.preview
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                  label: Text(
                    s.preview
                        ? '返回实战'
                        : best == after.move!.uci
                        ? '已走最佳着法'
                        : '查看最佳着法  ${notation(before.pos, NormalMove.fromUci(best))}',
                  ),
                ),
                TextButton.icon(
                  onPressed: () => study(context),
                  icon: const Icon(Icons.account_tree_outlined, size: 18),
                  label: const Text('引擎推演'),
                ),
              ],
            ),
        ] else
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('初始局面', style: c.labelStyle),
              if (g.frames.first.score?.best != null)
                TextButton.icon(
                  onPressed: () => study(context),
                  icon: const Icon(Icons.account_tree_outlined, size: 18),
                  label: const Text('引擎推演'),
                ),
            ],
          ),
        const SizedBox(height: 8),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: action(
                '从这步重走',
                Icons.fork_right_rounded,
                g.ply == 0 && g.pos.isGameOver
                    ? null
                    : () => s.open(g.branch(max(0, i - 1))),
              ),
            ),
            Expanded(
              child: g.imported || g.parent != null
                  ? action('新对局', Icons.add, s.leave)
                  : action(
                      g.options.ai ? '换色再战' : '再来一局',
                      Icons.refresh_rounded,
                      s.rematch,
                    ),
            ),
          ],
        ),
        if (original != null) ...[
          if (before != null &&
              i <= original.ply &&
              before.pos.fen == original.frames[i - 1].pos.fen)
            Text(
              '原局走法  ${original.frames[i].san}    ·    本次走法  ${after.san}',
              style: c.smallStyle,
            ),
          TextButton(
            onPressed: () {
              s.open(original);
              s.jump(i);
            },
            child: Text('查看原局'),
          ),
        ],
      ],
    );
  }
}

class _Variation extends StatefulWidget {
  const _Variation(this.session, this.line);
  final Session session;
  final Future<Game?> line;
  @override
  State<_Variation> createState() => _VariationState();
}

class _VariationState extends State<_Variation> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final viewport = MediaQuery.sizeOf(context);
    final size = min(
      408.0,
      min(viewport.width - 76, max(190.0, viewport.height - 330)),
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: size + 40,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Row(
                children: [
                  Expanded(child: Text('引擎推演', style: c.titleStyle)),
                  IconButton(
                    tooltip: '关闭推演',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              FutureBuilder<Game?>(
                future: widget.line,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(28),
                      child: Column(
                        spacing: 12,
                        children: [
                          CircularProgressIndicator(),
                          Text('Stockfish 正在计算后续着法…'),
                        ],
                      ),
                    );
                  }
                  final line = snapshot.data;
                  if (line == null || line.ply == 0) {
                    return const Text('暂时无法推演，请关闭后重试。');
                  }
                  return _moves(line, size, c);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moves(Game line, double size, ColorScheme c) {
    final s = widget.session;
    final frame = line.frames[index];
    void jump(int step) => setState(() => index = step.clamp(0, line.ply));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            jump(index - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            jump(index + 1),
      },
      child: Focus(
        autofocus: true,
        child: Column(
          spacing: 10,
          children: [
            Row(
              children: [
                Text(
                  '起点白方胜率  ${line.frames.first.score!.label}',
                  style: c.smallStyle,
                ),
                const Spacer(),
                Text('$index / ${line.ply}', style: c.smallStyle),
              ],
            ),
            PlayBoard(
              pos: frame.pos,
              size: size,
              side: s.orientation,
              settings: s.prefs,
              last: frame.move,
              arrow: index < line.ply ? line.frames[index + 1].move : null,
            ),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (int n = 1; n <= line.ply; n++)
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: n == index ? c.tint : c.paper,
                      foregroundColor: n == index ? c.accent : c.ink,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      minimumSize: const Size(40, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => jump(n),
                    child: Text(line.moveLabel(n)),
                  ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: '推演起点',
                  onPressed: index == 0 ? null : () => jump(0),
                  icon: const Icon(Icons.first_page),
                ),
                IconButton(
                  tooltip: '推演上一手',
                  onPressed: index == 0 ? null : () => jump(index - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton.filled(
                  tooltip: '推演下一手',
                  onPressed: index == line.ply ? null : () => jump(index + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
                IconButton(
                  tooltip: '推演终点',
                  onPressed: index == line.ply ? null : () => jump(line.ply),
                  icon: const Icon(Icons.last_page),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Chart extends CustomPainter {
  _Chart(this.values, this.cursor, this.errors, this.c);
  final ColorScheme c;
  final List<double?> values;
  final int cursor;
  final List<int> errors;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(9)),
      Paint()..color = c.paper,
    );
    final pen = Paint()
      ..strokeWidth = 1.5
      ..color = c.line;
    final h = size.height;
    for (final fraction in [.25, .5, .75]) {
      pen
        ..strokeWidth = 1
        ..color = c.line.withValues(alpha: fraction == .5 ? 1 : .52);
      canvas.drawLine(
        Offset(0, h * fraction),
        Offset(size.width, h * fraction),
        pen,
      );
    }
    double x(int i) => 4 + (size.width - 8) * i / max(1, values.length - 1);
    Offset point(int i) => Offset(x(i), 5 + (h - 10) * (1 - values[i]! / 100));
    pen
      ..color = c.accent
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    final shade = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          c.accent.withValues(alpha: .32),
          c.accent.withValues(alpha: .025),
        ],
      ).createShader(Offset.zero & size);
    for (int i = 1; i < values.length; i++) {
      if (values[i - 1] != null && values[i] != null) {
        final a = point(i - 1), b = point(i);
        canvas.drawPath(
          Path()
            ..moveTo(a.dx, h)
            ..lineTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy)
            ..lineTo(b.dx, h)
            ..close(),
          shade,
        );
        canvas.drawLine(a, b, pen);
      }
    }
    for (final i in errors) {
      canvas.drawCircle(point(i), 2.8, Paint()..color = c.red);
    }
    canvas.drawLine(
      Offset(x(cursor), 0),
      Offset(x(cursor), h),
      pen
        ..color = c.ink
        ..strokeWidth = 1,
    );
    if (values[cursor] != null) {
      canvas.drawCircle(point(cursor), 5, Paint()..color = c.ink);
      canvas.drawCircle(point(cursor), 2.6, Paint()..color = c.paper);
    }
  }

  @override
  bool shouldRepaint(_Chart old) => true;
}
