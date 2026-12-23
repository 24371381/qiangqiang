import 'package:flutter/material.dart';

import 'editor.dart';
import 'journal.dart';
import 'model.dart';
import 'presets.dart';
import 'ui.dart';

class TrainingPage extends StatelessWidget {
  const TrainingPage(this.journal, this.today, {super.key});
  final Journal journal;
  final DateTime today;
  Future<void> edit(BuildContext context, {String? id}) async {
    final result = await editRoutine(
      context,
      journal,
      initial: journal.data.plans[id],
    );
    if (result != null && context.mounted) {
      final key = id ?? DateTime.now().microsecondsSinceEpoch.toString();
      if (await persist(context, () => journal.savePlan(key, result)) &&
          context.mounted) {
        toast(context, '计划已保存');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plans = journal.data.plans;
    return ListView(
      padding: pageInset,
      children: [
        Panel(
          color: pine,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const BadgeIcon(
                    Icons.fitness_center_rounded,
                    bg: lime,
                    fg: ink,
                  ),
                  gap(12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plans.isEmpty ? '我的训练计划' : '我的计划 · ${plans.length}',
                          style: bold(19, white),
                        ),
                        gap(3),
                        Text(
                          plans.isEmpty ? '从动作库挑选动作，组合成计划。' : '随时选一份，按当天状态调整。',
                          style: type(13, color: white),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              gap(18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: lime,
                  foregroundColor: ink,
                ),
                onPressed: () => edit(context),
                icon: const Icon(Icons.add),
                label: const Text('新建计划'),
              ),
            ],
          ),
        ),
        gap(12),
        PresetPanel(journal),
        gap(16),
        for (final item in plans.entries.toList().reversed) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(item.value.title, style: bold(19))),
                    IconButton(
                      tooltip: '编辑计划',
                      onPressed: () => edit(context, id: item.key),
                      icon: const Icon(Icons.edit_outlined, size: 21),
                    ),
                    IconButton(
                      tooltip: '删除计划',
                      onPressed: () async {
                        if (await confirm(
                              context,
                              '删除这份计划？',
                              '历史打卡里的动作和完成量会保留。',
                              '删除',
                            ) &&
                            context.mounted) {
                          await persist(
                            context,
                            () => journal.savePlan(item.key, null),
                          );
                        }
                      },
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: muted,
                        size: 22,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${item.value.moves.length} 个动作  ·  共 ${item.value.sets} 组',
                  style: type(13, color: muted),
                ),
                gap(14),
                const Divider(),
                gap(6),
                MoveList(item.value),
                gap(14),
                FilledButton.tonalIcon(
                  onPressed: () =>
                      editDay(context, journal, today, today, plan: item.value),
                  icon: const Icon(Icons.add_task_rounded, size: 19),
                  label: const Text('记录到今天'),
                ),
              ],
            ),
          ),
          gap(14),
        ],
      ],
    );
  }
}

