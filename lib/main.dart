import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'calendar.dart';
import 'library.dart';
import 'journal.dart';
import 'model.dart';
import 'settings.dart';
import 'training.dart';
import 'ui.dart';
import 'update_ui.dart';
import 'updates.dart';
import 'weight.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(UpdateScope(controller: UpdateController(), child: const QiangApp()));
}

class QiangApp extends StatelessWidget {
  const QiangApp({super.key, this.journal, this.now});
  final Journal? journal;
  final DateTime Function()? now;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '强强',
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: journal == null
          ? const _Startup()
          : Home(journal!, now ?? DateTime.now),
    ),
  );
}

class _Startup extends StatefulWidget {
  const _Startup();
  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  Future<Journal> future = Journal.open();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasData) return Home(snapshot.requireData, DateTime.now);
      return Scaffold(
        body: Center(
          child: snapshot.hasError
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('暂时无法读取本地记录', style: bold(20)),
                    gap(8),
                    const Text('请检查可用空间。原始数据已保留。'),
                    gap(16),
                    FilledButton(
                      onPressed: () => setState(() => future = Journal.open()),
                      child: const Text('重新读取'),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}

class Home extends StatefulWidget {
  const Home(this.journal, this.now, {super.key});
  final Journal journal;
  final DateTime Function() now;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int index = 0;
  late DateTime today, weighDay;
  Timer? timer;
  Release? pendingUpdate;
  static const tabs = [
    ('日历', Icons.calendar_month_rounded, Icons.calendar_month_outlined),
    ('计划', Icons.fitness_center_rounded, Icons.fitness_center_outlined),
    ('动作', Icons.grid_view_rounded, Icons.grid_view_outlined),
    ('身体', Icons.monitor_weight_rounded, Icons.monitor_weight_outlined),
  ];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = widget.now();
    today = dayOf(now);
    weighDay = weightDay(now);
    _resetDay();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
  }

  Future<void> _checkUpdate() async {
    if (!mounted) return;
    final updates = UpdateScope.of(context);
    if (updates == null) return;
    final release = await updates.check();
    if (!mounted) return;
    pendingUpdate = release ?? pendingUpdate;
    final pending = pendingUpdate;
    if (pending == null ||
        !updates.shouldPrompt ||
        updates.available != pending) {
      return;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    pendingUpdate = null;
    await showUpdate(context, updates, pending);
  }

  void _resetDay() {
    final now = widget.now();
    final calendar = dayOf(now), measurement = weightDay(now);
    if (today != calendar || weighDay != measurement) {
      setState(() {
        today = calendar;
        weighDay = measurement;
      });
    }
    final next = now.hour < weighInHour
        ? DateTime(now.year, now.month, now.day, weighInHour)
        : dayOf(now, 1);
    timer?.cancel();
    timer = Timer(next.difference(now), _resetDay);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resetDay();
      unawaited(_checkUpdate());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (today.isBefore(firstDay)) {
      return const Scaffold(body: Center(child: Text('记录从 2026 年开始，请检查手机日期')));
    }
    final journal = widget.journal;
    return ListenableBuilder(
      listenable: journal,
      builder: (context, child) {
        final profile = journal.data.profile;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 14, 8),
                      child: Row(
                        children: [
                          if (index == 0) ...[
                            const BadgeIcon(
                              Icons.fitness_center_rounded,
                              bg: lime,
                              fg: ink,
                              size: 36,
                            ),
                            gap(9),
                            Text('强强', style: bold(25)),
                          ] else
                            Text(
                              ['', '训练计划', '动作库', '身体记录'][index],
                              style: bold(25),
                            ),
                          gap(10),
                          Expanded(
                            child: index == 0
                                ? Text(
                                    profile.name.isEmpty
                                        ? '${shortDate(today)}  ${weekday(today)}'
                                        : '你好，${profile.name}',
                                    textAlign: TextAlign.end,
                                    style: type(13, color: muted),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          gap(6),
                          IconButton(
                            tooltip: '个人设置',
                            onPressed: () =>
                                openSettings(context, journal, today),
                            icon: const Icon(
                              Icons.settings_outlined,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: index,
                        children: [
                          CalendarPage(journal, today),
                          TrainingPage(journal, today),
                          LibraryPage(journal),
                          WeightPage(journal, today, weighDay, widget.now),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: const BoxDecoration(
              color: white,
              border: Border(top: BorderSide(color: line)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  for (final (i, tab) in tabs.indexed)
                    Expanded(
                      child: Semantics(
                        selected: index == i,
                        button: true,
                        child: InkWell(
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            setState(() => index = i);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 170),
                                  width: 53,
                                  height: 31,
                                  decoration: BoxDecoration(
                                    color: index == i
                                        ? lime
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(
                                    index == i ? tab.$2 : tab.$3,
                                    color: index == i ? ink : muted,
                                    size: 23,
                                  ),
                                ),
                                gap(2),
                                Text(
                                  tab.$1,
                                  style: bold(12, index == i ? pine : muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
