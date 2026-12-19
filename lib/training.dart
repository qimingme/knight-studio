import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'library.dart';
import 'model.dart';
import 'tactics.dart';
import 'ui.dart';

// Original training positions and solution data dedicated to CC0 1.0.
const puzzles = [
  ('底线突破', '6k1/5ppp/8/8/8/8/5PPP/4R1K1 w - - 0 1', 'e1e8'),
  ('闷杀', '6rk/6pp/8/4N3/8/8/8/6K1 w - - 0 1', 'e5f7'),
  ('反击底线', '2k1r3/1pp5/8/8/8/8/5PPP/6K1 b - - 0 1', 'e8e1'),
  ('王后协作', '7k/8/5K2/8/8/8/6Q1/8 w - - 0 1', 'g2g7'),
  ('双车接力', 'k7/3R4/8/8/8/7R/8/4K3 w - - 0 1', 'h3h8'),
  ('兵的蜕变', 'k7/p1K1P3/8/8/8/8/8/8 w - - 0 1', 'e7e8q'),
];

const combinations = [
  ('引离守卫', 'r5k1/5ppp/8/8/8/8/4Q3/4R1K1 w - - 0 1', 'e2e8'),
  ('升变制胜', '8/8/8/8/8/5k2/5p2/7K b - - 0 1', 'f2f1q'),
  ('弃后闷杀', '5r1k/6pp/4Q2N/8/8/8/8/6K1 w - - 0 1', 'e6g8'),
  ('单车封王', '8/8/8/8/1r6/5k2/8/7K b - - 0 1', 'f3f2'),
  ('攻破兵墙', 'k7/1p6/8/8/8/8/5Q2/KR6 w - - 0 1', 'f2g2'),
  ('车马合击', '6k1/8/8/4q3/r7/8/4nPPP/5R1K b - - 0 1', 'e5h2'),
];

const _lessons = {
  '底线突破': '黑王前面的三个兵封住了退路，白车沿空线直入底线。',
  '闷杀': '黑王被自己的车和兵围住，马的将军无法用垫子化解。',
  '反击底线': '白王被兵墙挡住，黑车进入第一横线就能结束对局。',
  '王后协作': '白王保护紧贴黑王的后，黑王既不能吃后，也没有逃格。',
  '双车接力': '一辆车切断退路，另一辆车从边线将军。',
  '兵的蜕变': '升变为后或车都能控制底线，白王负责封住 b7 和 b8。',
  '引离守卫': '白后迫使黑车离开 a8，白车随后沿 e 线吃回并将死。',
  '升变制胜': '升后带将，迫使白王走到 h2，黑王保护 g2 上的后。',
  '弃后闷杀': '马保护 g8，迫使黑车吃后。黑王被自己的子力困住，马再到 f7 将死。',
  '单车封王': '黑王先封住一个逃格，迫使白王沿边线移动，再由车将死。',
  '攻破兵墙': '先限制黑王的活动范围，再用白车保护的后吃掉 b7 兵。',
  '车马合击': '弃后把白王引到 h2。马封住 g1 和 g3，白兵占住 g2，黑车从 h 线将死。',
};

class Training extends StatefulWidget {
  const Training(
    this.library,
    this.openReview, {
    this.focus,
    required this.phone,
    super.key,
  });
  final bool phone;
  final Exercise? focus;
  final void Function(Game, int) openReview;
  final Library library;
  @override
  State<Training> createState() => _TrainingState();
}

class _TrainingState extends State<Training> {
  int tab = 0;
  Side student = Side.white;
  String progressKey(String name) =>
      !tactics && student == Side.black ? '黑 · $name' : name;
  bool get tactics => tab == 0;
  bool done = false, twoMoves = false, assisted = false;
  Side puzzleSide = Side.white;
  Timer? replyTimer;
  bool get waiting => replyTimer != null;

  @override
  void dispose() {
    replyTimer?.cancel();
    super.dispose();
  }

