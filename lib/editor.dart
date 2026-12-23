import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'journal.dart';
import 'library.dart';
import 'model.dart';
import 'presets.dart';
import 'ui.dart';

Future<Routine?> editRoutine(
  BuildContext context,
  Journal journal, {
  Routine? initial,
  bool actual = false,
}) => Navigator.push<Routine>(
  context,
  MaterialPageRoute(
    builder: (_) => RoutineEditor(journal, initial: initial, actual: actual),
  ),
);

class RoutineEditor extends StatefulWidget {
  const RoutineEditor(
    this.journal, {
    super.key,
    this.initial,
    this.actual = false,
  });
  final Journal journal;
  final Routine? initial;
  final bool actual;
  @override
  State<RoutineEditor> createState() => _RoutineEditorState();
}

class _RoutineEditorState extends State<RoutineEditor> {
  late final title = TextEditingController(
    text: widget.initial?.title ?? (widget.actual ? '自由训练' : ''),
  );
  late final moves = [...?widget.initial?.moves];
  String? error;
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> change([int? index]) async {
    FocusScope.of(context).unfocus();
    final result = await editMove(
      context,
      widget.journal,
      index == null ? null : moves[index],
    );
    if (result != null && mounted) {
      setState(() {
        if (index == null) {
          moves.add(result);
        } else {
          moves[index] = result;
        }
        error = null;
      });
    }
  }

