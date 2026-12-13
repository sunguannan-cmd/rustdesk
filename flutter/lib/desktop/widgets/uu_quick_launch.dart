uu_quick_launch.dartimport 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../common.dart';
import 'uu_kit.dart';

/// 「快速启动」里的一个条目。
///
/// 实测 UU 的这一块：标题行（左「快速启动」/ 右「应用管理」）+ 5 列图标网格，
/// 最后一格是浅灰圆形的「+ 添加应用」。图标是本机/对端已安装程序的真实图标。
///
/// RustDesk 没有「在被控端拉起某个程序」的接口，所以这里诚实地分两种情况：
///   * 选中「本机」设备：图标点下去真的会 `open -a` 启动那个程序；
///   * 其余设备：只做展示，点了给一句说明，不假装能远程拉起。
class UULaunchApp {
  final String name;
  final String path;

  const UULaunchApp({required this.name, required this.path});

  Map<String, dynamic> toJson() => {'n': name, 'p': path};

  static UULaunchApp? fromJson(dynamic j) {
    if (j is! Map) return null;
    final n = j['n'];
    final p = j['p'];
    if (n is! String || p is! String) return null;
    if (n.isEmpty || p.isEmpty) return null;
    return UULaunchApp(name: n, path: p);
  }
}

class UUQuickLaunch extends StatefulWidget {
  final String peerId;
  final bool online;
  final bool isLocal;

  const UUQuickLaunch({
    Key? key,
    required this.peerId,
    this.online = true,
    this.isLocal = false,
  }) : super(key: key);

  @override
  State<UUQuickLaunch> createState() => _UUQuickLaunchState();
}

class _UUQuickLaunchState extends State<UUQuickLaunch> {
  // 实测：5 列均分；图标 81px @ 预览宽 928 → 缩到 600 时约 52；文字 12。
  static const int _cols = 5;
  static const double _iconSize = 50;
  static const double _gap = 8;

  List<UULaunchApp> _apps = const [];
  final Map<String, String?> _icons = {};

