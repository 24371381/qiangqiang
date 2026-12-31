import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'journal.dart';
import 'model.dart';
import 'photo_album.dart';
import 'photos.dart';
import 'settings.dart';
import 'ui.dart';

class WeightPage extends StatefulWidget {
  const WeightPage(
    this.journal,
    this.today,
    this.weighDay,
    this.now, {
    super.key,
  });
  final Journal journal;
  final DateTime today, weighDay;
  final DateTime Function() now;
  @override
  State<WeightPage> createState() => _WeightPageState();
}

class _WeightPageState extends State<WeightPage> {
  int period = 0;
  final album = PhotoAlbum()..load();

  @override
  void dispose() {
    album.dispose();
    super.dispose();
  }

  Future<void> add([DateTime? date]) =>
      showPanel<void>(context, _WeightEditor(widget.journal, widget.now, date));
  @override
  Widget build(BuildContext context) {
    final data = widget.journal.data, p = data.profile;
    final keys = data.weighDates;
    final kg = keys.isEmpty ? null : data.weights[keys.first];
    final bmi = p.bmi(kg), category = p.category(bmi);
    final points = keys.reversed
        .where(
          (k) =>
              period == 0 ||
              k.compareTo(keyOf(dayOf(widget.weighDay, 1 - period))) >= 0,
        )
        .map((k) => (DateTime.parse(k), data.weights[k]!))
        .toList();
    final diff = points.length < 2 ? null : points.last.$2 - points.first.$2;
    return ListView.builder(
      padding: pageInset,
      itemCount: keys.length + 1,
      itemBuilder: (context, index) {
        if (index > 0) {
          final key = keys[index - 1];
          final date = DateTime.parse(key);
          return Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Panel(
              onTap: () => add(date),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      keyOf(widget.today) == key
                          ? '今天  ·  ${shortDate(date)}'
                          : longDate(date),
                      style: type(14, color: muted),
                    ),
                  ),
                  Text('${decimal(data.weights[key]!)} kg', style: bold(16)),
                  gap(10),
                  const Icon(Icons.edit_outlined, color: muted, size: 17),
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Panel(
              color: pine,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text('最近体重', style: bold(15, white)),
                      const Spacer(),
                      if (keys.isNotEmpty)
                        Text(
                          longDate(DateTime.parse(keys.first)),
                          style: type(13, color: white),
                        ),
                    ],
                  ),
                  gap(7),
                  Text.rich(
                    TextSpan(
                      text: kg == null ? '—' : decimal(kg),
                      style: bold(41, white),
                      children: [TextSpan(text: '  kg', style: bold(18, lime))],
                    ),
                  ),
                  gap(14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: lime,
                      foregroundColor: ink,
                    ),
                    onPressed: add,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('记录体重'),
                  ),
                ],
              ),
            ),
            gap(14),
            PhotoPanel(album, widget.now),
            gap(14),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(
                    '体重趋势',
                    action: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: period,
                        style: bold(14, pine),
                        borderRadius: BorderRadius.circular(14),
                        items: const [
                          DropdownMenuItem(value: 30, child: Text('近 30 天')),
                          DropdownMenuItem(value: 90, child: Text('近 90 天')),
                          DropdownMenuItem(value: 0, child: Text('全部记录')),
                        ],
                        onChanged: (v) => setState(() => period = v!),
                      ),
                    ),
                  ),
                  if (points.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Center(
                        child: Column(
                          children: [
                            const BadgeIcon(Icons.show_chart_rounded, size: 53),
                            gap(10),
                            Text(
                              keys.isEmpty ? '记下第一次测量，开始绘制曲线' : '这段时间没有记录',
                              style: type(14, color: muted),
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    Text(
                      diff == null
                          ? '再记录一天就能看见变化'
                          : '区间变化   ${diff > 0 ? '+' : ''}${decimal(diff)} kg',
                      style: type(13, color: muted),
                    ),
                    gap(14),
                    _TrendChart(points, data.weights, key: ValueKey(period)),
                  ],
                ],
              ),
            ),
            gap(14),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(
                    '身体质量指数',
                    action: TextButton(
                      onPressed: () =>
                          openSettings(context, widget.journal, widget.today),
                      child: Text(
                        p.height == null
                            ? '设置身高'
                            : '${decimal(p.height!)} cm ›',
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        'BMI  ${bmi == null ? '—' : bmi.toStringAsFixed(2)}',
                        style: bold(23, pine),
                      ),
                      gap(10),
                      if (category != null) Tag(category),
                    ],
                  ),
                  gap(8),
                  Text(
                    p.height == null
                        ? '填写身高后，用最新体重计算 BMI。'
                        : kg == null
                        ? '记录体重后即可查看 BMI。'
                        : p.adult
                        ? '采用 CDC 20 岁及以上成人范围，仅供筛查，不能区分肌肉与脂肪。'
                        : '未启用成人分类。儿童和青少年需结合年龄、性别和生长曲线评估。',
                    style: type(13, color: muted, height: 1.55),
                  ),
                  if (bmi != null && p.adult) ...[
                    gap(10),
                    Text(
                      '偏低 ＜ 18.5　健康 18.5 至不足 25\n超重 25 至不足 30　肥胖 ≥ 30',
                      style: type(12, color: pine, height: 1.7),
                    ),
                  ],
                ],
              ),
            ),
            gap(20),
            Heading(
              '测量记录',
              action: Text('共 ${keys.length} 条', style: type(13, color: muted)),
            ),
            if (keys.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('还没有体重记录', style: type(14, color: muted)),
              ),
          ],
        );
      },
    );
  }
}