  List<(String, String, String)> get positions =>
      twoMoves ? combinations : puzzles;
  int index = 0, step = 0;
  String feedback = '';
  late Position pos;
  NormalMove? arrow, last;
  List<String> get route => openings[index].$2.split(' ');
  String get name => tactics ? positions[index].$1 : openings[index].$1;
  NormalMove get solution => tactics
      ? (step == 0 ? NormalMove.fromUci(positions[index].$3) : mateInOne(pos)!)
      : standardMove(pos, pos.parseSan(route[step])!);
  void reset(int i) {
    replyTimer?.cancel();
    replyTimer = null;
    index = i;
    step = 0;
    feedback = '';
    arrow = null;
    done = false;
    assisted = false;
    last = null;
    pos = tactics
        ? Chess.fromSetup(Setup.parseFen(positions[index].$2))
        : Chess.initial;
    puzzleSide = pos.turn;
    if (tab == 1 && student == Side.black) {
      last = solution;
      pos = pos.play(last!);
      step++;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.focus != null) tab = 2;
    reset(0);
  }

  void complete() {
    done = true;
    widget.library.solved.add(progressKey(name));
    widget.library.savePreferences();
  }

  // Show the player's move before the automatic reply, including when
  // that reply captures the piece the player just moved.
  void respond(NormalMove reply) {
    replyTimer = Timer(
      const Duration(milliseconds: 460),
      () => setState(() {
        replyTimer = null;
        if (tactics) feedback = '对方走了 ${notation(pos, reply)}，找出最后一击。';
        pos = pos.play(reply);
        last = reply;
        step++;
        if (!tactics && step == route.length) complete();
      }),
    );
  }

