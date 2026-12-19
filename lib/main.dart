import 'dart:convert';
import 'dart:ui' show AppExitResponse;

import 'package:dartchess/dartchess.dart' show PieceKind;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'archive.dart';
import 'engine.dart';
import 'library.dart';
import 'model.dart';
import 'ornament.dart';
import 'play.dart';
import 'session.dart';
import 'training.dart';
import 'ui.dart';
import 'updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Stockfish 18',
    ], await rootBundle.loadString('assets/Stockfish-GPL.txt'));
  });
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Cormorant Garamond',
    ], await rootBundle.loadString('assets/CormorantGaramond-OFL.txt'));
  });
  final library = await Library.open();
  runApp(
    Studio(
      Session(
        library,
        PracticeEngine(Stockfish(), () => library.settings.cloud),
      ),
      version: await appVersion(),
    ),
  );
}

class Studio extends StatefulWidget {
  const Studio(this.session, {required this.version, super.key});
  final Session session;
  final String version;
  @override
  State<Studio> createState() => _StudioState();
}

class _StudioState extends State<Studio> {
  void toggleTheme() {
    final s = widget.session;
    setState(() => s.prefs.dark = !s.prefs.dark);
    s.preferencesChanged();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Knight Studio',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: studioTheme(false),
    darkTheme: studioTheme(true),
    themeMode: widget.session.prefs.dark ? ThemeMode.dark : ThemeMode.light,
    home: Shell(widget.session, toggleTheme, widget.version),
  );
}

class Shell extends StatefulWidget {
  const Shell(this.session, this.toggleTheme, this.version, {super.key});
  final String version;
  final VoidCallback toggleTheme;
  final Session session;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  Session get s => widget.session;
  bool get inGame => page == 0 && s.current != null;
  late final updates = UpdateChecker(s.library, widget.version);
  int page = 0;
  Exercise? focusExercise;

  void practice(Exercise exercise) {
    focusExercise = exercise;
    go(1);
  }

  void review(Game game, int index) {
    open(game);
    s.jump(index);
  }

