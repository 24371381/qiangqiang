import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'journal.dart';
import 'mascot.dart';
import 'model.dart';
import 'training.dart';
import 'ui.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage(this.journal, this.today, {super.key});
  final Journal journal;
  final DateTime today;
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime month = monthOf(widget.today);
  @override
  void didUpdateWidget(CalendarPage old) {
    super.didUpdateWidget(old);
    if (month == monthOf(old.today) || month.isAfter(widget.today)) {
      month = monthOf(widget.today);
    }
  }

  void change(int offset) {
    final next = monthOf(month, offset);
    if (!next.isBefore(firstDay) && !next.isAfter(widget.today)) {
      setState(() => month = next);
    }
  }

  Future<void> jump() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: month,
      firstDate: firstDay,
      lastDate: widget.today,
      helpText: '选择想查看的日期',
      currentDate: widget.today,
    );
    if (chosen != null && mounted) {
      setState(() => month = monthOf(chosen));
      await editDay(context, widget.journal, chosen, widget.today);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today, data = widget.journal.data;
    final current = month == monthOf(today);
    final leading = month.weekday - 1,
        end = DateTime(month.year, month.month + 1, 0).day;
    final rows = ((leading + end) / 7).ceil();
    final entry = data.days[keyOf(today)];
    return ListView(
      padding: pageInset,
      children: [
        _Today(
          widget.journal,
          today,
          onMarked: () => setState(() => month = monthOf(today)),
        ),
        gap(14),
        Panel(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: jump,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Row(
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${month.year}年${month.month}月',
                                  style: bold(20),
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.arrow_drop_down_rounded,
                              color: muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!current)
                    TextButton(
                      onPressed: () => setState(() => month = monthOf(today)),
                      child: const Text('本月'),
                    ),
                  IconButton(
                    tooltip: '上个月',
                    onPressed: month == firstDay ? null : () => change(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    tooltip: '下个月',
                    onPressed: current ? null : () => change(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragEnd: (v) {
                  final speed = v.primaryVelocity ?? 0;
                  if (speed.abs() > 120) change(speed > 0 ? -1 : 1);
                },
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (final s in '一二三四五六日'.split(''))
                          Expanded(
                            child: Center(
                              child: Text(s, style: type(13, color: muted)),
                            ),
                          ),
                      ],
                    ),
                    gap(6),
                    for (var r = 0; r < rows; r++)
                      Row(
                        children: [
                          for (var c = 0; c < 7; c++)
                            Expanded(
                              child: Builder(
                                builder: (context) {
                                  final number = r * 7 + c - leading + 1;
                                  if (number < 1 || number > end) {
                                    return const SizedBox.shrink();
                                  }
                                  final d = DateTime(
                                    month.year,
                                    month.month,
                                    number,
                                  );
                                  return _DayCell(
                                    d,
                                    today,
                                    data.days.containsKey(keyOf(d)),
                                    () => editDay(
                                      context,
                                      widget.journal,
                                      d,
                                      today,
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              gap(10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.check_circle_rounded, size: 15, color: pine),
                  gap(5),
                  Text('已训练', style: type(12, color: muted)),
                  gap(20),
                  const Icon(
                    Icons.radio_button_unchecked,
                    size: 15,
                    color: pine,
                  ),
                  gap(5),
                  Text('今天', style: type(12, color: muted)),
                  gap(20),
                  Flexible(
                    child: Text('点日期补记', style: type(12, color: muted)),
                  ),
                ],
              ),
              gap(15),
              const Divider(),
              gap(15),
              Row(
                children: [
                  _Stat(
                    data.count(month),
                    current ? '本月训练' : '${month.month}月训练',
                    '次',
                  ),
                  Container(width: 1, height: 32, color: line),
                  _Stat(
                    data.count(month, year: true),
                    month.year == today.year ? '今年训练' : '${month.year} 年',
                    '次',
                  ),
                  Container(width: 1, height: 32, color: line),
                  _Stat(data.streak(today), '当前连练', '天'),
                ],
              ),
            ],
          ),
        ),
        gap(14),
        Panel(
          onTap: () => editDay(context, widget.journal, today, today),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const BadgeIcon(Icons.edit_note_rounded),
              gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry?.routine?.title ?? '今日训练记录',
                      style: bold(16),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    gap(3),
                    Text(
                      entry?.routine != null
                          ? '${entry!.routine!.moves.length} 个动作 · ${entry.routine!.sets} 组'
                          : (entry?.note.isNotEmpty == true
                                ? entry!.note
                                : '选择计划、添加动作或写点感受'),
                      style: type(13, color: muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: muted),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.n, this.label, this.unit);
  final int n;
  final String label, unit;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text.rich(
          TextSpan(
            style: bold(24),
            text: '$n',
            children: [
              TextSpan(
                text: ' $unit',
                style: type(12, color: muted),
              ),
            ],
          ),
        ),
        Text(label, style: type(12, color: muted)),
      ],
    ),
  );
}

class _DayCell extends StatelessWidget {
  const _DayCell(this.date, this.today, this.marked, this.open);
  final DateTime date, today;
  final bool marked;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final disabled = date.isAfter(today), now = date == today;
    return Semantics(
      button: true,
      enabled: !disabled,
      excludeSemantics: true,
      onTap: disabled ? null : open,
      label: '${longDate(date)}${now ? '，今天' : ''}${marked ? '，已训练' : ''}',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: disabled ? null : open,
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: marked ? pine : (now ? lime : null),
                border: now ? Border.all(color: pine, width: 1.7) : null,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: marked ? 6 : 0),
                    child: FittedBox(
                      child: Text(
                        '${date.day}',
                        style: type(
                          15.5,
                          color: disabled
                              ? const Color(0xffb6bfb9)
                              : marked
                              ? white
                              : ink,
                          weight: marked || now
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (marked)
                    const Positioned(
                      bottom: 0,
                      child: Icon(Icons.check_rounded, color: lime, size: 12),
                    ),
                  if (now && marked)
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: lime, width: 1.5),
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
  }
}

class _Today extends StatelessWidget {
  const _Today(this.journal, this.today, {required this.onMarked});
  final Journal journal;
  final DateTime today;
  final VoidCallback onMarked;
  static const quotes = [
    '每一次出发，都算数。',
    '把节奏留给自己。',
    '从熟悉的动作开始。',
    '今天也为自己留点时间。',
    '认真练，也好好休息。',
    '慢慢来，稳稳练。',
    '找到自己的节奏。',
  ];
  @override
  Widget build(BuildContext context) {
    final data = journal.data,
        rest = data.rest(today),
        done = data.days.containsKey(keyOf(today));
    final past = data.previousStreak(today);
    final title = done
        ? '今日已打卡'
        : rest
        ? '今天休息'
        : '今天训练';
    final caption = done
        ? (rest ? '今天原定休息，注意恢复。' : '练完啦，记得放松一下。')
        : rest
        ? '已连练 $past 天，歇一歇吧。'
        : quotes[dayNumber(today) % quotes.length];
    return Panel(
      color: const Color(0xff104e3f),
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth;
          final art = (width * .465).clamp(112.0, 195.0);
          return Stack(
            children: [
              Positioned(
                right: -38,
                top: -24,
                child: Container(
                  width: art * 1.45,
                  height: art * 1.45,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xff195c49),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: art,
                child: CustomPaint(
                  painter: Lifter(rest: rest && !done, done: done),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(19, 18, art - 4, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          rest ? Icons.bedtime_rounded : Icons.bolt_rounded,
                          color: lime,
                          size: 17,
                        ),
                        gap(3),
                        Flexible(
                          child: Text(
                            data.profile.schedule,
                            style: bold(13, lime),
                          ),
                        ),
                      ],
                    ),
                    gap(5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(title, style: bold(29, white)),
                    ),
                    gap(3),
                    Text(
                      caption,
                      style: type(
                        13,
                        color: const Color(0xffd5ece0),
                        height: 1.4,
                      ),
                    ),
                    gap(12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        backgroundColor: lime,
                        foregroundColor: ink,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        textStyle: bold(15),
                      ),
                      onPressed: () async {
                        if (done || rest) {
                          await editDay(context, journal, today, today);
                        } else if (!journal.data.days.containsKey(
                              keyOf(today),
                            ) &&
                            await persist(
                              context,
                              () => journal.saveSession(today, const Session()),
                            ) &&
                            context.mounted) {
                          onMarked();
                          HapticFeedback.lightImpact();
                        }
                      },
                      icon: Icon(
                        done
                            ? Icons.edit_note_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 19,
                      ),
                      label: Text(
                        done
                            ? '查看记录'
                            : rest
                            ? '记录今天'
                            : '训练打卡',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