  void attempt(Move input) => setState(() {
    final move = standardMove(pos, input);
    final next = pos.play(move);
    arrow = null;
    if (tactics && !next.isCheckmate) {
      if (!twoMoves || step > 0) {
        feedback = '还没有将死，再试一次';
        return;
      }
      final response = defense(next);
      if (response == null) {
        feedback = '这一步会逼和，再找一条路线。';
        return;
      }
      if (!response.forced) {
        feedback = '对方可走 ${notation(next, response.reply)}，下一步无法将死。';
        return;
      }
      pos = next;
      last = move;
      step = 1;
      feedback = '';
      respond(response.reply);
      return;
    }
    if (!tactics && move != solution) {
      feedback = '偏离本次路线，试试 ${route[step]}';
      assisted = true;
      return;
    }
    pos = next;
    last = move;
    step++;
    feedback = '';
    if (!tactics && step < route.length) {
      respond(solution);
    } else {
      complete();
    }
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget tabs() => multiChoice(
      ['战术题', '开局练习', '错题本'],
      tab,
      (v) => setState(() {
        tab = v;
        reset(0);
      }),
    );
    if (tab == 2) {
      return _Corrections(
        widget.library,
        tabs(),
        widget.openReview,
        widget.focus,
        widget.phone,
      );
    }
    final names = tactics
        ? positions.map((p) => p.$1).toList()
        : openings.map((o) => o.$1).toList();
    final compact = widget.phone || MediaQuery.sizeOf(context).width < 830;
    final progress =
        '已完成  ${names.map(progressKey).where(widget.library.solved.contains).length} / ${names.length}';
    Widget choices(ValueChanged<int> select) => LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth < 330 ? 2 : 3;
        final width = (box.maxWidth - (columns - 1) * 7) / columns;
        return Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final (i, label) in names.indexed)
              SizedBox(
                width: width,
                child: choiceTile(
                  i == index,
                  SizedBox(
                    height: 40,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 4,
                        children: [
                          if (widget.library.solved.contains(
                            progressKey(label),
                          ))
                            Icon(
                              Icons.check_circle_rounded,
                              size: 14,
                              color: c.success,
                            ),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                style: c.smallStyle.copyWith(
                                  color: i == index ? c.accent : c.ink,
                                  fontWeight: i == index
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  () => select(i),
                ),
              ),
          ],
        );
      },
    );
    Future<void> pick() async {
      final selection = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheet) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              sectionTitle(
                tactics ? '选择战术题' : '选择开局',
                trailing: Text(progress, style: c.smallStyle),
              ),
              choices((i) => Navigator.pop(sheet, i)),
            ],
          ),
        ),
      );
      if (mounted && selection != null) setState(() => reset(selection));
    }

    final nextButton = action(
      '下一题',
      Icons.arrow_forward_rounded,
      () => setState(() => reset((index + 1) % names.length)),
      primary: true,
    );
    Widget board(double size) => PlayBoard(
      size: size,
      pos: pos,
      settings: widget.library.settings,
      side: tactics ? puzzleSide : student,
      arrow: arrow,
      last: last,
      onMove: done || waiting ? null : attempt,
    );
    final actions = Row(
      spacing: compact ? 6 : 10,
      children: [
        Expanded(
          child: action(
            '重试',
            Icons.refresh,
            () => setState(() => reset(index)),
          ),
        ),
        Expanded(
          child: action(
            '提示',
            Icons.lightbulb_outline,
            done || waiting
                ? null
                : () => setState(() {
                    assisted = true;
                    arrow = solution;
                    feedback = '建议走 ${notation(pos, solution)}';
                  }),
          ),
        ),
        if (compact) Expanded(flex: 1, child: nextButton),
      ],
    );
    final type = tactics
        ? multiChoice(
            ['一步将死', '两步将死'],
            twoMoves ? 1 : 0,
            (v) => setState(() {
              twoMoves = v == 1;
              reset(0);
            }),
          )
        : multiChoice(
            ['执白', '执黑'],
            student.index,
            (v) => setState(() {
              student = Side.values[v];
              reset(index);
            }),
          );
    final status = waiting
        ? '对方应手中…'
        : done
        ? '${assisted ? '跟练完成' : '独立完成'} · $name'
        : tactics
        ? '${sideName(pos.turn)}走 · ${twoMoves && step == 0 ? '两步将死' : '一步将死'}'
        : '${sideName(student)} · $name';
    if (widget.phone) {
      return _PhoneTraining(
        board: board,
        tabs: tabs(),
        actions: actions,
        details: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(flex: 3, child: type),
                Expanded(
                  flex: 2,
                  child: TextButton(
                    onPressed: pick,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.expand_more_rounded, size: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Icon(
                  done ? Icons.check_circle_rounded : Icons.flag_outlined,
                  size: 19,
                  color: c.accent,
                ),
                Expanded(
                  child: Text(
                    feedback.isEmpty ? status : feedback,
                    style: c.labelStyle,
                  ),
                ),
                Text('${index + 1} / ${names.length}', style: c.smallStyle),
              ],
            ),
            if (done && tactics) Text(_lessons[name]!, style: c.smallStyle),
            if (!tactics && step > 0)
              Text(route.take(step).join('   '), style: c.smallStyle),
          ],
        ),
      );
    }
    return SplitView(
      board: board,
      panel: pane(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tabs(),
            const SizedBox(height: 12),
            type,
            SizedBox(height: compact ? 6 : 18),
            if (compact)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: pick,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 8,
                  ),
                  child: Row(
                    spacing: 8,
                    children: [
                      Icon(Icons.grid_view_rounded, size: 18, color: c.accent),
                      Expanded(
                        child: Text(
                          name,
                          style: c.labelStyle,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(progress, style: c.smallStyle),
                      const Icon(Icons.expand_more_rounded, size: 20),
                    ],
                  ),
                ),
              )
            else
              choices((i) => setState(() => reset(i))),
            SizedBox(height: compact ? 6 : 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: done ? c.tint : c.paper,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 9,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Icon(
                        done ? Icons.check_circle_rounded : Icons.flag_outlined,
                        size: 19,
                        color: c.accent,
                      ),
                      Expanded(child: Text(status, style: c.labelStyle)),
                      Text(
                        '${index + 1} / ${names.length}',
                        style: c.smallStyle,
                      ),
                    ],
                  ),
                  if (done && tactics)
                    Text(
                      _lessons[name]!,
                      style: c.smallStyle.copyWith(height: 1.55),
                    ),
                  if (!tactics || twoMoves)
                    LinearProgressIndicator(
                      value: done
                          ? 1
                          : tactics
                          ? (step == 0 ? 0 : .5)
                          : step / route.length,
                      borderRadius: BorderRadius.circular(8),
                      backgroundColor: c.line,
                    ),
                ],
              ),
            ),
            if (!tactics)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  step == 0 ? '走出第一步，黑方会自动应手' : route.take(step).join('   '),
                  style: c.smallStyle,
                ),
              ),
            if (feedback.isNotEmpty)
              Text(
                feedback,
                style: TextStyle(color: arrow == null ? c.gold : c.accent),
              ),
            SizedBox(height: compact ? 10 : 16),
            actions,
            if (!compact) ...[const SizedBox(height: 12), nextButton],
          ],
        ),
        padding: compact ? 14 : 22,
        header: compact
            ? null
            : PanelCover(
                '专项训练',
                detail: Text(
                  progress,
                  style: c.smallStyle.copyWith(
                    color: c.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
      ),
    );
  }
}

