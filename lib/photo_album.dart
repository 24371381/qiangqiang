import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'model.dart';

// The private filename doubles as the index. A single rename commits the
// original bytes and their display date together. No image data enters JSON.
class BodyPhoto {
  BodyPhoto(this.file, this.date, this.name, this.taken, this.added, this.size);
  final File file;
  final DateTime date;
  final String name;
  final int taken, added;
  final Size size;

  static BodyPhoto parse(File file, {DateTime? pendingDay}) {
    final filename = file.uri.pathSegments.last;
    final date = pendingDay ?? DateTime.parse(filename.substring(0, 10));
    final name = pendingDay == null ? filename.substring(11) : filename;
    final parts = name.split('_');
    final dimensions = parts[2].split('x');
    return BodyPhoto(
      file,
      date,
      name,
      int.parse(parts[0]),
      int.parse(parts[1]),
      Size(double.parse(dimensions.first), double.parse(dimensions.last)),
    );
  }

  static int newest(BodyPhoto a, BodyPhoto b) {
    final day = b.date.compareTo(a.date);
    if (day != 0) return day;
    final time = b.taken.compareTo(a.taken);
    return time != 0 ? time : b.added.compareTo(a.added);
  }
}

class PhotoAlbum extends ChangeNotifier {
  static const channel = MethodChannel('qiangqiang/photos');
  final photos = <BodyPhoto>[];
  final Directory? directory;
  PhotoAlbum({this.directory});
  bool busy = false, failed = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<Directory> _root() async =>
      directory ??
      Directory((await channel.invokeMethod<String>('directory'))!);

  Future<void> load() async {
    if (busy || (directory == null && !Platform.isAndroid)) return;
    busy = true;
    try {
      final root = await _root();
      final items = <BodyPhoto>[];
      if (await root.exists()) {
        await for (final entry in root.list(followLinks: false)) {
          if (entry is File && entry.path.endsWith('.img')) {
            items.add(BodyPhoto.parse(entry));
          }
        }
      }
      photos
        ..clear()
        ..addAll(items)
        ..sort(BodyPhoto.newest);
      failed = false;
    } catch (_) {
      failed = true;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _change(Future<void> Function() action) async {
    if (busy) throw StateError('Photo operation in progress');
    busy = true;
    notifyListeners();
    try {
      await action();
    } finally {
      busy = false;
      photos.sort(BodyPhoto.newest);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> addPhotos(
    DateTime Function() now,
    Future<DateTime?> Function(List<BodyPhoto>) choose,
  ) => _change(() async {
    final paths = await channel.invokeListMethod<String>('pick');
    if (paths == null || paths.isEmpty) return;
    try {
      final day = weightDay(now());
      final pending = [
        for (final path in paths) BodyPhoto.parse(File(path), pendingDay: day),
      ];
      final selected = await choose(pending);
      if (selected == null) return;
      final root = await _root();
      await root.create(recursive: true);
      for (final photo in pending) {
        photos.add(await _move(photo, root, selected));
      }
    } finally {
      for (final path in paths) {
        final staged = File(path);
        if (await staged.exists()) await staged.delete();
      }
    }
  });

  Future<BodyPhoto> _move(BodyPhoto photo, Directory root, DateTime day) async {
    final file = await photo.file.rename(
      '${root.path}/${keyOf(day)}_${photo.name}',
    );
    return BodyPhoto.parse(file);
  }

  Future<void> redate(BodyPhoto photo, DateTime day) => _change(() async {
    if (day == photo.date) return;
    final index = photos.indexOf(photo);
    photos[index] = await _move(photo, photo.file.parent, day);
  });

  Future<void> remove(BodyPhoto photo) => _change(() async {
    await photo.file.delete();
    photos.remove(photo);
  });
}
