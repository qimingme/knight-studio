import 'dart:math';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'ornament.dart';

const _fallback = ['Microsoft YaHei UI', 'PingFang SC', 'Noto Sans CJK SC'];

extension StudioColors on ColorScheme {
  bool get night => brightness == Brightness.dark;
  Color get ink => onSurface;
  Color get muted => onSurfaceVariant;
  Color get accent => primary;
  Color get tint => primaryContainer;
  Color get line => outlineVariant;
  Color get paper => surfaceContainerLow;
  Color get gold => night ? const Color(0xffffc36b) : const Color(0xff985b09);
  Color get red => error;
  Color get success =>
      night ? const Color(0xff76d8b8) : const Color(0xff08785f);
  Color get raised => surfaceContainerHigh;
  Color get chrome => surfaceContainerLowest;
  List<Color> get gradesColor => [
    success,
    gold,
    night ? const Color(0xffff935c) : const Color(0xffb74711),
    red,
  ];
  TextStyle get titleStyle => TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.w700,
    letterSpacing: .6,
    color: ink,
  );
  TextStyle get labelStyle => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: .3,
    color: ink,
  );
  TextStyle get smallStyle =>
      TextStyle(fontSize: 13, height: 1.4, color: muted);
  TextStyle get figures => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: ink,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

ThemeData studioTheme(bool night) {
  final accent = Color(night ? 0xffedca8e : 0xff865725);
  final bg = Color(night ? 0xff0c1019 : 0xfff2f0ea);
  final colors =
      ColorScheme.fromSeed(
        seedColor: accent,
        brightness: night ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: accent,
        onPrimary: Color(night ? 0xff241907 : 0xfffffcf6),
        primaryContainer: Color(night ? 0xff37312b : 0xfff4e8d5),
        onPrimaryContainer: accent,
        surface: Color(night ? 0xff191f2d : 0xfffffefa),
        surfaceContainerLowest: Color(night ? 0xff101520 : 0xfffaf9f5),
        surfaceContainerLow: Color(night ? 0xff111722 : 0xfff2f0eb),
        surfaceContainer: Color(night ? 0xff1d2433 : 0xfffffefa),
        surfaceContainerHigh: Color(night ? 0xff232b3b : 0xfff9f7f2),
        surfaceContainerHighest: Color(night ? 0xff313b4e : 0xffe6e2d9),
        surfaceTint: Colors.transparent,
        outlineVariant: Color(night ? 0xff323b4c : 0xffe2ded4),
        outline: Color(night ? 0xff7f8ba0 : 0xff928d83),
        onSurface: Color(night ? 0xfff6f4ef : 0xff1b2432),
        onSurfaceVariant: Color(night ? 0xffa8b2c5 : 0xff616773),
        error: Color(night ? 0xffff8484 : 0xffb43639),
      );
  final radius = BorderRadius.circular(11);
  final shape = RoundedRectangleBorder(borderRadius: radius);
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: bg,
    dividerColor: colors.line,
    dividerTheme: DividerThemeData(color: colors.line, thickness: 1),
    fontFamilyFallback: _fallback,
    splashFactory: InkRipple.splashFactory,
    hoverColor: accent.withValues(alpha: .075),
    highlightColor: accent.withValues(alpha: .10),
    iconTheme: IconThemeData(size: 21, color: colors.muted),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surface,
      titleTextStyle: colors.titleStyle.copyWith(
        fontSize: 21,
        fontFamilyFallback: _fallback,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(21),
        side: BorderSide(color: colors.line),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.raised,
      shape: shape.copyWith(side: BorderSide(color: colors.line)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: colors.ink,
        borderRadius: BorderRadius.circular(7),
      ),
      textStyle: TextStyle(
        color: colors.surface,
        fontSize: 13,
        fontFamilyFallback: _fallback,
      ),
      waitDuration: const Duration(milliseconds: 400),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: BorderSide(color: colors.line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? accent
            : colors.outlineVariant,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.onPrimary
            : colors.muted,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.paper,
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: colors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: accent),
      ),
      hintStyle: colors.smallStyle.copyWith(fontSize: 14),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
  );
}