class _PhoneTraining extends StatelessWidget {
  const _PhoneTraining({
    required this.board,
    required this.tabs,
    required this.details,
    required this.actions,
  });
  final Widget Function(double) board;
  final Widget tabs, details, actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final landscape = box.maxWidth >= 500 && box.maxWidth > box.maxHeight;
      final size = landscape
          ? min(box.maxHeight - 12, box.maxWidth - 312)
          : min(box.maxWidth - 8, max(96.0, box.maxHeight - 222));
      final panel = Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: tabs,
          ),
          if (!landscape) board(size),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: details,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: actions,
          ),
        ],
      );
      if (!landscape) return panel;
      return Row(
        children: [
          const SizedBox(width: 6),
          board(size),
          Expanded(child: panel),
        ],
      );
    },
  );
}

class _Corrections extends StatefulWidget {
  const _Corrections(
    this.library,
    this.tabs,
    this.openReview,
    this.focus,
    this.phone,
  );
  final bool phone;
  final Exercise? focus;
  final Library library;
  final Widget tabs;
  final void Function(Game, int) openReview;
  @override
  State<_Corrections> createState() => _CorrectionsState();
}

class _CorrectionsState extends State<_Corrections> {
  late final items = widget.library.exercises;
  int index = 0;
  bool revealed = false;
  NormalMove? answer;
  bool get solved => answer != null;
  String feedback = '';
  @override
  void initState() {
    super.initState();
    final target = items.indexWhere((item) => item == widget.focus);
    if (target >= 0) {
      index = target;
      return;
    }
    final next = items.indexWhere(
      (item) => !item.game.mastered.contains(item.ply),
    );
    if (next != -1) index = next;
  }

