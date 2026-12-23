import 'package:flutter/material.dart';

import 'journal.dart';
import 'model.dart';
import 'ui.dart';

Future<void> managePresets(BuildContext context, Journal journal) {
  FocusScope.of(context).unfocus();
  return showPanel<void>(context, _PresetManager(journal));
}

class PresetPanel extends StatelessWidget {
  const PresetPanel(this.journal, {super.key});
  final Journal journal;
  @override
  Widget build(BuildContext context) {
    final values = journal.data.presets;
    return Panel(
      onTap: () => managePresets(context, journal),
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
      child: Row(
        children: [
          const BadgeIcon(Icons.scale_outlined),
          gap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('常用重量', style: bold(16)),
                gap(4),
                Text(
                  values.isEmpty
                      ? '设置后，计划和打卡都能快速选用'
                      : '${values.take(4).map(decimal).join('  /  ')} kg${values.length > 4 ? '  …' : ''}',
                  style: type(13, color: muted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          gap(8),
          Text(values.isEmpty ? '添加' : '管理', style: bold(14, pine)),
          const Icon(Icons.chevron_right_rounded, color: pine, size: 20),
        ],
      ),
    );
  }
}

class _PresetManager extends StatefulWidget {
  const _PresetManager(this.journal);
  final Journal journal;
  @override
  State<_PresetManager> createState() => _PresetManagerState();
}

class _PresetManagerState extends State<_PresetManager> {
  final input = TextEditingController();
  final focus = FocusNode();
  double? editing;
  String? error;
  bool busy = false;

  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  void select(double? kg) {
    setState(() {
      editing = kg;
      input.text = kg == null ? '' : decimal(kg);
      input.selection = TextSelection(
        baseOffset: 0,
        extentOffset: input.text.length,
      );
      error = null;
    });
    if (kg != null) focus.requestFocus();
  }

  Future<void> save() async {
    if (busy) return;
    final kg = measure(input.text, max: 2000);
    if (kg == null) {
      setState(() => error = '请输入大于 0 且不超过 2000 的数值，最多两位小数');
      return;
    }
    if (editing != kg && widget.journal.data.presets.contains(kg)) {
      setState(() => error = '已有 ${decimal(kg)} kg');
      return;
    }
    setState(() => busy = true);
    final ok = await persist(
      context,
      () => widget.journal.savePreset(kg, previous: editing),
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) select(null);
  }

  Future<void> remove(double kg) async {
    if (await confirm(
          context,
          '删除 ${decimal(kg)} kg？',
          '只移除快捷选项，计划和打卡里的重量不变。',
          '删除',
        ) &&
        mounted) {
      if (await persist(context, () => widget.journal.removePreset(kg)) &&
          mounted &&
          editing == kg) {
        select(null);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.journal,
    builder: (context, _) {
      final values = widget.journal.data.presets;
      return Sheet('管理常用重量', [
        TextField(
          controller: input,
          focusNode: focus,
          onSubmitted: (_) => save(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: editing == null ? '新增重量' : '修改 ${decimal(editing!)} kg',
            suffixText: 'kg',
            errorText: error,
            errorMaxLines: 2,
          ),
        ),
        gap(12),
        Row(
          children: [
            if (editing != null)
              TextButton(
                onPressed: () => select(null),
                child: const Text('取消修改'),
              ),
            Expanded(
              child: FilledButton.icon(
                onPressed: busy ? null : save,
                icon: Icon(
                  editing == null ? Icons.add_rounded : Icons.check_rounded,
                ),
                label: Text(editing == null ? '添加重量' : '保存重量'),
              ),
            ),
          ],
        ),
        gap(20),
        const Divider(),
        gap(16),
        Text(
          values.isEmpty
              ? '添加后会按从大到小排列，自重可在录入时直接选。'
              : '点重量修改，点 × 删除。修改不会影响已有记录。',
          style: type(13, color: muted, height: 1.6),
        ),
        gap(10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final value in values)
              InputChip(
                label: Text('${decimal(value)} kg', style: bold(14, pine)),
                selected: editing == value,
                showCheckmark: false,
                selectedColor: lime,
                backgroundColor: mint,
                side: BorderSide.none,
                deleteIcon: const Icon(Icons.close_rounded, size: 17),
                deleteButtonTooltipMessage: '删除 ${decimal(value)} kg',
                onPressed: busy ? null : () => select(value),
                onDeleted: busy ? null : () => remove(value),
              ),
          ],
        ),
        gap(14),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ]);
    },
  );
}
