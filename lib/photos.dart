import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';
import 'photo_album.dart';
import 'photo_pager.dart';
import 'ui.dart';

Future<DateTime?> _chooseDay(
  BuildContext context,
  DateTime date,
  DateTime now,
) {
  final today = dayOf(now);
  return showDatePicker(
    context: context,
    initialDate: date,
    firstDate: DateTime(1900),
    lastDate: date.isAfter(today) ? date : today,
    currentDate: weightDay(now),
  );
}

class PhotoPanel extends StatelessWidget {
  const PhotoPanel(this.album, this.now, {super.key});
  final PhotoAlbum album;
  final DateTime Function() now;

  Future<void> add(BuildContext context) async {
    try {
      await album.addPhotos(now, (items) async {
        if (!context.mounted) return null;
        DateTime? manual;
        return showPanel<DateTime>(
          context,
          StatefulBuilder(
            builder: (context, refresh) {
              final date = manual ?? weightDay(now());
              return Sheet('添加照片', [
                SizedBox(
                  height: 116,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => gap(8),
                    itemBuilder: (context, i) =>
                        SizedBox(width: 96, child: _Thumb(items[i])),
                  ),
                ),
                gap(12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const BadgeIcon(Icons.calendar_today_outlined),
                  title: Text(longDate(date)),
                  subtitle: Text(manual == null ? '默认日期 · 凌晨 4 点换日' : '已指定日期'),
                  trailing: const Icon(Icons.expand_more_rounded),
                  onTap: () async {
                    final day = await _chooseDay(context, date, now());
                    if (context.mounted && day != null) {
                      refresh(() => manual = day);
                    }
                  },
                ),
                gap(8),
                Text(
                  '所有选中照片使用同一日期，保存后可单独修改。照片只保存在本机，不含在 JSON 备份中，请保留原图。',
                  style: type(13, color: muted, height: 1.5),
                ),
                gap(16),
                FilledButton(
                  onPressed: () async {
                    final target = manual ?? weightDay(now());
                    if (date != target &&
                        !await confirm(
                          context,
                          '照片日期已切换',
                          '现在已过凌晨 4 点，默认记入${longDate(target)}。可取消后自行选择日期。',
                          '记入${shortDate(target)}',
                        )) {
                      if (context.mounted) refresh(() {});
                      return;
                    }
                    if (context.mounted) Navigator.pop(context, target);
                  },
                  child: Text('保存 ${items.length} 张照片'),
                ),
              ]);
            },
          ),
        );
      });
    } on PlatformException catch (e) {
      if (context.mounted) {
        toast(context, switch (e.code) {
          'count' => '一次可选 1 至 30 张照片',
          'picker' => '无法打开系统图片选择器',
          _ => '读取失败，请检查照片格式、剩余空间和大小（单张不超过 64 MB）',
        });
      }
    } catch (_) {
      if (context.mounted) toast(context, '未能保存全部照片，请检查剩余空间后重试');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: album,
    builder: (context, _) {
      final photos = album.photos;
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Heading(
              '体形照片',
              action: TextButton.icon(
                onPressed: album.busy || album.failed
                    ? null
                    : () => add(context),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
                label: const Text('添加照片'),
              ),
            ),
            if (album.failed)
              TextButton(
                onPressed: album.load,
                child: const Text('读取照片失败，点此重试'),
              )
            else if (photos.isEmpty)
              Text('用照片记录变化 · 仅保存在本机', style: type(13, color: muted))
            else ...[
              gap(6),
              SizedBox(
                height: 122,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, _) => gap(9),
                  itemBuilder: (context, i) => SizedBox(
                    width: 98,
                    child: _Thumb(
                      photos[i],
                      open: () => _open(context, album, now, i),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => _Grid(album, now)),
                  ),
                  child: Text('查看全部 ${photos.length} 张 ›'),
                ),
              ),
            ],
            if (album.busy) const LinearProgressIndicator(minHeight: 2),
          ],
        ),
      );
    },
  );
}

class _Thumb extends StatelessWidget {
  const _Thumb(this.photo, {this.open});
  final BodyPhoto photo;
  final VoidCallback? open;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Material(
      color: mint,
      child: InkWell(
        onTap: open,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: photoImage(photo, 440),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.broken_image_outlined),
            ),
            if (open != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(2, 18, 2, 6),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(keyOf(photo.date), style: bold(12, white)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

void _open(
  BuildContext context,
  PhotoAlbum album,
  DateTime Function() now,
  int index,
) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => _Viewer(album, now, index)),
  );
}

class _Grid extends StatelessWidget {
  const _Grid(this.album, this.now);
  final PhotoAlbum album;
  final DateTime Function() now;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('体形照片')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: album,
        builder: (context, _) => album.photos.isEmpty
            ? const Center(child: Text('还没有照片'))
            : GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 160,
                  childAspectRatio: .8,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemCount: album.photos.length,
                itemBuilder: (context, index) => _Thumb(
                  album.photos[index],
                  open: () => _open(context, album, now, index),
                ),
              ),
      ),
    ),
  );
}

class _Viewer extends StatefulWidget {
  const _Viewer(this.album, this.now, this.index);
  final PhotoAlbum album;
  final DateTime Function() now;
  final int index;
  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  late int index = widget.index;
  bool controls = true;
  List<BodyPhoto> get items => widget.album.photos;

  Future<void> edit(BodyPhoto photo) async {
    final day = await _chooseDay(context, photo.date, widget.now());
    if (day == null || !mounted) return;
    if (await persist(context, () => widget.album.redate(photo, day)) &&
        mounted) {
      setState(() => index = items.indexWhere((p) => p.name == photo.name));
    }
  }

  Future<void> remove(BodyPhoto photo) async {
    if (!await confirm(context, '删除这张照片？', '仅删除强强内的副本，手机相册原图不受影响。', '删除') ||
        !mounted) {
      return;
    }
    if (!await persist(context, () => widget.album.remove(photo)) || !mounted) {
      return;
    }
    if (items.isEmpty) {
      Navigator.pop(context);
    } else {
      setState(() => index = index.clamp(0, items.length - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final photo = items[index];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            PhotoPager(
              key: ValueKey(photo.file.path),
              items: items,
              index: index,
              onChanged: (i) => setState(() => index = i),
              onTap: () => setState(() => controls = !controls),
            ),
            if (controls)
              Align(
                alignment: Alignment.topCenter,
                child: ColoredBox(
                  color: Colors.black54,
                  child: SafeArea(
                    bottom: false,
                    child: IconTheme(
                      data: const IconThemeData(color: white),
                      child: Row(
                        children: [
                          const BackButton(color: white),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  longDate(photo.date),
                                  style: bold(16, white),
                                ),
                                Text(
                                  '${index + 1} / ${items.length}',
                                  style: type(12, color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '修改照片日期',
                            onPressed: () => edit(photo),
                            icon: const Icon(Icons.edit_calendar_outlined),
                          ),
                          IconButton(
                            tooltip: '删除照片',
                            onPressed: () => remove(photo),
                            icon: const Icon(Icons.delete_outline_rounded),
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
    );
  }
}