  void finish() {
    if (title.text.trim().isEmpty) {
      setState(() => error = '请填写名称');
      return;
    }
    if (moves.isEmpty) {
      setState(() => error = '请先添加一个动作');
      return;
    }
    Navigator.pop(context, Routine(title.text.trim(), moves));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.actual
            ? '实际完成量'
            : widget.initial == null
            ? '新建计划'
            : '编辑计划',
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: pageInset,
                  children: [
                    Panel(
                      child: TextField(
                        controller: title,
                        maxLength: 30,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: widget.actual ? '训练名称' : '计划名称',
                          counterText: '',
                          hintText: '例如：背部和核心',
                        ),
                      ),
                    ),
                    gap(20),
                    Heading(
                      '动作清单',
                      action: Text(
                        '${moves.length} 个动作',
                        style: type(13, color: muted),
                      ),
                    ),
                    gap(12),
                    if (moves.isNotEmpty)
                      Panel(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            for (final (i, m) in moves.indexed) ...[
                              if (i != 0)
                                const Divider(indent: 18, endIndent: 18),
                              ListTile(
                                onTap: () => change(i),
                                contentPadding: const EdgeInsets.only(
                                  left: 14,
                                  right: 6,
                                ),
                                leading: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: mint,
                                  foregroundColor: pine,
                                  child: Text(
                                    '${i + 1}',
                                    style: bold(14, pine),
                                  ),
                                ),
                                title: Text(m.name, style: bold(16)),
                                subtitle: Text(
                                  m.details,
                                  style: type(13, color: muted),
                                ),
                                trailing: IconButton(
                                  tooltip: '移除${m.name}',
                                  onPressed: () async {
                                    if (await confirm(
                                          context,
                                          '移除动作？',
                                          m.name,
                                          '移除',
                                        ) &&
                                        mounted) {
                                      setState(() => moves.removeAt(i));
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.remove_circle_outline_rounded,
                                    color: muted,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    gap(12),
                    if (moves.length < 100)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          side: const BorderSide(color: pine),
                        ),
                        onPressed: change,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('添加动作'),
                      ),
                    gap(14),
                    Text(
                      widget.actual
                          ? '这里的调整仅用于这一天。完成后请在日期页保存记录。'
                          : '点动作可修改重量、次数和组数。不同组的重量不同时，可以重复添加同一动作。',
                      style: type(13, color: muted, height: 1.6),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(error!, style: type(14, color: danger)),
                      ),
                    FilledButton(
                      onPressed: finish,
                      child: Text(widget.actual ? '完成调整' : '保存计划'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<Move?> editMove(
  BuildContext context,
  Journal journal, [
  Move? move,
]) async {
  FocusScope.of(context).unfocus();
  final name = move?.name ?? await selectExercise(context, journal);
  if (name == null || !context.mounted) return null;
  return showPanel<Move>(context, MoveEditor(journal, name, move));
}

class MoveEditor extends StatefulWidget {
  const MoveEditor(this.journal, this.name, this.move, {super.key});
  final Journal journal;
  final String name;
  final Move? move;
  @override
  State<MoveEditor> createState() => _MoveEditorState();
}

class _MoveEditorState extends State<MoveEditor> {
  late String name = widget.name;
  late final load = TextEditingController(
    text: widget.move == null ? '' : decimal(widget.move!.kg),
  );
  late final reps = TextEditingController(
    text: widget.move?.reps.toString() ?? '10',
  );
  late final sets = TextEditingController(
    text: widget.move?.sets.toString() ?? '3',
  );
  String? error;
  @override
  void dispose() {
    load.dispose();
    reps.dispose();
    sets.dispose();
    super.dispose();
  }

  void save() {
    final kg = measure(
      load.text.trim().isEmpty ? '0' : load.text,
      max: 2000,
      allowZero: true,
    );
    final r = int.tryParse(reps.text) ?? 0, s = int.tryParse(sets.text) ?? 0;
    if (kg == null) {
      setState(() => error = '请输入 0 至 2000 kg，最多两位小数');
      return;
    }
    if (r < 1 || r > 999 || s < 1 || s > 99) {
      setState(() => error = '每组次数为 1 至 999，组数为 1 至 99');
      return;
    }
    Navigator.pop(context, Move(name, kg, r, s));
  }

  Widget numeric(
    TextEditingController c,
    String label,
    int length, {
    bool weight = false,
  }) => Expanded(
    child: TextField(
      key: ValueKey('move-$label'),
      controller: c,
      maxLength: length,
      keyboardType: TextInputType.numberWithOptions(decimal: weight),
      inputFormatters: weight ? null : [FilteringTextInputFormatter.digitsOnly],
      onTap: () => c.selection = TextSelection(
        baseOffset: 0,
        extentOffset: c.text.length,
      ),
      onChanged: (_) => setState(() => error = null),
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        hintText: weight ? '0' : null,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 16,
        ),
      ),
    ),
  );

  Future<void> choose() async {
    FocusScope.of(context).unfocus();
    final selected = await selectExercise(context, widget.journal);
    if (selected != null && mounted) setState(() => name = selected);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.journal,
    builder: (context, _) {
      final current = measure(
        load.text.isEmpty ? '0' : load.text,
        max: 2000,
        allowZero: true,
      );
      final presets = widget.journal.data.presets;
      return Sheet(widget.move == null ? '添加动作' : '修改动作', [
        Panel(
          color: mint,
          onTap: choose,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.fitness_center_rounded, color: pine, size: 22),
              gap(10),
              Expanded(child: Text(name, style: bold(17, pine))),
              gap(8),
              Text('换动作', style: bold(13, pine)),
              const Icon(Icons.chevron_right_rounded, color: pine, size: 18),
            ],
          ),
        ),
        gap(20),
        Row(
          children: [
            numeric(load, '重量 kg', 7, weight: true),
            gap(8),
            numeric(reps, '每组次数', 3),
            gap(8),
            numeric(sets, '组数', 2),
          ],
        ),
        gap(8),
        Row(
          children: [
            Expanded(child: Text('常用重量', style: bold(15))),
            TextButton.icon(
              onPressed: () => managePresets(context, widget.journal),
              icon: const Icon(Icons.tune_rounded, size: 17),
              label: const Text('管理'),
            ),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 155),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final kg in [...presets, 0.0])
                  ChoiceChip(
                    label: Text(
                      kg == 0 ? '自重' : '${decimal(kg)} kg',
                      style: bold(14, current == kg ? white : pine),
                    ),
                    showCheckmark: false,
                    backgroundColor: mint,
                    selectedColor: pine,
                    side: BorderSide.none,
                    selected: current == kg,
                    onSelected: (_) {
                      FocusScope.of(context).unfocus();
                      setState(() {
                        load.text = decimal(kg);
                        error = null;
                      });
                    },
                  ),
              ],
            ),
          ),
        ),
        gap(10),
        Text(
          error ?? '重量可手动输入，留空或填 0 表示自重。',
          style: type(13, color: error == null ? muted : danger),
        ),
        gap(18),
        FilledButton(onPressed: save, child: const Text('确认动作')),
      ]);
    },
  );
}