const light = Color(0xffF0EDDC), dark = Color(0xff78A18B);
const sage = ChessboardColorScheme(
  lightSquare: light,
  darkSquare: dark,
  background: SolidColorChessboardBackground(
    lightSquare: light,
    darkSquare: dark,
  ),
  whiteCoordBackground: SolidColorChessboardBackground(
    lightSquare: light,
    darkSquare: dark,
    coordinates: true,
  ),
  blackCoordBackground: SolidColorChessboardBackground(
    lightSquare: light,
    darkSquare: dark,
    coordinates: true,
    orientation: Side.black,
  ),
  lastMove: HighlightDetails(solidColor: Color(0xAAE9D953)),
  selected: HighlightDetails(solidColor: Color(0xAAE8D350)),
  validMoves: Color(0x55224B36),
  validPremoves: Color(0x55224B36),
);
const porcelain = Color(0xffede4cf), slate = Color(0xff74899d);
const midnight = ChessboardColorScheme(
  lightSquare: porcelain,
  darkSquare: slate,
  background: SolidColorChessboardBackground(
    lightSquare: porcelain,
    darkSquare: slate,
  ),
  whiteCoordBackground: SolidColorChessboardBackground(
    lightSquare: porcelain,
    darkSquare: slate,
    coordinates: true,
  ),
  blackCoordBackground: SolidColorChessboardBackground(
    lightSquare: porcelain,
    darkSquare: slate,
    coordinates: true,
    orientation: Side.black,
  ),
  lastMove: HighlightDetails(solidColor: Color(0xaaffce54)),
  selected: HighlightDetails(solidColor: Color(0xc8efb347)),
  validMoves: Color(0x64233854),
  validPremoves: Color(0x64233854),
);
const boards = [
  midnight,
  ChessboardColorScheme.brown,
  ChessboardColorScheme.blue,
  sage,
  ChessboardColorScheme.wood3,
];
const boardNames = ['月影蓝', '胡桃木', '雾霾蓝', '鼠尾草', '深橡木'];
const pieceSets = [
  PieceSet.cburnettAssets,
  PieceSet.meridaAssets,
  PieceSet.giocoAssets,
];
const pieces = PieceSet.cburnettAssets;
Widget piece(PieceKind kind, double size) => Image(
  image: pieces[kind]!,
  width: size,
  height: size,
  filterQuality: FilterQuality.high,
);

Widget thumbnail(Game game, Settings prefs, double size, {int? at}) =>
    ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: StaticChessboard(
        size: size,
        orientation: game.human,
        fen: game.frames[at ?? game.ply].pos.fen,
        lastMove: game.frames[at ?? game.ply].move,
        settings: StaticChessboardSettings(
          colorScheme: boards[prefs.palette],
          pieceAssets: pieceSets[prefs.pieceSet],
          enableCoordinates: false,
        ),
      ),
    );

Widget pane(Widget child, {double padding = 22, Widget? header}) => Builder(
  builder: (context) {
    final c = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(20);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.night ? .22 : .06),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Material(
        color: c.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: c.line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            Padding(padding: EdgeInsets.all(padding), child: child),
          ],
        ),
      ),
    );
  },
);

