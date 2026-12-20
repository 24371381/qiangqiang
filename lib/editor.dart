import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';
import 'ui.dart';

Future<Routine?> editRoutine(
  BuildContext context, {
  Routine? initial,
  bool actual = false,
}) => Navigator.push<Routine>(
  context,
  MaterialPageRoute(
    builder: (_) => RoutineEditor(initial: initial, actual: actual),
  ),
);

class RoutineEditor extends StatefulWidget {
  const RoutineEditor({super.key, this.initial, this.actual = false});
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
    final result = await showPanel<Move>(
      context,
      MoveEditor(index == null ? null : moves[index]),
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

class MoveEditor extends StatefulWidget {
  const MoveEditor(this.move, {super.key});
  final Move? move;
  @override
  State<MoveEditor> createState() => _MoveEditorState();
}

class _MoveEditorState extends State<MoveEditor> {
  late final name = TextEditingController(text: widget.move?.name);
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
    for (final c in [name, load, reps, sets]) {
      c.dispose();
    }
    super.dispose();
  }

  void save() {
    final kg = measure(
      load.text.isEmpty ? '0' : load.text,
      max: 2000,
      allowZero: true,
    );
    final r = int.tryParse(reps.text) ?? 0, s = int.tryParse(sets.text) ?? 0;
    if (name.text.trim().isEmpty) {
      setState(() => error = '请填写动作名称');
      return;
    }
    if (kg == null) {
      setState(() => error = '请输入 0 至 2000 kg，最多两位小数');
      return;
    }
    if (r < 1 || s < 1) {
      setState(() => error = '次数和组数至少为 1');
      return;
    }
    Navigator.pop(context, Move(name.text.trim(), kg, r, s));
  }

  Widget numeric(
    TextEditingController c,
    String label,
    int length, {
    bool weight = false,
  }) => Expanded(
    child: TextField(
      controller: c,
      maxLength: length,
      keyboardType: TextInputType.numberWithOptions(decimal: weight),
      inputFormatters: weight ? null : [FilteringTextInputFormatter.digitsOnly],
      onTap: () => c.selection = TextSelection(
        baseOffset: 0,
        extentOffset: c.text.length,
      ),
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        hintText: weight ? '0' : null,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) =>
      Sheet(widget.move == null ? '添加动作' : '修改动作', [
        TextField(
          controller: name,
          maxLength: 30,
          decoration: const InputDecoration(
            labelText: '动作名称',
            counterText: '',
            hintText: '输入动作或从下方选择',
          ),
        ),
        gap(10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final label in ['坐姿划船', '腿举', '卷腹', '卧推', '侧平举', '深蹲', '弯举'])
              ActionChip(
                label: Text(label),
                backgroundColor: mint,
                side: BorderSide.none,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => name.text = label,
              ),
          ],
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
        Text(
          error ?? '自重动作的重量留空或填 0 即可。',
          style: type(13, color: error == null ? muted : danger),
        ),
        gap(20),
        FilledButton(onPressed: save, child: const Text('确认动作')),
      ]);
}
