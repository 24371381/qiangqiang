import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'journal.dart';
import 'model.dart';
import 'ui.dart';
import 'update_ui.dart';

Future<void> openSettings(
  BuildContext context,
  Journal journal,
  DateTime today,
) => Navigator.push<void>(
  context,
  MaterialPageRoute(builder: (_) => Settings(journal, today)),
);

class Settings extends StatefulWidget {
  const Settings(this.journal, this.today, {super.key});
  final Journal journal;
  final DateTime today;
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  static const files = MethodChannel('qiangqiang/backup');
  late final p = widget.journal.data.profile;
  late final name = TextEditingController(text: p.name);
  late final height = TextEditingController(
    text: p.height == null ? '' : decimal(p.height!),
  );
  late bool adult = p.adult;
  late int cycle = p.cycle;
  String? error;
  bool working = false;
  @override
  void dispose() {
    name.dispose();
    height.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final h = measure(height.text, max: 300);
    if (height.text.trim().isNotEmpty && (h == null || h < 30)) {
      setState(() => error = '请输入 30 至 300 cm，最多两位小数');
      return;
    }
    final newProfile = Profile(
      name: name.text.trim(),
      height: h,
      adult: adult,
      cycle: cycle,
    );
    if (await persist(context, () => widget.journal.saveProfile(newProfile)) &&
        mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> backup(bool export) async {
    setState(() => working = true);
    try {
      if (export) {
        final ok = await files.invokeMethod<bool>('export', {
          'name': '强强-${keyOf(widget.today)}.json',
          'text': widget.journal.data.export(),
        });
        if (ok == true && mounted) toast(context, '备份已导出');
      } else {
        final raw = await files.invokeMethod<String>('import');
        if (raw == null || !mounted) return;
        final data = LogData.restore(raw, widget.today);
        if (await confirm(
              context,
              '恢复备份？',
              '包含 ${data.days.length} 天训练、${data.plans.length} 份计划、${data.exercises.length} 个动作、${data.presets.length} 个常用重量和 ${data.weights.length} 条体重记录。将覆盖这些记录和个人设置，不影响本机照片。此操作无法撤销。',
              '确认覆盖',
            ) &&
            mounted) {
          if (await persist(context, () => widget.journal.replace(data)) &&
              mounted) {
            Navigator.pop(context);
            toast(context, '已从备份恢复');
          }
        }
      }
    } on FormatException {
      if (mounted) toast(context, '备份格式、日期或版本不正确，未修改本机记录');
    } on PlatformException catch (e) {
      if (mounted) {
        toast(
          context,
          e.code == 'size' ? '备份超过 16 MB，请选择较小的文件' : '文件读写失败，请检查文件位置与剩余空间',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('个人设置')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: pageInset,
            children: [
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Heading('训练节奏'),
                    gap(14),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 3, label: Text('练三休一')),
                        ButtonSegment(value: 5, label: Text('练五休一')),
                      ],
                      selected: {cycle},
                      onSelectionChanged: (s) =>
                          setState(() => cycle = s.first),
                    ),
                    gap(12),
                    Text(
                      '从昨天往前连续练满 $cycle 天，今天就提示休息。中途休息一天后重新计算。',
                      style: type(13, color: muted, height: 1.6),
                    ),
                  ],
                ),
              ),
              gap(14),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Heading('个人资料', action: Tag('选填')),
                    gap(16),
                    TextField(
                      controller: name,
                      maxLength: 12,
                      decoration: const InputDecoration(
                        labelText: '昵称',
                        counterText: '',
                      ),
                    ),
                    gap(14),
                    TextField(
                      controller: height,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: '身高',
                        suffixText: 'cm',
                        errorText: error,
                      ),
                    ),
                    gap(12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: adult,
                      onChanged: (v) => setState(() => adult = v),
                      title: Text('我已年满 20 岁', style: bold(15)),
                      subtitle: Text(
                        '显示 CDC 成人 BMI 分类',
                        style: type(13, color: muted),
                      ),
                    ),
                  ],
                ),
              ),
              gap(16),
              SaveButton('保存设置', save),
              gap(24),
              const Heading('本机数据'),
              gap(10),
              Panel(
                child: Column(
                  children: [
                    Text(
                      '记录只保存在这台手机上。换机或卸载前请导出备份并另存原图。明文 JSON 备份不含体形照片，恢复时也不会覆盖照片。',
                      style: type(14, color: muted, height: 1.6),
                    ),
                    gap(10),
                    const Divider(),
                    for (final exp in [true, false])
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        enabled: !working,
                        leading: Icon(
                          exp
                              ? Icons.file_upload_outlined
                              : Icons.file_download_outlined,
                          color: pine,
                        ),
                        title: Text(exp ? '导出备份' : '恢复备份', style: bold(15)),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => backup(exp),
                      ),
                  ],
                ),
              ),
              if (UpdateScope.of(context) case final controller?) ...[
                gap(16),
                UpdatePanel(controller),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