class PanelCover extends StatelessWidget {
  const PanelCover(this.title, {required this.detail, super.key});
  final String title;
  final Widget detail;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final small = box.maxWidth < 370;
        final height = small ? 90.0 : 106.0;
        return Ink(
          height: height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: c.night
                  ? const [
                      Color(0xff202838),
                      Color(0xff2b3345),
                      Color(0xff202632),
                    ]
                  : const [
                      Color(0xfff8f3e8),
                      Color(0xffeee6d7),
                      Color(0xffe9ddc9),
                    ],
            ),
            border: Border(
              bottom: BorderSide(color: c.accent.withValues(alpha: .2)),
            ),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                right: small ? -12 : 0,
                top: 0,
                child: CustomPaint(
                  size: Size(height * 2.25, height),
                  painter: KnightMark(
                    c.night ? const Color(0xffdfba80) : const Color(0xffbd8b53),
                    ornament: true,
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: small ? 18 : 25,
                    right: height * 1.45,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          title,
                          style: c.titleStyle.copyWith(
                            fontSize: small ? 23 : 27,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      detail,
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Widget sectionTitle(String label, {IconData? icon, Widget? trailing}) =>
    Builder(
      builder: (context) {
        final c = Theme.of(context).colorScheme;
        return Row(
          spacing: 8,
          children: [
            if (icon != null) Icon(icon, size: 19, color: c.accent),
            Expanded(child: Text(label, style: c.labelStyle)),
            ?trailing,
          ],
        );
      },
    );

Widget tag(String text, {Color? color, IconData? icon}) => Builder(
  builder: (context) {
    final fg = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          if (icon != null) Icon(icon, color: fg, size: 15),
          Text(
            text,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  },
);

Widget action(
  String text,
  IconData icon,
  VoidCallback? tap, {
  bool primary = false,
  Color? color,
}) {
  final label = Text(
    text,
    style: TextStyle(fontWeight: FontWeight.w600, fontSize: primary ? 16 : 14),
  );
  if (primary) {
    return Builder(
      builder: (context) {
        final c = Theme.of(context).colorScheme;
        final radius = BorderRadius.circular(12);
        return Container(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: c.accent.withValues(alpha: .14),
                offset: const Offset(0, 5),
                blurRadius: 15,
              ),
            ],
          ),
          child: Material(
            color: c.accent,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: c.night
                      ? const [
                          Color(0xfff4dba9),
                          Color(0xffebc788),
                          Color(0xffdbad6c),
                        ]
                      : const [Color(0xff94602b), Color(0xff7d4c22)],
                ),
              ),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: c.onPrimary,
                  padding: EdgeInsets.zero,
                ),
                onPressed: tap,
                icon: Icon(icon, size: 23),
                label: label,
              ),
            ),
          ),
        );
      },
    );
  }
  return OutlinedButton.icon(
    style: OutlinedButton.styleFrom(
      foregroundColor: color,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      minimumSize: const Size(32, 44),
    ),
    onPressed: tap,
    icon: Icon(icon, size: 19),
    label: label,
  );
}

Widget multiChoice(
  List<String> labels,
  int selected,
  ValueChanged<int> change, {
  List<IconData>? icons,
}) => Builder(
  builder: (context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.line.withValues(alpha: .55)),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final active = selected == i;
          final color = active ? c.accent : c.muted;
          return Expanded(
            child: Semantics(
              selected: active,
              button: true,
              child: Material(
                color: active
                    ? (c.night ? const Color(0xff30384a) : c.surface)
                    : Colors.transparent,
                elevation: active ? 1 : 0,
                shadowColor: Colors.black.withValues(alpha: .36),
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => change(i),
                  child: SizedBox(
                    height: 39,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 7,
                      children: [
                        if (icons != null)
                          Icon(icons[i], size: 19, color: color),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              labels[i],
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  },
);

Widget choiceTile(bool active, Widget child, VoidCallback tap) => Builder(
  builder: (context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? c.tint : c.paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: active ? c.accent : c.line,
            width: active ? 1.35 : 1,
          ),
        ),
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(12),
          child: Center(child: child),
        ),
      ),
    );
  },
);