  static const labels = ['对弈', '训练', '棋谱', '统计'];
  static const icons = [
    Icons.grid_view_outlined,
    Icons.track_changes_rounded,
    Icons.auto_stories_outlined,
    Icons.bar_chart_rounded,
  ];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    updates.check(automatic: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    updates.dispose();
    s.dispose();
    super.dispose();
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    s.pause();
    return AppExitResponse.exit;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      s.pause();
    }
  }

  void go(int target) {
    if (page == target) return;
    if (page == 0) s.leave();
    if (target != 1) focusExercise = null;
    setState(() => page = target);
  }

  void open(Game game) {
    focusExercise = null;
    setState(() => page = 0);
    s.open(game);
  }

  Future<void> savePgn() async {
    final game = s.game;
    s.pause();
    try {
      final uri = await FilePicker.saveFile(
        fileName: 'Knight-${game.id}.pgn',
        dialogTitle: '导出棋谱',
        bytes: utf8.encode(exportPgn(game)),
      );
      if (mounted && uri != null) toast(context, '棋谱已导出');
    } catch (e) {
      if (mounted) toast(context, '导出失败 · $e');
    }
  }

  Future<void> loadPgn() async {
    final choice = await showDialog<({Game? game, bool simplified})>(
      context: context,
      builder: (_) => _ImportDialog(s.prefs),
    );
    if (choice == null || !mounted) return;
    if (choice.game == null) {
      await _openFile();
      return;
    }
    _import(choice.game!, choice.simplified);
  }

  void _import(Game game, bool simplified) {
    open(game);
    if (simplified) toast(context, '已导入主线，已跳过注释和变例');
  }

  Future<void> _openFile() async {
    try {
      final files = await FilePicker.pickFiles(dialogTitle: '选择单局 PGN 棋谱');
      if (files.isEmpty) return;
      final text = utf8.decode(await files.first.readAsBytes());
      if (mounted) _import(importPgn(text), text.contains(RegExp(r'[({;]')));
    } on FormatException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, '无法导入棋谱 · $e');
    }
  }

  Future<void> settings() async {
    s.pause();
    final p = s.prefs;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, dialog) {
          void edit(VoidCallback fn) {
            dialog(fn);
            s.preferencesChanged();
          }

          final c = Theme.of(context).colorScheme;
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 18,
            ),
            contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
            title: const Text('偏好设置'),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    sectionTitle('棋盘配色', icon: Icons.palette_outlined),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (i, board) in boards.indexed)
                          SizedBox(
                            width: 72,
                            child: choiceTile(
                              i == p.palette,
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                ),
                                child: Column(
                                  spacing: 7,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(5),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (int row = 0; row < 2; row++)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                for (
                                                  int col = 0;
                                                  col < 4;
                                                  col++
                                                )
                                                  ColoredBox(
                                                    color: (row + col).isEven
                                                        ? board.lightSquare
                                                        : board.darkSquare,
                                                    child:
                                                        const SizedBox.square(
                                                          dimension: 12,
                                                        ),
                                                  ),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ),
                                    Text(boardNames[i], style: c.smallStyle),
                                  ],
                                ),
                              ),
                              () => edit(() => p.palette = i),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    sectionTitle('棋子样式', icon: Icons.grid_view_outlined),
                    const SizedBox(height: 10),
                    Row(
                      spacing: 8,
                      children: [
                        for (int i = 0; i < pieceSets.length; i++)
                          Expanded(
                            child: choiceTile(
                              i == p.pieceSet,
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  spacing: 4,
                                  children: [
                                    Image(
                                      image:
                                          pieceSets[i][PieceKind.whiteKnight]!,
                                      width: 36,
                                      height: 36,
                                    ),
                                    Text(
                                      ['经典', '简约', '立体'][i],
                                      style: c.smallStyle,
                                    ),
                                  ],
                                ),
                              ),
                              () => edit(() => p.pieceSet = i),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('显示棋盘坐标'),
                      value: p.coords,
                      onChanged: (v) => edit(() => p.coords = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('显示参考胜率'),
                      value: p.bar,
                      onChanged: (v) => edit(() => p.bar = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('优先使用云端分析'),
                      subtitle: const Text(
                        '开启后向 Lichess 发送局面用于提示和评估。超时或未收录时自动使用本地引擎。',
                      ),
                      value: p.cloud,
                      onChanged: (v) => edit(() => p.cloud = v),
                    ),
                    const Divider(),
                    _UpdatePanel(updates),
                    const SizedBox(height: 8),
                    SelectableText(
                      '引擎源码与 GPLv3 许可\nhttps://github.com/official-stockfish/Stockfish/releases/tag/sf_18',
                      style: c.smallStyle,
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: 'Knight Studio',
                        applicationVersion: widget.version,
                      ),
                      child: const Text('开源许可'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('完成'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget nav(int i, {double? width}) {
    final small = width == null;
    final c = Theme.of(context).colorScheme;
    final selected = page == i;
    final color = selected ? c.accent : c.muted;
    final elements = [
      Icon(icons[i], size: small ? 21 : 19, color: color),
      Text(
        labels[i],
        style: TextStyle(
          fontSize: small ? 12 : 15,
          letterSpacing: 1,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: color,
        ),
      ),
    ];
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => go(i),
          child: SizedBox(
            height: small ? 60 : double.infinity,
            width: width,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (selected)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: small
                              ? Alignment.topCenter
                              : Alignment.bottomCenter,
                          end: small
                              ? Alignment.bottomCenter
                              : Alignment.topCenter,
                          colors: [
                            c.accent.withValues(alpha: .1),
                            c.accent.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (small)
                  Column(
                    spacing: 3,
                    mainAxisSize: MainAxisSize.min,
                    children: elements,
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 9,
                      children: elements,
                    ),
                  ),
                Align(
                  alignment: small
                      ? Alignment.topCenter
                      : Alignment.bottomCenter,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 2,
                    width: selected ? (small ? 38 : 65) : 0,
                    color: c.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget header(
    ColorScheme c,
    bool wide,
    double width, {
    required bool compact,
  }) {
    final tabWidth = width < 830
        ? 72.0
        : width > 1000
        ? 105.0
        : 91.0;
    return Container(
      height: compact
          ? 50
          : inGame
          ? (wide && width >= 830 ? 56 : 50)
          : (wide ? 70 : 54),
      padding: EdgeInsets.symmetric(
        horizontal: wide
            ? width >= 1080
                  ? 34
                  : 18
            : 12,
      ),
      decoration: BoxDecoration(
        color: c.chrome,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                CustomPaint(
                  size: Size.square(wide && !inGame ? 41 : 34),
                  painter: KnightMark(c.accent),
                ),
                if (!wide || width >= 680) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Knight Studio',
                        style: TextStyle(
                          fontFamily: 'Cormorant Garamond',
                          fontVariations: const [FontVariation('wght', 700)],
                          fontSize: wide ? 29 : 24,
                          letterSpacing: .3,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (wide)
            for (int i = 0; i < 4; i++) nav(i, width: tabWidth),
          Expanded(
            flex: wide ? 1 : 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (wide && width >= 952) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: s.prefs.cloud ? c.accent : c.success,
                      boxShadow: [
                        BoxShadow(
                          color: (s.prefs.cloud ? c.accent : c.success)
                              .withValues(alpha: .14),
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 11),
                  Text(s.prefs.cloud ? '云端优先' : '本地引擎', style: c.smallStyle),
                  const SizedBox(width: 18),
                  SizedBox(
                    height: 21,
                    child: VerticalDivider(color: c.line, width: 1),
                  ),
                  const SizedBox(width: 10),
                ],
                IconButton(
                  onPressed: widget.toggleTheme,
                  tooltip: c.night ? '切换浅色' : '切换深色',
                  icon: Icon(
                    c.night
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    color: c.muted,
                    size: 21,
                  ),
                ),
                IconButton(
                  onPressed: settings,
                  tooltip: '偏好设置',
                  icon: ListenableBuilder(
                    listenable: updates,
                    builder: (_, child) => Badge(
                      isLabelVisible: updates.available,
                      backgroundColor: c.accent,
                      child: child,
                    ),
                    child: Icon(Icons.tune_rounded, color: c.muted, size: 22),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (ctx, _) {
      final c = Theme.of(ctx).colorScheme;
      final size = MediaQuery.sizeOf(ctx);
      final padding = MediaQuery.paddingOf(ctx);
      final usableWidth = size.width - padding.horizontal;
      final usableHeight = size.height - padding.vertical;
      final phone =
          usableWidth < 600 || (usableHeight < 540 && usableWidth < 960);
      final phoneGame = inGame && phone;
      final searching =
          phone && page == 2 && MediaQuery.viewInsetsOf(ctx).bottom > 0;
      final compactHeader =
          phone && usableWidth >= 520 && usableWidth > usableHeight;
      final wide = compactHeader || usableWidth >= (inGame ? 600 : 830);
      final trainingTabs = phone && page == 1 && !wide;
      final tabs = wide || phoneGame || searching
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: c.chrome,
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [for (int i = 0; i < 4; i++) Expanded(child: nav(i))],
              ),
            );
      final error = s.library.error;
      return PopScope(
        canPop: page == 0 && s.current == null,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            if (page == 0) {
              s.leave();
            } else {
              go(0);
            }
          }
        },
        child: Scaffold(
          resizeToAvoidBottomInset: !phoneGame,
          body: SafeArea(
            child: Column(
              children: [
                if (!phoneGame && !trainingTabs && !searching)
                  header(c, wide, usableWidth, compact: compactHeader),
                if (error != null)
                  MaterialBanner(
                    content: Text(error),
                    actions: [
                      TextButton(
                        onPressed: () => setState(() => s.library.error = null),
                        child: Text('知道了'),
                      ),
                    ],
                  ),
                Expanded(
                  key: const ValueKey('workspace'),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-.48, -.12),
                        radius: 1.3,
                        colors: [
                          c.night
                              ? const Color(0xff1d293d)
                              : const Color(0xffe9edf0),
                          Theme.of(ctx).scaffoldBackgroundColor,
                        ],
                      ),
                    ),
                    child: switch (page) {
                      0 => Play(
                        s,
                        phone: phone,
                        preferences: settings,
                        toggleTheme: widget.toggleTheme,
                        navigate: go,
                        savePgn: savePgn,
                        loadPgn: loadPgn,
                        practice: practice,
                      ),
                      1 => Training(
                        s.library,
                        review,
                        focus: focusExercise,
                        phone: phone,
                      ),
                      2 => Archive(s, loadPgn, open, searching: searching),
                      _ => Statistics(s, review, practice),
                    },
                  ),
                ),
                ?tabs,
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _UpdatePanel extends StatelessWidget {
  const _UpdatePanel(this.updates);
  final UpdateChecker updates;

  Future<void> openRelease(BuildContext context) async {
    final url = Uri.parse('$releasesUrl/tag/v${updates.latest}');
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } on Exception {
      // Provide a copyable URL on devices without a browser.
    }
    if (!context.mounted) return;
    await Clipboard.setData(ClipboardData(text: url.toString()));
    if (context.mounted) toast(context, '无法打开浏览器，已复制发布页链接');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final c = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.paper,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: updates.available ? c.accent : c.line),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    'Knight Studio  ${updates.current}   ·   Stockfish 18',
                    style: c.labelStyle,
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      updates.message,
                      style: c.smallStyle.copyWith(
                        color: updates.failed
                            ? c.red
                            : updates.available
                            ? c.accent
                            : c.muted,
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (updates.available)
                        FilledButton.icon(
                          onPressed: () => openRelease(context),
                          icon: const Icon(Icons.open_in_new_rounded, size: 17),
                          label: const Text('查看并下载'),
                        ),
                      TextButton.icon(
                        onPressed: updates.checking
                            ? null
                            : () => updates.check(),
                        icon: updates.checking
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(updates.failed ? '重新检查' : '检查更新'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('自动检查更新'),
            subtitle: const Text('启动时每天检查一次 GitHub 正式版。发现新版后在设置图标上提示。'),
            value: updates.library.autoCheckUpdates,
            onChanged: updates.setAutomatic,
          ),
        ],
      );
    },
  );
}

class _ImportDialog extends StatefulWidget {
  const _ImportDialog(this.prefs);
  final Settings prefs;
  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final input = TextEditingController();
  bool fen = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void submit() {
    final text = input.text.trim();
    try {
      final game = fen ? practicePosition(text, widget.prefs) : importPgn(text);
      Navigator.pop(context, (
        game: game,
        simplified: !fen && text.contains(RegExp(r'[({;]')),
      ));
    } on FormatException catch (e) {
      setState(() => error = e.message);
    } catch (_) {
      setState(() => error = '请检查输入的棋谱格式。');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    scrollable: true,
    title: const Text('导入棋谱或局面'),
    content: SizedBox(
      width: 450,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          action(
            '打开 PGN 文件',
            Icons.folder_open_outlined,
            () => Navigator.pop(context, (game: null, simplified: false)),
          ),
          multiChoice(['粘贴 PGN', '从 FEN 练习'], fen ? 1 : 0, (i) {
            setState(() {
              fen = i == 1;
              error = null;
            });
          }),
          TextField(
            controller: input,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: fen ? '在这里粘贴 FEN 局面' : '在这里粘贴单局 PGN',
              errorText: error,
              errorMaxLines: 3,
            ),
          ),
          if (fen)
            Text(
              '将由你执轮走方，与${levels[widget.prefs.level]} AI 对练。',
              style: Theme.of(context).colorScheme.smallStyle,
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: submit, child: Text(fen ? '开始练习' : '打开复盘')),
    ],
  );
}
