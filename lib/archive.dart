import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'library.dart';
import 'model.dart';
import 'session.dart';
import 'training.dart' show puzzles, combinations;
import 'ui.dart';

Uint8List _encode(PracticeBackup backup) => backup.encode();

class Archive extends StatefulWidget {
  const Archive(
    this.s,
    this.load,
    this.open, {
    required this.searching,
    super.key,
  });
  final bool searching;
  final Session s;
  final VoidCallback load;
  final ValueChanged<Game> open;
  @override
  State<Archive> createState() => _ArchiveState();
}

class _ArchiveState extends State<Archive> {
  final search = TextEditingController();
  int filter = 0;
  bool newestFirst = true;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<T> _working<T>(String message, Future<T> Function() work) async {
    final navigator = Navigator.of(context);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            spacing: 18,
            children: [
              const CircularProgressIndicator(),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
    navigator.push(route);
    try {
      return await work();
    } finally {
      if (route.isActive) navigator.removeRoute(route);
    }
  }

  Future<void> backup(bool restore) async {
    final lib = widget.s.library;
    try {
      if (!restore) {
        final bytes = await _working(
          '正在整理棋谱和训练进度…',
          () => compute(_encode, PracticeBackup(lib.games, lib.solved)),
        );
        if (!mounted) return;
        final uri = await FilePicker.saveFile(
          fileName: 'Knight-Studio-${dateLabel(DateTime.now())}.json',
          dialogTitle: '导出练习备份',
          bytes: bytes,
        );
        if (uri != null && mounted) {
          toast(context, '已备份 ${lib.games.length} 局棋谱和训练进度');
        }
        return;
      }
      final files = await FilePicker.pickFiles(
        dialogTitle: '选择 Knight Studio 练习备份',
      );
      if (!mounted || files.isEmpty) return;
      final data = await _working(
        '正在检查棋谱和着法…',
        () async =>
            compute(PracticeBackup.decode, await files.first.readAsBytes()),
      );
      if (!mounted) return;
      final incoming = lib.pending(data);
      final added = incoming.games.length;
      final skipped = data.games.length - added;
      final progress = incoming.solved.length;
      if (added == 0 && progress == 0) {
        toast(context, '备份中的棋局和专项训练记录均已存在');
        return;
      }
      if (!await confirm(
            context,
            '合并练习记录？',
            '新增 $added 局棋谱、$progress 项专项训练进度。\n\n同一局棋保留本机版本，跳过 $skipped 局。沿用本机偏好设置。',
            '合并记录',
          ) ||
          !mounted) {
        return;
      }
      try {
        await _working('正在恢复练习记录…', () => lib.merge(incoming));
      } finally {
        if (mounted) {
          setState(() {
            filter = 0;
            search.clear();
          });
        }
      }
      if (mounted) toast(context, '已合并 $added 局棋谱和 $progress 项专项训练进度');
    } on FormatException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) {
        toast(
          context,
          restore ? '恢复中断，请检查文件和可用空间后重试。已写入的棋局会自动跳过。' : '备份失败，请检查可用空间和写入权限',
        );
      }
    }
  }

  Future<void> rename(Game game) async {
    var title = game.title;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('棋谱名称'),
        content: TextFormField(
          initialValue: title,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(hintText: game.mode),
          onChanged: (v) => title = v,
          onFieldSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, title),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    setState(() => game.title = result.trim());
    widget.s.library.save(game);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final library = widget.s.library;
    final query = search.text.trim();
    final wide = MediaQuery.sizeOf(context).width >= 970;
    final records = newestFirst ? library.games : library.games.reversed;
    final games = records
        .where(
          (g) => switch (filter) {
            1 => !g.review,
            2 => g.review,
            3 => g.favorite,
            4 => g.notes.isNotEmpty,
            _ => true,
          },
        )
        .where((g) => query.isEmpty || g.matches(query))
        .toList();
    final searchField = Row(
      spacing: 8,
      children: [
        Expanded(
          child: TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: widget.searching
                  ? IconButton(
                      tooltip: '收起键盘',
                      onPressed: () => FocusScope.of(context).unfocus(),
                      icon: const Icon(Icons.keyboard_hide_outlined),
                    )
                  : const Icon(Icons.search),
              isDense: true,
              hintText: '搜索棋手、开局、着法或笔记',
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空搜索',
                      onPressed: () => setState(search.clear),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
        ),
        IconButton(
          tooltip: newestFirst ? '最新在前' : '最早在前',
          onPressed: () => setState(() => newestFirst = !newestFirst),
          icon: Icon(newestFirst ? Icons.arrow_downward : Icons.arrow_upward),
        ),
      ],
    );
    final filters = multiChoice(
      ['全部', '进行中', '复盘', '收藏', '笔记'],
      filter,
      (i) => setState(() => filter = i),
    );
    final controls = Padding(
      padding: EdgeInsets.fromLTRB(16, wide ? 32 : 10, 16, wide ? 18 : 10),
      child: Column(
        spacing: wide ? 12 : 8,
        children: [
          if (!widget.searching)
            Row(
              key: const ValueKey('archiveHeading'),
              children: [
                if (wide) ...[
                  Icon(Icons.auto_stories_outlined, color: c.accent, size: 26),
                  const SizedBox(width: 12),
                ],
                Text(
                  '我的棋谱',
                  style: c.titleStyle.copyWith(fontSize: wide ? 27 : 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${games.length} 局',
                    maxLines: 1,
                    style: c.smallStyle,
                  ),
                ),
                action('导入', Icons.upload_file_outlined, widget.load),
                PopupMenuButton<bool>(
                  tooltip: '备份与恢复',
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: backup,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: false,
                      child: Row(
                        spacing: 12,
                        children: [
                          Icon(Icons.file_download_outlined),
                          Text('导出练习备份'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: true,
                      child: Row(
                        spacing: 12,
                        children: [Icon(Icons.restore_rounded), Text('从备份恢复')],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          if (MediaQuery.sizeOf(context).width >= 560)
            Row(
              spacing: 24,
              children: [
                Expanded(child: filters),
                Expanded(child: searchField),
              ],
            )
          else ...[
            searchField,
            filters,
          ],
        ],
      ),
    );
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 1120 : 800),
        child: Column(
          children: [
            if (wide) controls,
            Expanded(
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (!wide) SliverToBoxAdapter(child: controls),
                  if (games.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 12,
                          children: [
                            Icon(
                              Icons.auto_stories_outlined,
                              size: 42,
                              color: c.muted,
                            ),
                            Text(
                              library.games.isEmpty
                                  ? '第一局棋会自动保存在这里'
                                  : '没有找到匹配的棋局',
                              style: c.labelStyle,
                            ),
                            if (library.games.isNotEmpty)
                              TextButton(
                                onPressed: () => setState(() {
                                  filter = 0;
                                  search.clear();
                                }),
                                child: const Text('显示全部棋局'),
                              ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      sliver: SliverList.separated(
                        itemCount: wide
                            ? (games.length + 1) ~/ 2
                            : games.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (context, i) => wide
                            ? Row(
                                spacing: 14,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _entry(games[i * 2])),
                                  Expanded(
                                    child: i * 2 + 1 < games.length
                                        ? _entry(games[i * 2 + 1])
                                        : const SizedBox(),
                                  ),
                                ],
                              )
                            : _entry(games[i]),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entry(Game g) {
    final c = Theme.of(context).colorScheme;
    final small = MediaQuery.sizeOf(context).width < 560;
    final prefs = widget.s.prefs;
    final query = search.text.trim().toLowerCase();
    final note =
        g.notes
            .where((i) => g.frames[i].note.toLowerCase().contains(query))
            .firstOrNull ??
        g.notes.firstOrNull;
    final time = g.created.toIso8601String().substring(11, 16);
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.line),
      ),
      color: c.surface,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.open(g),
        onLongPress: () => rename(g),
        child: Padding(
          padding: EdgeInsets.all(small ? 8 : 14),
          child: Row(
            spacing: small ? 10 : 15,
            children: [
              thumbnail(g, prefs, small ? 76 : 108),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Text(
                      g.title.isEmpty && g.openingAt(g.ply) != null
                          ? '${g.openingAt(g.ply)}  ·  ${g.mode}'
                          : g.displayTitle,
                      style: c.labelStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${g.name(Side.white)}  ·  ${g.name(Side.black)}',
                      style: c.smallStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${dateLabel(g.created)} $time   ·   ${g.ply} 手',
                      style: c.smallStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (note != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          widget.open(g);
                          widget.s.jump(note);
                        },
                        icon: const Icon(
                          Icons.sticky_note_2_outlined,
                          size: 16,
                        ),
                        label: Text(
                          '${g.moveLabel(note)}   ${g.frames[note].note}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    Row(
                      spacing: 8,
                      children: [
                        tag(
                          g.resultText,
                          color: g.review ? c.muted : c.success,
                        ),
                        if (!small && g.hintCount > 0)
                          tag(
                            '${g.hintCount}',
                            icon: Icons.lightbulb_outline,
                            color: c.accent,
                          ),
                        if (!small && g.notes.isNotEmpty)
                          tag(
                            '${g.notes.length}',
                            icon: Icons.sticky_note_2_outlined,
                            color: c.success,
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              Flex(
                direction: Axis.vertical,
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: g.favorite ? '取消收藏' : '收藏棋局',
                    onPressed: () => widget.s.favorite(g),
                    icon: Icon(
                      g.favorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: g.favorite ? c.gold : c.muted,
                    ),
                  ),
                  IconButton(
                    tooltip: '重命名',
                    onPressed: () => rename(g),
                    icon: Icon(Icons.edit_outlined, size: 19, color: c.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Statistics extends StatefulWidget {
  const Statistics(this.s, this.review, this.practice, {super.key});
  final void Function(Game, int) review;
  final ValueChanged<Exercise> practice;
  final Session s;
  @override
  State<Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<Statistics> {
  int color = 0, level = 0, period = 0;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final exercises = widget.s.library.exercises;
    final mastered = exercises
        .where((item) => item.game.mastered.contains(item.ply))
        .length;
    final pending = exercises.where((e) => !e.game.mastered.contains(e.ply));
    final cutoff = DateTime.now().subtract(
      Duration(days: [36500, 30, 7][period]),
    );
    final games = widget.s.library.games.where(
      (g) =>
          g.review &&
          !g.imported &&
          g.parent == null &&
          g.options.ai &&
          (color == 0 || g.human.index == color - 1) &&
          (level == 0 || g.options.level == level - 1) &&
          g.created.isAfter(cutoff),
    );
    final total = games.length,
        wins = games.where((g) => g.result == win(g.human)).length;
    final draws = games.where((g) => g.result == draw).length;
    final counts = List.filled(4, 0);
    final recent = games.take(10).toList().reversed;
    final keyMoves = <Exercise>[];
    int moves = 0, assisted = 0;
    for (final g in games) {
      if (g.keyMoves.firstOrNull case final i?) keyMoves.add((game: g, ply: i));
      for (int i = 1; i <= g.ply; i++) {
        final f = g.frames[i - 1];
        if (f.pos.turn != g.human) continue;
        moves++;
        if (f.hints.isNotEmpty) assisted++;
        final loss = g.loss(i);
        if (loss != null) counts[grade(loss)]++;
      }
    }
    keyMoves.sort((a, b) => b.game.loss(b.ply)!.compareTo(a.game.loss(a.ply)!));
    final analyzed = counts.reduce((a, b) => a + b);
    String pct(int a, int b) =>
        b == 0 ? '—' : '${(a * 100 / b).toStringAsFixed(1)}%';
    Widget metric(String label, String value) => Expanded(
      child: Column(
        spacing: 4,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: c.figures.copyWith(fontSize: 24, letterSpacing: -.6),
            ),
          ),
          Text(label, style: c.smallStyle),
        ],
      ),
    );
    final outcomes = [wins, draws, total - wins - draws];
    final colors = [c.success, c.accent, c.red];
    final results = pane(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          sectionTitle('AI 对练', icon: Icons.memory_outlined),
          multiChoice(
            ['全部时间', '近 30 天', '近 7 天'],
            period,
            (i) => setState(() => period = i),
          ),
          multiChoice(
            ['全部颜色', '执白', '执黑'],
            color,
            (i) => setState(() => color = i),
          ),
          multiChoice(
            ['全部', ...levels],
            level,
            (i) => setState(() => level = i),
          ),
          const Divider(),
          LayoutBuilder(
            builder: (context, box) {
              final diameter = box.maxWidth < 330 ? 86.0 : 115.0;
              return Row(
                spacing: box.maxWidth < 330 ? 12 : 22,
                children: [
                  CustomPaint(
                    painter: _ResultsRing(outcomes, colors, c.line),
                    child: SizedBox.square(
                      dimension: diameter,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$total',
                            style: c.figures.copyWith(fontSize: diameter * .23),
                          ),
                          Text(
                            '完成局数',
                            style: c.smallStyle.copyWith(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      spacing: 15,
                      children: [
                        Row(
                          spacing: 6,
                          children: [
                            metric('胜率', pct(wins, total)),
                            metric('提示使用率', pct(assisted, moves)),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final (i, num) in outcomes.indexed)
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    spacing: 5,
                                    children: [
                                      Icon(
                                        Icons.circle,
                                        size: 8,
                                        color: colors[i],
                                      ),
                                      Text(
                                        '$num ${['胜', '和', '负'][i]}',
                                        style: c.smallStyle,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (recent.isNotEmpty) ...[
            const Divider(),
            Row(
              children: [
                Text('最近 ${recent.length} 局', style: c.labelStyle),
                const Spacer(),
                Text('点击赛果复盘', style: c.smallStyle),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final g in recent) _result(g, c)],
            ),
          ],
        ],
      ),
    );
    final quality = pane(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          sectionTitle(
            '着法质量',
            icon: Icons.insights_rounded,
            trailing: Text('已分析 $analyzed / $moves 手', style: c.smallStyle),
          ),
          for (int i = 0; i < 4; i++)
            Row(
              spacing: 12,
              children: [
                SizedBox(width: 62, child: Text(grades[i])),
                Expanded(
                  child: LinearProgressIndicator(
                    minHeight: 9,
                    borderRadius: BorderRadius.circular(9),
                    backgroundColor: c.paper,
                    color: c.gradesColor[i],
                    value: analyzed > 0 ? counts[i] / analyzed : 0,
                  ),
                ),
                SizedBox(
                  width: 60,
                  child: Text(
                    pct(counts[i], analyzed),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          if (total == 0) Text('完成 AI 对练后，可在这里查看自己的着法质量。', style: c.smallStyle),
          if (keyMoves.isNotEmpty) ...[
            const Divider(),
            Text('优先复习 · 每局最大胜率落差', style: c.labelStyle),
            for (final item in keyMoves.take(3)) _moment(item, c),
          ],
        ],
      ),
    );
    final solved = widget.s.library.solved;
    final tactics = [...puzzles, ...combinations];
    Widget progress(String label, int value, int count) => Row(
      spacing: 12,
      children: [
        SizedBox(width: 64, child: Text(label, style: c.smallStyle)),
        Expanded(
          child: LinearProgressIndicator(
            value: count == 0 ? 0 : value / count,
            backgroundColor: c.paper,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        Text('$value / $count', style: c.smallStyle),
      ],
    );
    final training = pane(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: sectionTitle('训练进度', icon: Icons.track_changes_rounded),
              ),
              if (pending.isNotEmpty)
                TextButton.icon(
                  onPressed: () => widget.practice(pending.first),
                  icon: const Icon(Icons.track_changes_rounded, size: 18),
                  label: const Text('订正下一题'),
                ),
            ],
          ),
          progress(
            '战术题',
            tactics.where((t) => solved.contains(t.$1)).length,
            tactics.length,
          ),
          progress(
            '执白开局',
            openings.where((o) => solved.contains(o.$1)).length,
            openings.length,
          ),
          progress(
            '执黑开局',
            openings.where((o) => solved.contains('黑 · ${o.$1}')).length,
            openings.length,
          ),
          progress('独立订正', mastered, exercises.length),
        ],
      ),
    );
    final wide = MediaQuery.sizeOf(context).width >= 890;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 1120 : 740),
        child: ListView(
          padding: EdgeInsets.fromLTRB(18, wide ? 30 : 18, 18, 18),
          children: [
            Row(
              spacing: 12,
              children: [
                if (wide)
                  Icon(Icons.bar_chart_rounded, color: c.accent, size: 29),
                Text(
                  '练习统计',
                  style: c.titleStyle.copyWith(fontSize: wide ? 27 : 22),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (wide)
              Row(
                spacing: 18,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: results),
                  Expanded(
                    child: Column(spacing: 16, children: [quality, training]),
                  ),
                ],
              )
            else ...[
              results,
              const SizedBox(height: 16),
              quality,
              const SizedBox(height: 16),
              training,
            ],
          ],
        ),
      ),
    );
  }

  Widget _result(Game g, ColorScheme c) {
    final (label, color) = g.result == draw
        ? ('和', c.gold)
        : g.result == win(g.human)
        ? ('胜', c.success)
        : ('负', c.red);
    return Tooltip(
      message: '${dateLabel(g.created)} · ${g.displayTitle} · ${g.ply} 手',
      child: Material(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.review(g, g.keyMoves.firstOrNull ?? g.ply),
          child: SizedBox.square(
            dimension: 42,
            child: Center(
              child: Text(label, style: c.labelStyle.copyWith(color: color)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _moment(Exercise item, ColorScheme c) {
    final g = item.game, i = item.ply;
    final loss = g.loss(i)!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: thumbnail(g, widget.s.prefs, 54, at: i - 1),
      onTap: () => widget.review(g, i),
      title: Text(g.moveLabel(i), style: c.labelStyle),
      subtitle: Text(
        '${dateLabel(g.created)}  ·  ${levels[g.options.level]}',
        style: c.smallStyle,
      ),
      trailing: tag(
        '−${loss.toStringAsFixed(1)}',
        color: c.gradesColor[grade(loss)],
      ),
    );
  }
}

class _ResultsRing extends CustomPainter {
  const _ResultsRing(this.counts, this.colors, this.track);
  final List<int> counts;
  final List<Color> colors;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * .08;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = track;
    canvas.drawOval(rect, paint);
    final total = counts.reduce((a, b) => a + b);
    if (total == 0) return;
    var start = -pi / 2;
    for (final (i, count) in counts.indexed) {
      if (count == 0) continue;
      final angle = 2 * pi * count / total;
      final gap = count == total ? 0.0 : min(.055, angle * .15);
      canvas.drawArc(
        rect,
        start + gap / 2,
        angle - gap,
        false,
        paint..color = colors[i],
      );
      start += angle;
    }
  }

  @override
  bool shouldRepaint(_ResultsRing old) =>
      old.track != track || !listEquals(old.counts, counts);
}