class SplitView extends StatelessWidget {
  const SplitView({
    super.key,
    required this.board,
    required this.panel,
    this.setup = false,
  });
  final bool setup;
  final Widget Function(double) board;
  final Widget panel;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide =
          c.maxWidth >= 830 || (c.maxWidth >= 640 && c.maxHeight < 485);
      if (!wide) {
        final width = min(540.0, c.maxWidth - 24);
        if (setup) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: SizedBox(width: width, child: panel),
            ),
          );
        }
        if (c.maxHeight >= 530) {
          final size = min(width, c.maxHeight - 298);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: SizedBox(width: size, child: board(size)),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(width: width, child: panel),
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: SizedBox(
              width: width,
              child: Column(
                spacing: 16,
                children: [board(width), panel, const SizedBox(height: 8)],
              ),
            ),
          ),
        );
      }
      final right = min(456.0, max(314.0, c.maxWidth * .37));
      final gap = c.maxWidth >= 1080 ? 42.0 : 24.0;
      final maxBoard = setup
          ? c.maxHeight - 108
          : min(760.0, c.maxHeight - 130);
      final size = max(148.0, min(c.maxWidth - right - gap - 48, maxBoard));
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: gap,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: size,
              child: SingleChildScrollView(child: board(size)),
            ),
            SizedBox(
              width: right,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: panel,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class PlayBoard extends StatefulWidget {
  const PlayBoard({
    super.key,
    required this.pos,
    required this.size,
    required this.side,
    required this.settings,
    this.last,
    this.onMove,
    this.arrow,
    this.cover,
  });
  final Position pos;
  final double size;
  final Side side;
  final Settings settings;
  final Move? last;
  final NormalMove? arrow;
  final ValueChanged<Move>? onMove;
  final Widget? cover;
  @override
  State<PlayBoard> createState() => _PlayBoardState();
}

class _PlayBoardState extends State<PlayBoard> {
  late final controller = ChessboardController(game: data());
  GameData data() {
    final pos = widget.pos;
    return GameData(
      fen: pos.fen,
      lastMove: widget.last,
      playerSide: widget.onMove == null
          ? PlayerSide.none
          : pos.turn == Side.white
          ? PlayerSide.white
          : PlayerSide.black,
      sideToMove: pos.turn,
      validMoves: makeLegalMoves(pos),
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
    );
  }

  @override
  void didUpdateWidget(PlayBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pos != widget.pos ||
        (oldWidget.onMove == null) != (widget.onMove == null)) {
      controller.pendingPromotion = null;
      controller.updatePosition(data(), resetPremove: true);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.arrow;
    final viewport = MediaQuery.sizeOf(context);
    final phone = viewport.shortestSide < 600;
    final touch = phone || viewport.width < 830;
    final wide = !phone && widget.size >= 410;
    final outerCoords = widget.settings.coords && wide;
    final edge = outerCoords
        ? (widget.size * .028).clamp(13.0, 17.0)
        : (wide ? 6.0 : 3.0);
    final extent = widget.size - edge * 2;
    final frameRadius = BorderRadius.circular(wide ? 14 : 9);
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        borderRadius: frameRadius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xff354156),
            Color(0xff1d2636),
            Color(0xff151c2a),
            Color(0xff2e3543),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .29),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: frameRadius,
        border: Border.all(color: const Color(0x88dfbf85), width: .8),
      ),
      child: Stack(
        children: [
          if (outerCoords) ...[
            for (int i = 0; i < 8; i++) ...[
              Positioned(
                left: edge + i * extent / 8,
                bottom: 0,
                width: extent / 8,
                height: edge,
                child: _coordinate(
                  String.fromCharCode(
                    97 + (widget.side == Side.white ? i : 7 - i),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: edge + i * extent / 8,
                width: edge,
                height: extent / 8,
                child: _coordinate(
                  '${widget.side == Side.white ? 8 - i : i + 1}',
                ),
              ),
            ],
            for (final alignment in const [
              Alignment.topLeft,
              Alignment.topRight,
              Alignment.bottomLeft,
              Alignment.bottomRight,
            ])
              Align(
                alignment: alignment,
                child: SizedBox.square(
                  dimension: edge,
                  child: Center(
                    child: Transform.rotate(
                      angle: pi / 4,
                      child: Container(
                        width: 4,
                        height: 4,
                        color: const Color(0xffc7aa77),
                      ),
                    ),
                  ),
                ),
              ),
          ],
          Positioned.fill(
            // Keep the same controller attached when outer coordinates appear or disappear.
            key: const ValueKey('board'),
            left: edge,
            top: edge,
            bottom: edge,
            right: edge,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(wide ? 3 : 6),
              child: Stack(
                children: [
                  Chessboard(
                    size: extent,
                    controller: controller,
                    orientation: widget.side,
                    settings: ChessboardSettings(
                      pieceAssets: pieceSets[widget.settings.pieceSet],
                      colorScheme: boards[widget.settings.palette],
                      enablePremoves: false,
                      enableCoordinates: widget.settings.coords && !outerCoords,
                      dragFeedbackScale: touch ? 1.6 : 1.1,
                      dragFeedbackOffset: touch
                          ? const Offset(0, -.8)
                          : Offset.zero,
                      animationDuration: const Duration(milliseconds: 175),
                    ),
                    shapes: {
                      if (m != null)
                        Arrow(
                          color: const Color(0xDD1679BC),
                          orig: m.from,
                          dest: m.to,
                          scale: .83,
                        ),
                    },
                    onMove: (move, {viaDragAndDrop}) =>
                        widget.onMove?.call(move),
                  ),
                  if (widget.cover != null)
                    Positioned.fill(
                      child: ColoredBox(
                        color: const Color(0xb8101724),
                        child: Center(child: widget.cover),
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

  Widget _coordinate(String symbol) => Center(
    child: Text(
      symbol,
      textScaler: TextScaler.noScaling,
      style: const TextStyle(
        color: Color(0xffd8c6a7),
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1,
      ),
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String button,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(button),
          ),
        ],
      ),
    ) ??
    false;
void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
