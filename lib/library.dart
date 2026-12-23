import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lpinyin/lpinyin.dart';

import 'journal.dart';
import 'mascot.dart';
import 'model.dart';
import 'ui.dart';

/// Build search keys once for a list, not on every comparison or keystroke.
class ExerciseName {
  ExerciseName(this.name) {
    final words = PinyinHelper.getPinyinE(
      name,
      separator: ' ',
      defPinyin: '#',
    ).toLowerCase().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    full = words.join();
    initials = words.map((p) => p[0]).join();
    letter = RegExp('^[a-z]').hasMatch(full) ? full[0].toUpperCase() : '#';
  }
  final String name;
  late final String full, initials, letter;
  bool matches(String input) {
    final q = input.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    return name.toLowerCase().replaceAll(RegExp(r'\s+'), '').contains(q) ||
        full.contains(q) ||
        initials.contains(q);
  }

  static List<ExerciseName> sorted(Iterable<String> names) =>
      names.map(ExerciseName.new).toList()..sort((a, b) {
        if (a.letter != b.letter) {
          if (a.letter == '#') return 1;
          if (b.letter == '#') return -1;
        }
        final order = a.full.compareTo(b.full);
        return order == 0 ? a.name.compareTo(b.name) : order;
      });
}

Future<String?> selectExercise(BuildContext context, Journal journal) =>
    Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('从动作库选择')),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: LibraryPage(journal, picking: true),
              ),
            ),
          ),
        ),
      ),
    );