  String get _storeKey => 'uu_quick_launch_${widget.peerId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant UUQuickLaunch old) {
    super.didUpdateWidget(old);
    if (old.peerId != widget.peerId) {
      _apps = const [];
      _load();
    }
  }

  void _load() {
    var list = <UULaunchApp>[];
    try {
      final raw = bind.mainGetLocalOption(key: _storeKey);
      if (raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          list = decoded
              .map(UULaunchApp.fromJson)
              .whereType<UULaunchApp>()
              .toList();
        }
      }
    } catch (e) {
      debugPrint('quick launch load failed: $e');
    }
    if (!mounted) return;
    setState(() => _apps = list);
    _resolveIcons();
  }

  /// 把 .app 里的 .icns 转成 PNG 落到临时目录，好让 Flutter 能画。
  /// sips 是系统自带的，不引入额外依赖；转好的图按路径缓存，重启才会重算。
  Future<void> _resolveIcons() async {
    if (!Platform.isMacOS) return;
    var changed = false;
    for (final app in _apps) {
      if (_icons.containsKey(app.path)) continue;
      _icons[app.path] = await _pngFor(app);
      changed = true;
    }
    if (changed && mounted) setState(() {});
  }

  static Future<String?> _pngFor(UULaunchApp app) async {
    try {
      final res = Directory('${app.path}/Contents/Resources');
      if (!res.existsSync()) return null;
      final icns = res
          .listSync()
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.icns'))
          .toList();
      if (icns.isEmpty) return null;
      final dir = Directory('${Directory.systemTemp.path}/rustdesk-uu-icons');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final dst = '${dir.path}/${app.path.hashCode.abs()}.png';
      if (File(dst).existsSync()) return dst;
      final r = await Process.run(
          '/usr/bin/sips', ['-s', 'format', 'png', '-Z', '128', icns.first.path, '--out', dst]);
      if (r.exitCode == 0 && File(dst).existsSync()) return dst;
    } catch (e) {
      debugPrint('icon extract failed: $e');
    }
    return null;
  }

  Future<void> _persist() async {
    try {
      await bind.mainSetLocalOption(
        key: _storeKey,
        value: jsonEncode(_apps.map((a) => a.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('quick launch save failed: $e');
    }
  }

  void _launch(UULaunchApp app) async {
    if (!widget.isLocal) {
      showToast('该设备未上报应用列表，快速启动仅本机可用');
      return;
    }
    try {
      await Process.run('/usr/bin/open', ['-a', app.path]);
    } catch (e) {
      showToast('打开失败：${app.name}');
      debugPrint('launch failed: $e');
    }
  }

  // ---- 选程序 ----

  static List<UULaunchApp> _installedApps() {
    final dirs = <String>[
      '/Applications',
      '/System/Applications',
      '/System/Applications/Utilities',
      if (Platform.environment['HOME'] != null)
        '${Platform.environment['HOME']}/Applications',
    ];
    final seen = <String>{};
    final out = <UULaunchApp>[];
    for (final d in dirs) {
      final dir = Directory(d);
      if (!dir.existsSync()) continue;
      List<FileSystemEntity> items;
      try {
        items = dir.listSync();
      } catch (_) {
        continue;
      }
      for (final e in items) {
        final p = e.path;
        if (!p.toLowerCase().endsWith('.app')) continue;
        if (!seen.add(p)) continue;
        var name = p.split('/').last;
        if (name.toLowerCase().endsWith('.app')) {
          name = name.substring(0, name.length - 4);
        }
        out.add(UULaunchApp(name: name, path: p));
      }
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  Future<void> _openPicker() async {
    final all = _installedApps();
    final chosen = await showDialog<UULaunchApp>(
      context: context,
      builder: (_) => _AppPickerDialog(apps: all),
    );
    if (chosen == null) return;
    if (_apps.any((a) => a.path == chosen.path)) return;
    setState(() => _apps = [..._apps, chosen]);
    await _persist();
    await _resolveIcons();
  }

  Future<void> _openManage() async {
    final removed = await showDialog<List<UULaunchApp>>(
      context: context,
      builder: (_) => _ManageDialog(apps: List.of(_apps)),
    );
    if (removed == null) return;
    setState(() => _apps = removed);
    await _persist();
  }

  // ---- 绘制 ----

  Widget _iconBox(UULaunchApp app) {
    final png = _icons[app.path];
    Widget inner;
    if (png != null) {
      inner = Image.file(File(png), width: _iconSize, height: _iconSize, fit: BoxFit.cover);
    } else {
      // 取不到图标时退化成首字母方块 —— 不留空，也不假装是那个程序的图标
      inner = Container(
        width: _iconSize,
        height: _iconSize,
        alignment: Alignment.center,
        color: UU.fg3(context).withOpacity(0.14),
        child: Text(
          app.name.substring(0, 1).toUpperCase(),
          style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w600, color: UU.fg2(context)),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(width: _iconSize, height: _iconSize, child: inner),
    );
  }

  Widget _cell({Widget? icon, required String label, VoidCallback? onTap}) {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon ?? const SizedBox(width: _iconSize, height: _iconSize),
        const SizedBox(height: 6),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: UU.fg2(context)),
        ),
      ],
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      hoverColor: UU.fg(context).withOpacity(0.03),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: body,
      ),
    );
  }

  Widget _addCell() {
    return _cell(
      label: '添加应用',
      onTap: _openPicker,
      icon: Container(
        width: _iconSize,
        height: _iconSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: UU.fg(context).withOpacity(0.06),
        ),
        child: Icon(Icons.add, size: 20, color: UU.fg2(context)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      for (final app in _apps)
        _cell(
          label: app.name,
          icon: _iconBox(app),
          onTap: () => _launch(app),
        ),
      _addCell(),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 28,
          child: Row(
            children: [
              Text('快速启动',
                  style: UU.sectionTitle.copyWith(color: UU.fg(context))),
              const Spacer(),
              if (_apps.isNotEmpty)
                InkWell(
                  onTap: _openManage,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      children: [
                        Icon(Icons.grid_view_rounded,
                            size: 13, color: UU.fg2(context)),
                        const SizedBox(width: 4),
                        Text('应用管理',
                            style:
                                TextStyle(fontSize: 12.5, color: UU.fg2(context))),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (ctx, c) {
          final cellW = (c.maxWidth - _gap * (_cols - 1)) / _cols;
          final rows = <Widget>[];
          for (var i = 0; i < cells.length; i += _cols) {
            final end = (i + _cols) > cells.length ? cells.length : i + _cols;
            final slice = cells.sublist(i, end);
            rows.add(Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  for (var j = 0; j < _cols; j++) ...[
                    if (j > 0) const SizedBox(width: _gap),
                    SizedBox(
                      width: cellW,
                      child: j < slice.length ? slice[j] : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          );
        }),
      ],
    );
  }
}

/// 选一个已安装的程序。
class _AppPickerDialog extends StatefulWidget {
  final List<UULaunchApp> apps;
  const _AppPickerDialog({required this.apps});

  @override
  State<_AppPickerDialog> createState() => _AppPickerDialogState();
}

class _AppPickerDialogState extends State<_AppPickerDialog> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = _q.isEmpty
        ? widget.apps
        : widget.apps
            .where((a) => a.name.toLowerCase().contains(_q.toLowerCase()))
            .toList();
    return AlertDialog(
      title: const Text('添加应用', style: TextStyle(fontSize: 16)),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      content: SizedBox(
        width: 380,
        height: 380,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                isDense: true,
                hintText: '搜索已安装的程序',
                prefixIcon: Icon(Icons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text('没有匹配的程序',
                          style: TextStyle(fontSize: 13, color: UU.fg3(context))),
                    )
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final a = list[i];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(a.name, style: const TextStyle(fontSize: 13.5)),
                          onTap: () => Navigator.of(context).pop(a),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

class _ManageDialog extends StatefulWidget {
  final List<UULaunchApp> apps;
  const _ManageDialog({required this.apps});

  @override
  State<_ManageDialog> createState() => _ManageDialogState();
}

class _ManageDialogState extends State<_ManageDialog> {
  late List<UULaunchApp> _apps = widget.apps;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('应用管理', style: TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 360,
        height: 320,
        child: _apps.isEmpty
            ? Center(
                child: Text('还没有添加应用',
                    style: TextStyle(fontSize: 13, color: UU.fg3(context))),
              )
            : ListView.builder(
                itemCount: _apps.length,
                itemBuilder: (_, i) {
                  final a = _apps[i];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(a.name, style: const TextStyle(fontSize: 13.5)),
                    subtitle: Text(a.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: UU.fg3(context))),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () =>
                          setState(() => _apps = [..._apps]..removeAt(i)),
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_apps),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