class _WeightEditor extends StatefulWidget {
  const _WeightEditor(this.journal, this.now, this.initial);
  final Journal journal;
  final DateTime Function() now;
  final DateTime? initial;
  @override
  State<_WeightEditor> createState() => _WeightEditorState();
}

class _WeightEditorState extends State<_WeightEditor> {
  late DateTime date = widget.initial ?? weightDay(widget.now());
  late bool explicitDate = widget.initial != null;
  double? get existing => widget.journal.data.weights[keyOf(date)];
  final input = TextEditingController();
  String? error;
  @override
  void initState() {
    super.initState();
    prefill();
  }

  void prefill() {
    input.text = existing == null ? '' : decimal(existing!);
    error = null;
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save(double? kg) async {
    final actual = weightDay(widget.now());
    var target = date;
    if (kg != null && !explicitDate && actual != date) {
      final replace = widget.journal.data.weights.containsKey(keyOf(actual));
      if (!await confirm(
            context,
            '体重记录日期已切换',
            '现在应记入${longDate(actual)}。${replace ? '该日已有记录，保存会覆盖原值。' : ''}可取消后点日期自行选择。',
            '记入${shortDate(actual)}',
          ) ||
          !mounted) {
        return;
      }
      target = actual;
    }
    if (await persist(context, () => widget.journal.saveWeight(target, kg)) &&
        mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Sheet(existing == null ? '记录体重' : '编辑体重', [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const BadgeIcon(Icons.calendar_today_outlined),
          title: Text(longDate(date)),
          trailing: const Icon(Icons.expand_more_rounded),
          onTap: () async {
            FocusScope.of(context).unfocus();
            final current = weightDay(widget.now());
            final selected = await showDatePicker(
              context: context,
              initialDate: date,
              firstDate: firstDay,
              lastDate: date.isAfter(current) ? date : current,
              currentDate: current,
            );
            if (selected != null && mounted) {
              explicitDate = true;
              if (selected == date) return;
              setState(() {
                date = selected;
                prefill();
              });
            }
          },
        ),
        gap(14),
        TextField(
          controller: input,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '体重',
            suffixText: 'kg',
            errorText: error,
          ),
          style: bold(24),
        ),
        gap(10),
        Text(
          existing == null
              ? '每天凌晨 4 点切换日期，之前的测量默认记入前一天。'
              : '保存会更新${shortDate(date)}的测量结果。每天凌晨 4 点切换日期。',
          style: type(13, color: muted),
        ),
        gap(20),
        SaveButton('保存体重', () async {
          final value = measure(input.text);
          if (value == null) {
            setState(() => error = '请输入大于 0 且不超过 600 的数值，最多两位小数');
            return;
          }
          await save(value);
        }),
        if (existing != null)
          TextButton(
            onPressed: () async {
              if (await confirm(
                    context,
                    '删除这条体重记录？',
                    '${longDate(date)} · ${decimal(existing!)} kg',
                    '删除',
                  ) &&
                  mounted) {
                await save(null);
              }
            },
            child: Text('删除记录', style: bold(14, danger)),
          ),
      ]);
}

class _TrendChart extends StatefulWidget {
  const _TrendChart(this.points, this.weights, {super.key});
  final List<(DateTime, double)> points;
  final Map<String, double> weights;