class MoveList extends StatelessWidget {
  const MoveList(this.routine, {super.key});
  final Routine routine;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final m in routine.moves)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(m.name, style: bold(14))),
              gap(10),
              Flexible(
                child: Text(
                  m.details,
                  style: type(13, color: muted),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

Future<void> editDay(
  BuildContext context,
  Journal journal,
  DateTime date,
  DateTime today, {
  Routine? plan,
}) async {
  final entry = journal.data.days[keyOf(date)];
  if (plan != null && entry?.routine != null) {
    if (!await confirm(
          context,
          '更换今天的动作？',
          '保存后，「${plan.title}」将替换当天已有的动作，原备注会保留。',
          '继续',
        ) ||
        !context.mounted) {
      return;
    }
  }
  await showPanel<void>(context, _DayEditor(date, today, journal, entry, plan));
}

class _DayEditor extends StatefulWidget {
  const _DayEditor(this.date, this.today, this.journal, this.entry, this.plan);
  final DateTime date, today;
  final Journal journal;
  final Session? entry;
  final Routine? plan;
  @override
  State<_DayEditor> createState() => _DayEditorState();
}

class _DayEditorState extends State<_DayEditor> {
  late Routine? routine = widget.plan ?? widget.entry?.routine;
  late final note = TextEditingController(text: widget.entry?.note);
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> choose() async {
    FocusScope.of(context).unfocus();
    final plans = widget.journal.data.plans.values.toList().reversed;
    final value = await showPanel<Routine>(
      context,
      Sheet('选择计划', [
        if (plans.isEmpty)
          Text(
            '还没有计划。可在「计划」页新建，或返回后从动作库添加。',
            style: type(15, color: muted, height: 1.6),
          ),
        for (final plan in plans)
          ListTile(
            leading: const BadgeIcon(Icons.fitness_center_rounded),
            title: Text(plan.title),
            subtitle: Text('${plan.moves.length} 个动作 · 共 ${plan.sets} 组'),
            onTap: () => Navigator.pop(context, plan),
          ),
      ]),
    );
    if (value == null || !mounted) return;
    if (routine != null &&
        !await confirm(
          context,
          '替换本次动作？',
          '将使用「${value.title}」的动作和训练量，备注会保留。',
          '替换',
        )) {
      return;
    }
    if (mounted) setState(() => routine = value);
  }

  Future<void> addFromLibrary() async {
    final move = await editMove(context, widget.journal);
    if (move == null || !mounted) return;
    setState(
      () => routine = Routine(routine?.title ?? '自由训练', [
        ...?routine?.moves,
        move,
      ]),
    );
  }

  Future<void> write(Session? value) async {
    if (await persist(
          context,
          () => widget.journal.saveSession(widget.date, value),
        ) &&
        mounted) {
      Navigator.pop(context);
      toast(context, value == null ? '已撤销打卡' : '训练记录已保存');
    }
  }

  @override
  Widget build(BuildContext context) {
    final recorded = widget.entry != null;
    return Sheet('${shortDate(widget.date)}  ${weekday(widget.date)}', [
      Row(
        children: [
          Tag(recorded ? '已训练' : '未打卡'),
          gap(10),
          Text('${widget.date.year} 年', style: type(14, color: muted)),
        ],
      ),
      gap(16),
      if (routine == null)
        OutlinedButton.icon(
          onPressed: choose,
          icon: const Icon(Icons.assignment_outlined),
          label: const Text('从计划选择'),
        )
      else
        Panel(
          color: paper,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(
                routine!.title,
                action: IconButton(
                  tooltip: '移除动作清单',
                  onPressed: () async {
                    if (await confirm(
                          context,
                          '移除本次动作？',
                          '将清空这一天的动作，保留备注和打卡。',
                          '移除',
                        ) &&
                        mounted) {
                      setState(() => routine = null);
                    }
                  },
                  icon: const Icon(Icons.close_rounded, size: 19),
                ),
              ),
              MoveList(routine!),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final value = await editRoutine(
                        context,
                        widget.journal,
                        initial: routine,
                        actual: true,
                      );
                      if (value != null && mounted) {
                        setState(() => routine = value);
                      }
                    },
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('调整完成量'),
                  ),
                  TextButton(onPressed: choose, child: const Text('更换计划')),
                ],
              ),
            ],
          ),
        ),
      if ((routine?.moves.length ?? 0) < 100)
        OutlinedButton.icon(
          onPressed: addFromLibrary,
          icon: const Icon(Icons.add_rounded),
          label: const Text('从动作库添加'),
        ),
      gap(14),
      TextField(
        controller: note,
        minLines: 2,
        maxLines: 4,
        maxLength: 300,
        decoration: const InputDecoration(
          hintText: '训练感受、器械设置等（选填）',
          counterText: '',
        ),
      ),
      gap(18),
      SaveButton(
        recorded
            ? '保存记录'
            : widget.date == widget.today
            ? '确认打卡'
            : '补记训练',
        () => write(Session(routine: routine, note: note.text.trim())),
      ),
      if (recorded)
        TextButton(
          onPressed: () async {
            if (await confirm(
                  context,
                  '撤销这次打卡？',
                  '将删除当天的动作和备注，不影响体重或计划。',
                  '撤销打卡',
                ) &&
                mounted) {
              await write(null);
            }
          },
          child: Text('撤销打卡', style: bold(14, danger)),
        ),
    ]);
  }
}
