import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ui.dart';

const _groups = [
  [
    (
      '背部',
      '坐姿划船',
      '器械 · 划船机',
      '调整座位，让双脚踩稳，胸部贴靠垫。肩膀放松，手肘沿身体两侧向后拉，慢慢还原。避免用腰向后甩。',
    ),
    ('腿部', '坐姿腿举', '器械 · 腿举机', '背部靠稳，双脚分开与肩同宽。膝盖朝向脚尖，均匀推开踏板，保留一点屈膝。回程时保持臀部贴垫。'),
    ('核心', '仰卧卷腹', '自重 · 训练垫', '屈膝仰卧，双脚落地，双臂交叉放在胸前。收紧腹部，轻轻抬起头肩，再缓慢放下，不要用手拉脖子。'),
    (
      '胸部',
      '哑铃卧推',
      '自由重量 · 平凳、哑铃',
      '平躺在稳固的凳子上，脚掌踩地，手腕保持中立。将重量向上推起，再控制着回到舒适的位置。首次尝试请教练协助。',
    ),
    (
      '肩部',
      '哑铃侧平举',
      '自由重量 · 轻哑铃',
      '手肘微屈，双臂从身体两侧缓慢抬起，最高到肩部附近，再慢慢放下。保持躯干稳定，避免耸肩借力。',
    ),
    ('手臂', '哑铃弯举', '自由重量 · 哑铃', '掌心向前，手肘靠近躯干。弯曲手肘向肩部举起哑铃，再慢慢放下。让上臂保持稳定。'),
    ('臀部', '臀桥', '自重 · 训练垫', '仰卧屈膝，双脚踩地。收紧腹部和臀部，抬髋至膝、髋和肩大致成线，短暂停顿后放下。不要过度挺腰。'),
  ],
  [
    (
      '搭配',
      '训练日怎么吃',
      '日常饮食',
      '主食可以选米饭、面条或土豆，搭配鸡蛋、鱼肉或豆腐，再加蔬菜、水果。训练日也要规律吃饭，记得喝水。',
    ),
    ('加餐', '随手能带的加餐', '食物选择', '可以试试香蕉配酸奶、全麦面包配鸡蛋，或一小份坚果配牛奶。根据过敏情况和饮食习惯替换。'),
    (
      '增重',
      '给需要增重的成年人',
      '均衡饮食',
      '如果专业人员建议增重，可在正餐之间加一份酸奶，或在燕麦里加坚果、种子。吃不下大份量时可分几次吃，不依靠甜饮料和甜点。',
    ),
    (
      '关注',
      '什么时候需要咨询',
      '身体信号',
      '如果体重突然下降、未改变习惯却变轻，或长期食欲不佳，请咨询医生。处于生长发育期时，请与专业人员讨论营养需求。',
    ),
  ],
  [
    (
      '准备',
      '先热身，再加负重',
      '训练前',
      '先快走或轻松骑车 5 至 10 分钟，再熟悉动作。第一次使用器械，请教练帮忙调好座位和安全限位。',
    ),
    ('节奏', '留意动作和呼吸', '训练中', '选择可以稳定控制的重量。用力时呼气，还原时吸气。动作开始变形时减轻负担，发生疼痛应停下。'),
    (
      '休息',
      '给肌肉恢复的时间',
      '训练后',
      '避免连续两天高强度训练同一肌群。可以轮换部位或安排休息。日历提醒只参考打卡天数，请结合疲劳和睡眠灵活安排。',
    ),
    (
      '姿势',
      '肩背不适怎么办',
      '日常活动',
      '不要强行把肩膀向后夹。久坐时换换姿势、起身走动。持续肩颈痛、麻木或活动受限时，先请医生或康复专业人员评估。',
    ),
  ],
];
const _links = [
  (
    'Mayo Clinic · 力量训练动作示范',
    'https://www.mayoclinic.org/healthy-lifestyle/fitness/in-depth/strength-training/art-20046031',
  ),
  (
    'Mayo Clinic · 安全训练与恢复',
    'https://www.mayoclinic.org/healthy-lifestyle/fitness/in-depth/weight-training/art-20045842',
  ),
  (
    'NHS · 成人健康增重与饮食',
    'https://www.nhs.uk/live-well/healthy-weight/managing-your-weight/healthy-ways-to-gain-weight/',
  ),
  (
    'CDC · BMI 计算与年龄',
    'https://www.cdc.gov/growth-chart-training/hcp/using-bmi/calculating-bmi.html',
  ),
  (
    'CDC · 成人 BMI 分类',
    'https://www.cdc.gov/bmi/adult-calculator/bmi-categories.html',
  ),
];

class GuidePage extends StatefulWidget {
  const GuidePage({super.key});
  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  int index = 0;
  Future<void> open(String url) async {
    try {
      if (await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (mounted) toast(context, '请检查系统浏览器设置');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text('动作')),
            ButtonSegment(value: 1, label: Text('饮食')),
            ButtonSegment(value: 2, label: Text('恢复')),
          ],
          selected: {index},
          onSelectionChanged: (s) => setState(() => index = s.first),
        ),
      ),
      Expanded(
        child: ListView(
          key: ValueKey(index),
          padding: pageInset,
          children: [
            Panel(
              color: pine,
              child: Row(
                children: [
                  BadgeIcon(
                    [
                      Icons.fitness_center_rounded,
                      Icons.ramen_dining_rounded,
                      Icons.nightlight_round,
                    ][index],
                    bg: lime,
                    fg: ink,
                    size: 48,
                  ),
                  gap(14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ['按部位找动作', '从一日三餐开始', '休息也是训练的一部分'][index],
                          style: bold(18, white),
                        ),
                        gap(5),
                        Text(
                          [
                            '先从能控制的重量开始，有疼痛就停下。',
                            '食物多样，选择适合自己的搭配。',
                            '训练节奏可以根据身体感受调整。',
                          ][index],
                          style: type(13, color: white, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            gap(14),
            for (final (tag, title, sub, body) in _groups[index]) ...[
              Panel(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  key: ValueKey(title),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 5,
                  ),
                  leading: Tag(tag),
                  title: Text(title, style: bold(16)),
                  subtitle: Text(sub, style: type(12, color: muted)),
                  childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  children: [
                    const Divider(),
                    gap(12),
                    Text(body, style: type(15, height: 1.7)),
                  ],
                ),
              ),
              gap(10),
            ],
            gap(8),
            Panel(
              padding: EdgeInsets.zero,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text('参考来源', style: bold(16)),
                subtitle: Text('点击链接在浏览器查看英文原文', style: type(12, color: muted)),
                children: [
                  for (final (title, url) in _links)
                    ListTile(
                      title: Text(title, style: type(14, color: pine)),
                      trailing: const Icon(Icons.open_in_new_rounded, size: 17),
                      onTap: () => open(url),
                    ),
                ],
              ),
            ),
            gap(12),
            Text(
              '内容供日常学习参考。存在伤病或特殊营养需求时，请咨询专业人员。',
              style: type(12, color: muted, height: 1.6),
            ),
          ],
        ),
      ),
    ],
  );
}