  @override
  State<_TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<_TrendChart> {
  DateTime? selected;

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final index = points.indexWhere((p) => p.$1 == selected);
    void select(int i) {
      setState(() => selected = points[i].$1);
      if (index >= 0) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: const Duration(milliseconds: 180),
          );
        }
      });
    }

    Widget detail() {
      final (date, kg) = points[index];
      final previous = widget.weights[keyOf(dayOf(date, -1))];
      final delta = previous == null ? null : kg - previous;
      return Material(
        color: mint,
        borderRadius: BorderRadius.circular(16),
        child: Row(
          children: [
            IconButton(
              tooltip: '上一条测量',
              onPressed: index > 0 ? () => select(index - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    children: [
                      Text(longDate(date), style: type(13, color: muted)),
                      Text('${decimal(kg)} kg', style: bold(19, pine)),
                      Text(
                        delta == null
                            ? '前一天无记录'
                            : delta == 0
                            ? '与前一天持平'
                            : '较前一天 ${delta > 0 ? '+' : ''}${decimal(delta)} kg',
                        style: type(13, color: pine),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: '下一条测量',
              onPressed: index < points.length - 1
                  ? () => select(index + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, 136);
            final plot = _Trend(points, size, index);
            void pick(Offset tap) {
              var best = double.infinity;
              var nearest = 0;
              for (final (i, point) in plot.coords.indexed) {
                final distance = (point - tap).distanceSquared;
                if (distance < best) {
                  best = distance;
                  nearest = i;
                }
              }
              if (nearest != index) select(nearest);
            }

            return GestureDetector(
              key: const ValueKey('weight-trend'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (e) => pick(e.localPosition),
              onHorizontalDragUpdate: (e) => pick(e.localPosition),
              child: CustomPaint(size: size, painter: plot),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.only(left: 46),
          child: Row(
            mainAxisAlignment: points.length == 1
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            children: [
              for (final d in [
                points.first.$1,
                if (points.length > 1) points.last.$1,
              ])
                Text(
                  points.first.$1.year == points.last.$1.year
                      ? shortDate(d)
                      : keyOf(d),
                  style: type(11, color: muted),
                ),
            ],
          ),
        ),
        gap(10),
        if (index >= 0)
          detail()
        else
          Text(
            '轻点曲线上的圆点查看当日记录',
            style: type(12, color: muted),
            textAlign: TextAlign.center,
          ),
      ],
    );
  }
}

class _Trend extends CustomPainter {
  static const left = 48.0;
  late final double top, bottom, width, height;
  late final List<Offset> coords;
  final int selected;

  _Trend(List<(DateTime, double)> points, Size size, this.selected) {
    final values = points.map((p) => p.$2);
    final hi = values.reduce(math.max), lo = values.reduce(math.min);
    final padding = math.max((hi - lo) * .18, .5);
    top = hi + padding;
    bottom = math.max(0.0, lo - padding);
    width = size.width - left - 6;
    height = size.height - 20;
    final day0 = dayNumber(points.first.$1);
    final days = dayNumber(points.last.$1) - day0;
    coords = [
      for (final (date, kg) in points)
        Offset(
          left + (days == 0 ? 0.5 : (dayNumber(date) - day0) / days) * width,
          10 + (top - kg) / (top - bottom) * height,
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = line;
    for (var i = 0; i <= 2; i++) {
      final y = 10 + height * i / 2;
      canvas.drawLine(Offset(left, y), Offset(left + width, y), paint);
      final label = TextPainter(
        text: TextSpan(
          text: (top - (top - bottom) * i / 2).toStringAsFixed(1),
          style: type(11, color: muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(0, y - label.height / 2));
    }
    if (coords.length > 1) {
      final curve = Path()..addPolygon(coords, false);
      final area = Path.from(curve)
        ..lineTo(coords.last.dx, height + 10)
        ..lineTo(left, height + 10)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x5559ba86), Color(0x0359ba86)],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        curve,
        Paint()
          ..color = pine
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeJoin = StrokeJoin.round,
      );
    }
    final radius = coords.length > 32 ? 2.6 : 4.0;
    for (final point in coords) {
      canvas.drawCircle(point, radius, paint..color = pine);
      canvas.drawCircle(point, radius * .48, paint..color = white);
    }
    if (selected >= 0) {
      final point = coords[selected];
      canvas.drawCircle(point, 10, paint..color = const Color(0x33115744));
      canvas.drawCircle(point, 6, paint..color = pine);
      canvas.drawCircle(point, 3.5, paint..color = lime);
    }
  }

  @override
  bool shouldRepaint(_Trend old) => true;
}
