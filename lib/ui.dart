import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const pine = Color(0xff115744),
    ink = Color(0xff152f28),
    muted = Color(0xff65756e),
    lime = Color(0xffd5f879),
    mint = Color(0xffe6f3eb),
    paper = Color(0xfff5f6f1),
    line = Color(0xffe7ebe4),
    danger = Color(0xffae4036),
    white = Colors.white;

ThemeData appTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: pine,
        brightness: Brightness.light,
      ).copyWith(
        primary: pine,
        onPrimary: white,
        surface: white,
        onSurface: ink,
        onSurfaceVariant: muted,
        primaryContainer: mint,
        secondaryContainer: lime,
        outlineVariant: line,
        error: danger,
      );
  return ThemeData(
    fontFamily: 'sans-serif',
    colorScheme: scheme,
    scaffoldBackgroundColor: paper,
    fontFamilyFallback: const ['Noto Sans CJK SC', 'sans-serif'],
    appBarTheme: const AppBarTheme(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'sans-serif',
        color: ink,
        fontSize: 21,
        fontWeight: FontWeight.w800,
      ),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: 'sans-serif',
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: 'sans-serif',
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: paper,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: pine, width: 1.5),
      ),
    ),
    dividerTheme: const DividerThemeData(space: 1, thickness: 1, color: line),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: white,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: white,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

TextStyle type(
  double size, {
  Color color = ink,
  FontWeight weight = FontWeight.w500,
  double? height,
}) => TextStyle(
  fontFamily: 'sans-serif',
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: height,
  fontFeatures: const [FontFeature.tabularFigures()],
);
TextStyle bold(double size, [Color color = ink]) =>
    type(size, color: color, weight: FontWeight.w800);
Widget gap(double n) => SizedBox(height: n, width: n);
const pageInset = EdgeInsets.fromLTRB(18, 6, 18, 26);

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color = white,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.label, {super.key, this.action});
  final String label;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label, style: bold(18))),
      ?action,
    ],
  );
}

class BadgeIcon extends StatelessWidget {
  const BadgeIcon(
    this.icon, {
    super.key,
    this.bg = mint,
    this.fg = pine,
    this.size = 44,
  });
  final IconData icon;
  final Color bg, fg;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    height: size,
    width: size,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(size * .34),
    ),
    child: Icon(icon, color: fg, size: size * .54),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.bg = mint, this.fg = pine});
  final String label;
  final Color bg, fg;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(label, style: bold(12, fg)),
  );
}

class Sheet extends StatelessWidget {
  const Sheet(this.title, this.children, {super.key});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      10,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          gap(14),
          Row(
            children: [
              Expanded(child: Text(title, style: bold(22))),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          gap(12),
          ...children,
        ],
      ),
    ),
  );
}

Future<T?> showPanel<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      constraints: const BoxConstraints(maxWidth: 570),
      builder: (_) => child,
    );
Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title, style: bold(20)),
        content: Text(message, style: type(15, height: 1.55)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action, style: bold(15, danger)),
          ),
        ],
      ),
    ) ??
    false;

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
}

Future<bool> persist(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (e) {
    debugPrint('本地写入失败 ${e.runtimeType}');
    if (context.mounted) toast(context, '未能保存，请检查手机剩余空间后重试');
    return false;
  }
}

class SaveButton extends StatefulWidget {
  const SaveButton(
    this.label,
    this.save, {
    super.key,
    this.icon = Icons.check_rounded,
  });
  final String label;
  final IconData icon;
  final Future<void> Function() save;
  @override
  State<SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<SaveButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: busy
        ? null
        : () async {
            setState(() => busy = true);
            try {
              await widget.save();
            } finally {
              if (mounted) setState(() => busy = false);
            }
          },
    icon: Icon(widget.icon, size: 21),
    label: Text(widget.label),
  );
}
