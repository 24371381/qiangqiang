import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ui.dart';
import 'updates.dart';

class UpdateScope extends InheritedWidget {
  const UpdateScope({
    super.key,
    required this.controller,
    required super.child,
  });
  final UpdateController controller;
  static UpdateController? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<UpdateScope>()?.controller;
  @override
  bool updateShouldNotify(UpdateScope oldWidget) =>
      oldWidget.controller != controller;
}

Future<void> _open(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } on Exception {
    /* No browser available. */
  }
  if (context.mounted) toast(context, '无法打开链接，请检查浏览器设置');
}

class _TransferControl extends StatelessWidget {
  const _TransferControl(this.c, this.release);
  final UpdateController c;
  final Release release;
  Future<void> install(BuildContext context) async {
    try {
      if (!await c.install() && context.mounted) {
        toast(context, '若允许从强强安装应用，请返回后再次点击安装');
      }
    } catch (_) {
      if (context.mounted) toast(context, '无法启动安装，请重新校验安装包或查看发布页');
    }
  }

  @override
  Widget build(BuildContext context) {
    final patch = release.patches[c.version];
    final downloading =
        c.transfer == Transfer.patch || c.transfer == Transfer.full;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.status.isNotEmpty) ...[
          Text(
            c.status +
                (downloading
                    ? '  ${(100 * c.progress).toStringAsFixed(0)}%'
                    : ''),
            style: type(
              14,
              color: c.transfer == Transfer.failed ? danger : pine,
            ),
          ),
          gap(10),
        ],
        if (c.busy) ...[
          LinearProgressIndicator(
            value: downloading ? c.progress : null,
            borderRadius: BorderRadius.circular(5),
          ),
          TextButton(onPressed: c.cancel, child: const Text('取消更新')),
        ] else if (c.ready) ...[
          Text(
            '由 Android 系统确认安装。若系统要求授权，可在设置中允许从强强安装，再返回点安装。',
            style: type(13, color: muted, height: 1.55),
          ),
          gap(10),
          SaveButton(
            '安装新版',
            () => install(context),
            icon: Icons.system_update_rounded,
          ),
        ] else ...[
          Text(
            patch == null
                ? '将下载 ${release.apk.mb} MB 完整包。'
                : '优先下载 ${patch.asset.mb} MB 增量包。如合并或校验失败，将自动改下 ${release.apk.mb} MB 完整包。',
            style: type(13, color: muted, height: 1.55),
          ),
          gap(10),
          FilledButton.icon(
            onPressed: c.checking ? null : () => c.prepare(),
            icon: const Icon(Icons.download_rounded),
            label: Text(c.transfer == Transfer.failed ? '重新下载' : '下载更新'),
          ),
        ],
      ],
    );
  }
}

Future<void> showUpdate(
  BuildContext context,
  UpdateController updates,
  Release release,
) {
  return showPanel<void>(
    context,
    Builder(
      builder: (sheet) => Sheet('发现新版本  v${release.version}', [
        Row(
          children: [
            const BadgeIcon(Icons.system_update_rounded, bg: lime, fg: ink),
            gap(12),
            Expanded(
              child: Text(
                '当前版本 v${updates.version}　·　${release.apk.mb} MB',
                style: type(14, color: muted),
              ),
            ),
          ],
        ),
        gap(16),
        if (release.notes.isNotEmpty) ...[
          Text('更新内容', style: bold(16)),
          gap(6),
          Text(release.notes, style: type(15, height: 1.6)),
          gap(16),
        ],
        ListenableBuilder(
          listenable: updates,
          builder: (_, _) => _TransferControl(updates, release),
        ),
        TextButton(
          onPressed: () => _open(sheet, release.page),
          child: const Text('在 GitHub 查看发布页'),
        ),
        const Divider(),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () async {
                if (await persist(sheet, () => updates.skip(release)) &&
                    sheet.mounted) {
                  Navigator.pop(sheet);
                }
              },
              child: const Text('跳过此版本'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheet),
              child: const Text('稍后再说'),
            ),
          ],
        ),
      ]),
    ),
  );
}

class UpdatePanel extends StatelessWidget {
  const UpdatePanel(this.c, {super.key});
  final UpdateController c;
  Future<void> manual(BuildContext context) async {
    final release = await c.check(manual: true);
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (release != null) {
      await showUpdate(context, c, release);
    } else if (c.result == UpdateResult.current) {
      toast(context, '已是最新版本');
    } else if (c.result == UpdateResult.failed) {
      toast(context, '暂时无法获取可信的更新信息，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final status = switch (c.result) {
        UpdateResult.idle => 'GitHub Releases',
        UpdateResult.checking => '正在检查…',
        UpdateResult.current => '已是最新版本',
        UpdateResult.available => '发现新版本 v${c.available!.version}',
        UpdateResult.failed => '检查失败，可稍后重试或查看发布页',
      };
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Heading('关于应用'),
            gap(14),
            Row(
              children: [
                const BadgeIcon(
                  Icons.fitness_center_rounded,
                  bg: lime,
                  fg: ink,
                ),
                gap(10),
                Expanded(child: Text('强强', style: bold(18))),
                Tag(c.version == null ? '读取版本中' : 'v${c.version}'),
              ],
            ),
            gap(14),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('检查更新', style: bold(15)),
              subtitle: Text(status, style: type(13, color: muted)),
              onTap: c.checking || c.busy ? null : () => manual(context),
              trailing: c.checking
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, color: pine),
            ),
            if (c.result == UpdateResult.available) ...[
              TextButton(
                onPressed: () => showUpdate(context, c, c.available!),
                child: Text(c.busy || c.ready ? c.status : '查看新版详情'),
              ),
              if (c.busy)
                LinearProgressIndicator(
                  value: c.progress == 0 ? null : c.progress,
                ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('更新日志', style: bold(15)),
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () => _open(
                context,
                latestPage.replace(
                  path: latestPage.path.replaceFirst('/latest', ''),
                ),
              ),
            ),
            const Divider(),
            gap(6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: c.automatic,
              onChanged: c.version == null
                  ? null
                  : (v) => persist(context, () => c.setAutomatic(v)),
              title: Text('启动时自动检查更新', style: bold(15)),
              subtitle: Text(
                '启动或回到前台时每天一次，不上传健身数据。',
                style: type(13, color: muted, height: 1.5),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: c.wifiOnly,
              onChanged: c.version == null || !c.automatic
                  ? null
                  : (v) => persist(context, () => c.setWifiOnly(v)),
              title: Text('仅 Wi-Fi 自动下载', style: bold(15)),
              subtitle: Text(
                '关闭时仅提示。安装始终由你确认。',
                style: type(13, color: muted, height: 1.5),
              ),
            ),
          ],
        ),
      );
    },
  );
}