class LibraryPage extends StatefulWidget {
  const LibraryPage(this.journal, {super.key, this.picking = false});
  final Journal journal;
  final bool picking;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final search = TextEditingController();
  final scroll = ScrollController();
  List<String>? source;
  List<ExerciseName> names = [];
  @override
  void dispose() {
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> edit([String? previous]) async {
    FocusScope.of(context).unfocus();
    final result = await showPanel<String>(
      context,
      _NameEditor(widget.journal, previous),
    );
    if (!mounted || result == null) return;
    if (widget.picking) {
      Navigator.pop(context, result);
    } else {
      setState(() => search.clear());
      if (scroll.hasClients) scroll.jumpTo(0);
      toast(context, previous == null ? '已加入动作库' : '动作名称已更新');
    }
  }

  Future<void> remove(String name) async {
    final journal = widget.journal;
    final used = journal.data.plansUsing(name).toList();
    if (used.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('动作正在使用', style: bold(19)),
          content: SingleChildScrollView(
            child: Text(
              '请先从以下计划中移除「$name」，再删除动作。\n\n${used.map((p) => '· ${p.title}').join('\n')}',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    if (await confirm(context, '删除动作？', '将从动作库中删除「$name」，历史训练记录会保留。', '删除') &&
        mounted) {
      if (await persist(context, () => journal.removeExercise(name)) &&
          mounted &&
          journal.data.exercises.isEmpty) {
        setState(() => search.clear());
      }
    }
  }

  void filter(String q) {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.journal,
    builder: (context, _) {
      final data = widget.journal.data;
      if (!listEquals(source, data.exercises)) {
        source = data.exercises;
        names = ExerciseName.sorted(data.exercises);
      }
      final matches = names.where((e) => e.matches(search.text)).toList();
      final picking = widget.picking;
      return CustomScrollView(
        controller: scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (names.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '全部动作 · ${names.length}',
                              style: bold(17),
                            ),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: lime,
                              foregroundColor: ink,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              minimumSize: const Size(0, 42),
                            ),
                            onPressed: () => edit(),
                            icon: const Icon(Icons.add_rounded, size: 20),
                            label: const Text('新建动作'),
                          ),
                        ],
                      ),
                      gap(10),
                      TextField(
                        controller: search,
                        onChanged: filter,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: '搜索名称、拼音或首字母',
                          hintStyle: type(14, color: muted),
                          prefixIcon: const Icon(Icons.search_rounded),
                          isDense: true,
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空搜索',
                                  onPressed: () {
                                    search.clear();
                                    filter('');
                                  },
                                  icon: const Icon(Icons.close_rounded),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (names.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: pageInset,
                child: Panel(
                  color: pine,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: CustomPaint(
                          size: Size(148, 148),
                          painter: Lifter(),
                        ),
                      ),
                      Text(
                        '还没有动作',
                        style: bold(21, white),
                        textAlign: TextAlign.center,
                      ),
                      gap(7),
                      Text(
                        picking
                            ? '先保存到动作库，再设置这次的训练量。'
                            : '把常练的动作存进来，制定计划和记录训练时都能直接选用。',
                        textAlign: TextAlign.center,
                        style: type(14, color: white, height: 1.6),
                      ),
                      gap(20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: lime,
                          foregroundColor: ink,
                        ),
                        icon: const Icon(Icons.add_rounded),
                        onPressed: () => edit(),
                        label: const Text('新建动作'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (matches.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: pageInset,
                child: Column(
                  children: [
                    gap(24),
                    Center(child: Text('没有找到匹配的动作', style: bold(16, muted))),
                    TextButton(
                      onPressed: () {
                        search.clear();
                        filter('');
                      },
                      child: const Text('查看全部'),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
              sliver: SliverList.builder(
                itemCount: matches.length,
                itemBuilder: (context, i) {
                  final item = matches[i];
                  final first = i == 0 || matches[i - 1].letter != item.letter;
                  final last =
                      i == matches.length - 1 ||
                      matches[i + 1].letter != item.letter;
                  final count = picking ? 0 : data.plansUsing(item.name).length;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (first)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(7, 12, 0, 6),
                          child: Text(item.letter, style: bold(15, pine)),
                        ),
                      Material(
                        color: white,
                        clipBehavior: Clip.antiAlias,
                        borderRadius: BorderRadius.vertical(
                          top: first ? const Radius.circular(18) : Radius.zero,
                          bottom: last
                              ? const Radius.circular(18)
                              : Radius.zero,
                        ),
                        child: Column(
                          children: [
                            ListTile(
                              contentPadding: const EdgeInsets.only(
                                left: 16,
                                right: 6,
                              ),
                              minTileHeight: 62,
                              onTap: () => picking
                                  ? Navigator.pop(context, item.name)
                                  : edit(item.name),
                              leading: const BadgeIcon(
                                Icons.fitness_center_rounded,
                                size: 36,
                              ),
                              title: Text(item.name, style: bold(16)),
                              subtitle: !picking && count > 0
                                  ? Text(
                                      '用于 $count 份计划',
                                      style: type(12, color: muted),
                                    )
                                  : null,
                              trailing: picking
                                  ? const Padding(
                                      padding: EdgeInsets.only(right: 10),
                                      child: Icon(
                                        Icons.add_circle_outline_rounded,
                                        color: pine,
                                      ),
                                    )
                                  : PopupMenuButton<String>(
                                      tooltip: '管理${item.name}',
                                      onSelected: (action) => action == 'edit'
                                          ? edit(item.name)
                                          : remove(item.name),
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('重命名'),
                                        ),
                                        PopupMenuItem(
                                          value: 'remove',
                                          child: Text(
                                            '删除动作',
                                            style: TextStyle(color: danger),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                            if (!last) const Divider(indent: 66, endIndent: 14),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}

class _NameEditor extends StatefulWidget {
  const _NameEditor(this.journal, this.previous);
  final Journal journal;
  final String? previous;
  @override
  State<_NameEditor> createState() => _NameEditorState();
}

class _NameEditorState extends State<_NameEditor> {
  late final input = TextEditingController(text: widget.previous);
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final name = input.text.trim(), old = widget.previous;
    if (name.isEmpty) {
      setState(() => error = '请填写动作名称');
      return;
    }
    if ((old == null || exerciseKey(old) != exerciseKey(name)) &&
        widget.journal.data.hasExercise(name)) {
      setState(() => error = '动作库里已有这个名称');
      return;
    }
    if (await persist(
          context,
          () => widget.journal.saveExercise(name, previous: old),
        ) &&
        mounted) {
      Navigator.pop(context, name);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Sheet(widget.previous == null ? '新建动作' : '重命名动作', [
        TextField(
          controller: input,
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(
            labelText: '动作名称',
            hintText: '输入动作名称',
            errorText: error,
          ),
        ),
        if (widget.previous != null) ...[
          Text('计划中的名称会一起更新，历史记录保持原样。', style: type(13, color: muted)),
          gap(12),
        ],
        gap(8),
        SaveButton(widget.previous == null ? '保存到动作库' : '保存名称', save),
      ]);
}