  void show(int i) => setState(() {
    index = i;
    revealed = false;
    answer = null;
    feedback = '';
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final library = widget.library;
    final compact = widget.phone || MediaQuery.sizeOf(context).width < 830;
    if (items.isEmpty) {
      final content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          widget.tabs,
          Icon(Icons.task_alt_rounded, color: c.accent, size: 54),
          Text('暂无待订正的着法', textAlign: TextAlign.center, style: c.labelStyle),
          Text('完成对练并分析后，胜率损失达到 10 个百分点的失误会出现在这里。', style: c.smallStyle),
        ],
      );
      if (widget.phone) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: content,
        );
      }
      return SplitView(
        board: (size) => PlayBoard(
          pos: Chess.initial,
          size: size,
          side: Side.white,
          settings: library.settings,
        ),
        panel: pane(
          content,
          header: compact
              ? null
              : PanelCover('专项训练', detail: Text('错题本', style: c.smallStyle)),
        ),
      );
    }
    final entry = items[index], g = entry.game, i = entry.ply;
    final before = g.frames[i - 1], pos = before.pos;
    final best = NormalMove.fromUci(before.score!.best!);
    final mastered = items
        .where((item) => item.game.mastered.contains(item.ply))
        .length;
    void attempt(Move input) {
      final move = standardMove(pos, input);
      if (move != best && !pos.play(move).isCheckmate) {
        setState(() => feedback = '${notation(pos, move)} 和引擎首选不同，再试一次。');
        return;
      }
      if (!revealed) {
        g.mastered.add(i);
        library.save(g);
      }
      setState(() {
        answer = move;
        feedback = revealed ? '已跟练，重试可独立订正。' : '独立订正成功';
      });
    }

    Widget board(double size) => PlayBoard(
      key: ValueKey(index),
      pos: solved ? pos.play(answer!) : pos,
      size: size,
      settings: library.settings,
      side: pos.turn,
      arrow: revealed && !solved ? best : null,
      last: answer ?? before.move,
      onMove: solved ? null : attempt,
    );
    final actions = Row(
      spacing: 8,
      children: [
        Expanded(child: action('重试', Icons.replay, () => show(index))),
        Expanded(
          child: action(
            '看答案',
            Icons.lightbulb_outline,
            solved || revealed
                ? null
                : () => setState(() {
                    revealed = true;
                    feedback = '';
                  }),
          ),
        ),
      ],
    );
    final navigation = Row(
      children: [
        IconButton(
          tooltip: '上一题',
          onPressed: index == 0 ? null : () => show(index - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        Text('${index + 1} / ${items.length}', style: c.smallStyle),
        IconButton(
          tooltip: '下一题',
          onPressed: index == items.length - 1 ? null : () => show(index + 1),
          icon: const Icon(Icons.chevron_right),
        ),
        const Spacer(),
        TextButton(
          onPressed: () => widget.openReview(g, i),
          child: const Text('回看原局'),
        ),
      ],
    );
    final details = <Widget>[
      if (compact)
        Text('已订正  $mastered / ${items.length}', style: c.smallStyle),
      LinearProgressIndicator(
        value: mastered / items.length,
        backgroundColor: c.line,
        borderRadius: BorderRadius.circular(10),
      ),
      Row(
        children: [
          Expanded(
            child: Text(
              '${dateLabel(g.created)} · ${number(pos)} ${sideName(pos.turn)}走',
              style: c.labelStyle,
            ),
          ),
          if (g.mastered.contains(i)) Icon(Icons.check_circle, color: c.accent),
        ],
      ),
      Text(
        '实战走了 ${g.frames[i].san}，损失 ${g.loss(i)!.toStringAsFixed(1)} 个百分点。请在棋盘上找出更好的走法。',
        style: c.smallStyle,
      ),
      if (revealed || solved)
        Text('引擎首选  ${notation(pos, best)}', style: c.labelStyle),
      if (feedback.isNotEmpty)
        Text(feedback, style: TextStyle(color: solved ? c.accent : c.gold)),
    ];
    if (widget.phone) {
      return _PhoneTraining(
        board: board,
        tabs: widget.tabs,
        actions: actions,
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [...details, navigation],
        ),
      );
    }
    return SplitView(
      board: board,
      panel: pane(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: compact ? 10 : 16,
          children: [widget.tabs, ...details, actions, navigation],
        ),
        padding: compact ? 14 : 22,
        header: compact
            ? null
            : PanelCover(
                '专项训练',
                detail: Text(
                  '已订正  $mastered / ${items.length}',
                  style: c.smallStyle.copyWith(
                    color: c.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
      ),
    );
  }
}
