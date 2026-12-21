import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart' hide Dialog;
import 'package:flutter_hbb/common/widgets/setting_widgets.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show setPasswordDialog;
import 'package:flutter_hbb/desktop/pages/desktop_keyboard_shortcuts_page.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart'
    show EdgeThicknessControl;
import 'package:flutter_hbb/desktop/widgets/uu_bid_config.dart';
import 'package:flutter_hbb/desktop/widgets/uu_bid_mode.dart';
import 'package:flutter_hbb/desktop/widgets/uu_privacy_enhance.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../common/widgets/dialog.dart';
import 'uu_client_lock.dart';
import 'uu_settings_support.dart';
import 'uu_settings_widgets.dart';

/// 2026-12-21: UU 4-tab settings dialog (640x452) wired to real RustDesk options.
/// Tabs: 常规 / 安全 / 键盘 / 网络.
void showUUSettingsDialog(BuildContext context, {int initialTab = 0}) {
  showDialog(
    context: context,
    builder: (_) => UUSettingsDialog(initialTab: initialTab),
  );
}

class UUSettingsDialog extends StatefulWidget {
  final int initialTab;
  const UUSettingsDialog({Key? key, this.initialTab = 0}) : super(key: key);

  @override
  State<UUSettingsDialog> createState() => _UUSettingsDialogState();
}

class _UUSettingsDialogState extends State<UUSettingsDialog> {
  late int _tab = widget.initialTab.clamp(0, 3);
  static const _tabs = ['常规', '安全', '键盘', '网络'];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 640,
        height: 452,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
                color: Color(0x26000000), blurRadius: 24, offset: Offset(0, 8)),
          ],
        ),
        child: Column(
          children: [
            // 2026-12-21：去掉左上角红黄绿装饰灯（用户：我们没有这套体系，红灯像红点）。
            SizedBox(
              height: 34,
              width: double.infinity,
              child: Center(
                child: Text('设置',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1A1A1A))),
              ),
            ),
            Container(
              height: 48,
              decoration: const BoxDecoration(
                border: Border(
                    bottom: BorderSide(color: Color(0xFFECECEC), width: 1)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _tabs.length; i++) ...[
                    if (i > 0) const SizedBox(width: 24),
                    GestureDetector(
                      onTap: () => setState(() => _tab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: _tab == i
                              ? const Color(0xFFEAF2FF)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _tabs[i],
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _tab == i
                                ? const Color(0xFF3378F6)
                                : const Color(0xFF5A5A5A),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: _content(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    switch (_tab) {
      case 0:
        return const UUSettingsGeneralTab();
      case 1:
        return const UUSettingsSecurityTab();
      case 2:
        return const UUSettingsKeyboardTab();
      default:
        return const UUSettingsNetworkTab();
    }
  }
}

class UUSettingsGeneralTab extends StatefulWidget {
  const UUSettingsGeneralTab({Key? key}) : super(key: key);

  @override
  State<UUSettingsGeneralTab> createState() => _UUSettingsGeneralTabState();
}

class _UUSettingsGeneralTabState extends State<UUSettingsGeneralTab> {
  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ..._generalSection(),
        ..._recordingSection(),
        ..._displaySection(),
        if (!isWeb && isDesktop) const UUPrivacyEnhanceCard(),
        ..._defaultsSection(),
      ],
    );
  }

  List<Widget> _generalSection() {
    final children = <Widget>[];
    if (!bind.isOutgoingOnly()) {
      final hideStop =
          bind.mainGetBuildinOption(key: kOptionHideStopService) == 'Y';
      Widget row(bool stopped) => URow(
            leading: Icon(
                stopped ? Icons.error_outline : Icons.check_circle,
                size: 18,
                color: stopped
                    ? const Color(0xFFD9902B)
                    : const Color(0xFF34C759)),
            title: stopped ? '服务已停止，他人无法连入' : '服务运行中',
            sub: '被控端服务状态（只读）',
          );
      if (Get.isRegistered<RxBool>(tag: 'stop-service')) {
        children.add(Obx(() {
          final stopped = Get.find<RxBool>(tag: 'stop-service').value;
          if (hideStop && !stopped) return const SizedBox.shrink();
          return row(stopped);
        }));
      } else {
        final stopped = mainGetBoolOptionSync(kOptionStopService);
        if (!(hideStop && !stopped)) children.add(row(stopped));
      }
    }
    if (bind.mainHasHwcodec() || bind.mainHasVram()) {
      children.add(UOptSwitchRow(
        title: translate('Enable hardware codec'),
        bindKey: kOptionEnableHwcodec,
        afterChange: (v) {
          if (v) bind.mainCheckHwcodec();
        },
      ));
    }
    final incomingOnly = bind.isIncomingOnly();
    final outgoingOnly = bind.isOutgoingOnly();
    if (!isWeb && !incomingOnly) {
      children.add(UOptSwitchRow(
        title: translate('Confirm before closing multiple tabs'),
        bindKey: kOptionEnableConfirmClosingTabs,
        isServer: false,
      ));
    }
    if (!incomingOnly) {
      children.add(UOptSwitchRow(
        title: translate('allow-remote-toolbar-docking-any-edge'),
        bindKey: kOptionAllowMultiEdgeToolbarDock,
        isServer: false,
        onChanged: () => reloadAllWindows(),
      ));
    }
    if (!isWeb && !outgoingOnly) {
      children.add(UOptSwitchRow(
        title: translate('Adaptive bitrate'),
        bindKey: kOptionEnableAbr,
      ));
      children.add(const WallpaperOptRow());
    }
    if (!isWeb && !incomingOnly) {
      children.add(UOptSwitchRow(
        title: translate('Open connection in new tab'),
        bindKey: kOptionOpenNewConnInTabs,
        isServer: false,
      ));
    }
    if (isWindows && !outgoingOnly) {
      children.add(UOptSwitchRow(
        title: translate('Capture screen using DirectX'),
        bindKey: kOptionDirectxCapture,
      ));
    }
    if (!isWeb && !incomingOnly) {
      children.add(UOptSwitchRow(
        title: translate('Sync clipboard between sessions'),
        bindKey: kOptionAllowSyncClipboardBetweenSessions,
        isServer: false,
      ));
    }
    if (!incomingOnly) {
      children.add(UOptSwitchRow(
        title: translate('keep-awake-during-outgoing-sessions-label'),
        bindKey: kOptionKeepAwakeDuringOutgoingSessions,
        isServer: false,
      ));
    }
    return [
      if (children.isNotEmpty) USection(title: '通用', children: children),
    ];
  }

  List<Widget> _recordingSection() {
    if (isWeb) return const [];
    return [
      USection(title: '录制', children: [
        if (!bind.isOutgoingOnly())
          UOptSwitchRow(
            title: translate('Automatically record incoming sessions'),
            bindKey: kOptionAllowAutoRecordIncoming,
          ),
        if (!bind.isIncomingOnly())
          UOptSwitchRow(
            title: translate('Automatically record outgoing sessions'),
            bindKey: kOptionAllowAutoRecordOutgoing,
            isServer: false,
          ),
        const RecordDirRow(),
      ]),
    ];
  }

  List<Widget> _displaySection() {
    final view = bind.mainGetUserDefaultOption(key: kOptionViewStyle);
    final scroll = bind.mainGetUserDefaultOption(key: kOptionScrollStyle);
    final quality = bind.mainGetUserDefaultOption(key: kOptionImageQuality);
    final codec = bind.mainGetUserDefaultOption(key: kOptionCodecPreference);
    final codecValues = <String>['auto', 'vp8', 'vp9', 'av1'];
    final codecLabels = <String>['Auto', 'VP8', 'VP9', 'AV1'];
    try {
      final m = jsonDecode(bind.mainSupportedHwdecodings());
      if (m is Map) {
        if (m['h264'] == true) {
          codecValues.add('h264');
          codecLabels.add('H264');
        }
        if (m['h265'] == true) {
          codecValues.add('h265');
          codecLabels.add('H265');
        }
      }
    } catch (e) {
      debugPrint('failed to parse supported hwdecodings: $e');
    }
    final children = <Widget>[
      USelectRow(
        title: translate('Default View Style'),
        values: [kRemoteViewStyleOriginal, kRemoteViewStyleAdaptive],
        labels: [translate('Scale original'), translate('Scale adaptive')],
        value: view,
        enabled: !isOptionFixed(kOptionViewStyle),
        onChanged: (v) async {
          await bind.mainSetUserDefaultOption(key: kOptionViewStyle, value: v);
          _refresh();
        },
      ),
      USelectRow(
        title: translate('Default Scroll Style'),
        values: [
          kRemoteScrollStyleAuto,
          kRemoteScrollStyleBar,
          if (!isWeb) kRemoteScrollStyleEdge,
        ],
        labels: [
          translate('ScrollAuto'),
          translate('Scrollbar'),
          if (!isWeb) translate('ScrollEdge'),
        ],
        value: scroll,
        enabled: !isOptionFixed(kOptionScrollStyle),
        onChanged: (v) async {
          await bind.mainSetUserDefaultOption(key: kOptionScrollStyle, value: v);
          _refresh();
        },
      ),
      if (!isWeb && scroll == kRemoteScrollStyleEdge)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
          child: EdgeThicknessControl(
            value: double.tryParse(bind.mainGetUserDefaultOption(
                    key: kOptionEdgeScrollEdgeThickness)) ??
                100.0,
            onChanged: isOptionFixed(kOptionEdgeScrollEdgeThickness)
                ? null
                : (v) async {
                    await bind.mainSetUserDefaultOption(
                        key: kOptionEdgeScrollEdgeThickness,
                        value: v.round().toString());
                    _refresh();
                  },
          ),
        ),
      USelectRow(
        title: translate('Default Image Quality'),
        values: [
          kRemoteImageQualityBest,
          kRemoteImageQualityBalanced,
          kRemoteImageQualityLow,
          kRemoteImageQualityCustom,
        ],
        labels: [
          translate('Good image quality'),
          translate('Balanced'),
          translate('Optimize reaction time'),
          translate('Custom'),
        ],
        value: quality,
        enabled: !isOptionFixed(kOptionImageQuality),
        onChanged: (v) async {
          await bind.mainSetUserDefaultOption(
              key: kOptionImageQuality, value: v);
          _refresh();
        },
      ),
      if (quality == kRemoteImageQualityCustom)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: customImageQualitySetting(),
        ),
      USelectRow(
        title: translate('Default Codec'),
        values: codecValues,
        labels: codecLabels,
        value: codec,
        enabled: !isOptionFixed(kOptionCodecPreference),
        onChanged: (v) async {
          await bind.mainSetUserDefaultOption(
              key: kOptionCodecPreference, value: v);
          _refresh();
        },
      ),
      if (isDesktop) ...[
        URow(title: translate('Default trackpad speed')),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: TrackpadSpeedWidget(
            value: SimpleWrapper(int.tryParse(bind.mainGetUserDefaultOption(
                    key: kKeyTrackpadSpeed)) ??
                kDefaultTrackpadSpeed),
            onDebouncer: (v) {
              bind.mainSetUserDefaultOption(
                  key: kKeyTrackpadSpeed, value: v.toString());
            },
          ),
        ),
      ],
    ];
    Widget? privacySection;
    if (!isWeb) {
      var impls = <dynamic>[];
      try {
        final v = jsonDecode(bind.mainSupportedPrivacyModeImpls());
        if (v is List) impls = v;
      } catch (e) {
        debugPrint('failed to parse supported privacy mode impls: $e');
      }
      final vals = <String>[];
      final labs = <String>[];
      for (final e in impls) {
        if (e is List && e.length >= 2) {
          vals.add('${e[0]}');
          labs.add('${e[1]}');
        }
      }
      if (vals.length >= 2) {
        var cur = bind.mainGetOptionSync(key: 'privacy-mode-impl-key');
        if (cur.isEmpty) cur = bind.mainDefaultPrivacyModeImpl();
        privacySection = USection(title: translate('Privacy mode'), children: [
          USelectRow(
            title: translate('Privacy mode'),
            values: vals,
            labels: labs,
            value: cur,
            onChanged: (v) async {
              await bind.mainSetOption(
                  key: 'privacy-mode-impl-key', value: v);
              _refresh();
            },
          ),
        ]);
      }
    }
    return [
      USection(title: '显示', children: children),
      if (privacySection != null) privacySection,
    ];
  }

  List<Widget> _defaultsSection() {
    final rows = <Widget>[];
    for (final e in otherDefaultSettings()) {
      final label = e.$1;
      final key = e.$2;
      final value = getOtherDefaultSettingOption(key) == 'Y';
      final fixed = isOtherDefaultSettingReadOnly(key);
      rows.add(USwitchRow(
        title: translate(label),
        value: value,
        enabled: !fixed,
        onChanged: fixed
            ? null
            : (b) async {
                await setOtherDefaultSettingOption(
                    key,
                    b
                        ? 'Y'
                        : (key == kOptionEnableFileCopyPaste
                            ? 'N'
                            : defaultOptionNo));
                _refresh();
              },
      ));
    }
    return [
      if (rows.isNotEmpty)
        USection(title: '远程会话默认选项', children: rows),
    ];
  }
}

class WallpaperOptRow extends StatefulWidget {
  const WallpaperOptRow({Key? key}) : super(key: key);
  @override
  State<WallpaperOptRow> createState() => _WallpaperOptRowState();
}

class _WallpaperOptRowState extends State<WallpaperOptRow> {
  bool _supported = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var ok = false;
    try {
      ok = await bind.mainSupportRemoveWallpaper();
    } catch (_) {}
    if (mounted) setState(() => _supported = ok);
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) return const SizedBox.shrink();
    final on = mainGetBoolOptionSync(kOptionAllowRemoveWallpaper);
    return Column(
      children: [
        UOptSwitchRow(
          title: translate('Remove wallpaper during incoming sessions'),
          bindKey: kOptionAllowRemoveWallpaper,
          onChanged: () => setState(() {}),
        ),
        if (on)
          const URow(
            title: '壁纸移除测试',
            sub: '临时移除壁纸 5 秒查看效果',
            trailing: TestWallpaperButton(),
          ),
      ],
    );
  }
}

class TestWallpaperButton extends StatefulWidget {
  const TestWallpaperButton({Key? key}) : super(key: key);
  @override
  State<TestWallpaperButton> createState() => _TestWallpaperButtonState();
}

class _TestWallpaperButtonState extends State<TestWallpaperButton> {
  int _left = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    bind.mainTestWallpaper(second: 5);
    setState(() => _left = 5);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    return USmallButton(
      text: _left > 0 ? '$_left s' : '测试',
      onTap: _left > 0 ? null : _start,
    );
  }
}

class RecordDirRow extends StatefulWidget {
  const RecordDirRow({Key? key}) : super(key: key);
  @override
  State<RecordDirRow> createState() => _RecordDirRowState();
}

class _RecordDirRowState extends State<RecordDirRow> {
  String? _userDir;
  bool _userExists = false;
  String _rootDir = '';
  bool _rootExists = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final u = bind.mainVideoSaveDirectory(root: false);
      final showRoot = isWindows && bind.mainIsInstalled();
      final r = showRoot ? bind.mainVideoSaveDirectory(root: true) : '';
      final ue = await Directory(u).exists();
      final re = showRoot ? await Directory(r).exists() : false;
      if (!mounted) return;
      setState(() {
        _userDir = u;
        _userExists = ue;
        _rootDir = r;
        _rootExists = re;
      });
    } catch (_) {
      if (mounted) setState(() => _userDir = '');
    }
  }

  Future<void> _pick() async {
    String? initDir;
    if (_userDir != null && await Directory(_userDir!).exists()) {
      initDir = _userDir;
    }
    final sel =
        await FilePicker.platform.getDirectoryPath(initialDirectory: initDir);
    if (sel == null || sel.isEmpty) return;
    await bind.mainSetLocalOption(
        key: kOptionVideoSaveDirectory, value: sel);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final u = _userDir;
    if (u == null) return const SizedBox.shrink();
    final showRoot = isWindows && bind.mainIsInstalled();
    final incomingOnly = bind.isIncomingOnly();
    final outgoingOnly = bind.isOutgoingOnly();
    final fixed = isOptionFixed(kOptionVideoSaveDirectory);
    final children = <Widget>[];
    if (!(showRoot && incomingOnly)) {
      children.add(URow(
        title: translate((showRoot && !outgoingOnly) ? 'Outgoing' : 'Directory'),
        sub: u,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            USmallButton(
              text: '打开文件夹',
              onTap: _userExists ? () => launchUrl(Uri.file(u)) : null,
            ),
            const SizedBox(width: 6),
            USmallButton(text: '修改路径', onTap: fixed ? null : _pick),
          ],
        ),
      ));
    }
    if (showRoot && !outgoingOnly && _rootDir.isNotEmpty) {
      children.add(URow(
        title: translate('Incoming'),
        sub: _rootDir,
        trailing: USmallButton(
          text: '打开文件夹',
          onTap: _rootExists ? () => launchUrl(Uri.file(_rootDir)) : null,
        ),
      ));
    }
    return Column(children: children);
  }
}

class UUSettingsSecurityTab extends StatefulWidget {
  const UUSettingsSecurityTab({Key? key}) : super(key: key);

  @override
  State<UUSettingsSecurityTab> createState() => _UUSettingsSecurityTabState();
}

class _UUSettingsSecurityTabState extends State<UUSettingsSecurityTab> {
  late bool _locked = bind.mainIsInstalled();

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _unlock() async {
    final pin = bind.mainGetUnlockPin();
    if (pin.isEmpty || isUnlockPinDisabled()) {
      final ok = await callMainCheckSuperUserPermission();
      if (ok && mounted) setState(() => _locked = false);
    } else {
      checkUnlockPinDialog(pin, () {
        if (mounted) setState(() => _locked = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      padding: EdgeInsets.zero,
      children: [
        ..._permissions(context),
        ..._password(context),
        ..._more(context),
        _clientLockSection(),
        _bidMachineSection(),
      ],
    );
    if (!_locked) return content;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: USection(children: [
            UActionRow(
              title: '安全设置已锁定',
              sub: '解锁后才能修改权限、密码与安全选项',
              action: '解锁',
              onTap: _unlock,
            ),
          ]),
        ),
        Expanded(
          child: IgnorePointer(
            child: Opacity(opacity: 0.55, child: content),
          ),
        ),
      ],
    );
  }

  List<Widget> _permissions(BuildContext context) {
    final accessMode = bind.mainGetOptionSync(key: kOptionAccessMode);
    final valueKey = accessMode == 'full'
        ? 'full'
        : (accessMode == 'view' ? 'view' : defaultOptionAccessMode);
    final bool? fake =
        valueKey == 'full' ? true : (valueKey == 'view' ? false : null);
    final children = <Widget>[
      USelectRow(
        title: '访问权限',
        sub: '控制他人连接本设备时可执行的操作',
        values: [defaultOptionAccessMode, 'full', 'view'],
        labels: [
          translate('Custom'),
          translate('Full Access'),
          translate('Screen Share'),
        ],
        value: valueKey,
        enabled: !_locked && !isOptionFixed(kOptionAccessMode),
        onChanged: (v) async {
          await bind.mainSetOption(key: kOptionAccessMode, value: v);
          _refresh();
        },
      ),
      UOptSwitchRow(
        title: translate('Enable keyboard/mouse'),
        bindKey: kOptionEnableKeyboard,
        enabled: !_locked,
        fakeValue: fake,
      ),
      if (isWindows)
        UOptSwitchRow(
          title: translate('Enable remote printer'),
          bindKey: kOptionEnableRemotePrinter,
          enabled: !_locked,
          fakeValue: fake,
        ),
      UOptSwitchRow(
          title: translate('Enable clipboard'),
          bindKey: kOptionEnableClipboard,
          enabled: !_locked,
          fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable file transfer'),
          bindKey: kOptionEnableFileTransfer,
          enabled: !_locked,
          fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable audio'),
          bindKey: kOptionEnableAudio,
          enabled: !_locked,
          fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable camera'),
          bindKey: kOptionEnableCamera,
          enabled: !_locked,
          fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable terminal'),
          bindKey: kOptionEnableTerminal,
          enabled: !_locked,
          fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable TCP tunneling'),
          bindKey: kOptionEnableTunnel,
          enabled: !_locked,
          fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable remote restart'),
          bindKey: kOptionEnableRemoteRestart,
          enabled: !_locked,
          fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable recording session'),
          bindKey: kOptionEnableRecordSession,
          enabled: !_locked,
          fakeValue: fake),
      if (isWindows)
        UOptSwitchRow(
            title: translate('Enable blocking user input'),
            bindKey: kOptionEnableBlockInput,
            enabled: !_locked,
            fakeValue: fake),
      if (bind.mainSupportedPrivacyModeImpls() != '[]')
        UOptSwitchRow(
            title: translate('Enable privacy mode'),
            bindKey: kOptionEnablePrivacyMode,
            enabled: !_locked,
            fakeValue: fake),
      UOptSwitchRow(
          title: translate('Enable remote configuration modification'),
          bindKey: kOptionAllowRemoteConfigModification,
          enabled: !_locked,
          fakeValue: fake),
    ];
    return [USection(title: '访问权限', children: children)];
  }

  List<Widget> _password(BuildContext context) {
    return [
      ChangeNotifierProvider<ServerModel>.value(
        value: gFFI.serverModel,
        child: Consumer<ServerModel>(
          builder: (_, model, __) => _passwordCard(model),
        ),
      ),
    ];
  }

  Widget _passwordCard(ServerModel model) {
    final modeKeys = <String>['password', 'click', defaultOptionApproveMode];
    final modeLabels = [
      translate('Accept sessions via password'),
      translate('Accept sessions via click'),
      translate('Accept sessions via both'),
    ];
    var modeKey = modeKeys.contains(model.approveMode)
        ? model.approveMode
        : defaultOptionApproveMode;
    final usePassword = model.approveMode != 'click';
    final children = <Widget>[
      USelectRow(
        title: '连接确认方式',
        sub: '本设备被连接时，是否需要在本机确认',
        values: modeKeys,
        labels: modeLabels,
        value: modeKey,
        enabled: !_locked && !isOptionFixed(kOptionApproveMode),
        onChanged: (v) async {
          await model.setApproveMode(v);
          await model.updatePasswordModel();
          _refresh();
        },
      ),
    ];
    if (usePassword) {
      final methodKeys = [
        kUseTemporaryPassword,
        kUsePermanentPassword,
        kUseBothPasswords,
      ];
      final methodLabels = [
        translate('Use one-time password'),
        translate('Use permanent password'),
        translate('Use both passwords'),
      ];
      final tmpEnabled = model.verificationMethod != kUsePermanentPassword;
      final permEnabled = model.verificationMethod != kUseTemporaryPassword;
      final isNumChangable = !isOptionFixed(kOptionAllowNumericOneTimePassword) &&
          tmpEnabled &&
          !_locked;
      children.addAll([
        USelectRow(
          title: '验证方式',
          sub: '他人连接本设备时的密码验证方式',
          values: methodKeys,
          labels: methodLabels,
          value: model.verificationMethod,
          enabled: !_locked,
          onChanged: (v) async {
            Future<void> apply() async {
              await model.setVerificationMethod(v);
              await model.updatePasswordModel();
            }

            if (v == kUsePermanentPassword &&
                (await bind.mainGetCommon(key: 'permanent-password-set')) !=
                    'true') {
              if (isChangePermanentPasswordDisabled()) {
                await apply();
              } else {
                setPasswordDialog(notEmptyCallback: () {
                  apply();
                });
              }
            } else {
              await apply();
            }
            _refresh();
          },
        ),
        USelectRow(
          title: translate('One-time password length'),
          values: ['6', '8', '10'],
          labels: ['6', '8', '10'],
          value: model.temporaryPasswordLength,
          enabled: tmpEnabled && !_locked,
          onChanged: (v) async {
            await model.setTemporaryPasswordLength(v);
            await model.updatePasswordModel();
            _refresh();
          },
        ),
        USwitchRow(
          title: translate('Numeric one-time password'),
          value: model.allowNumericOneTimePassword,
          enabled: isNumChangable,
          onChanged: isNumChangable
              ? (v) async {
                  await model.switchAllowNumericOneTimePassword();
                  await model.updatePasswordModel();
                  _refresh();
                }
              : null,
        ),
        UActionRow(
          title: translate('Set permanent password'),
          sub: '设置访问本设备时使用的固定密码',
          action: '设置',
          onTap: (permEnabled &&
                  !_locked &&
                  !isChangePermanentPasswordDisabled())
              ? () {
                  setPasswordDialog();
                }
              : null,
        ),
      ]);
    }
    return USection(title: '密码验证', children: children);
  }

  List<Widget> _more(BuildContext context) {
    final children = <Widget>[];
    if (isWindows && bind.mainIsInstalled()) {
      final share = bind.mainIsShareRdp();
      children.add(USwitchRow(
        title: translate('Enable RDP session sharing'),
        value: share,
        enabled: !_locked,
        onChanged: (v) async {
          await bind.mainSetShareRdp(enable: v);
          _refresh();
        },
      ));
    }
    children.add(UOptSwitchRow(
      title: translate('Deny LAN discovery'),
      bindKey: 'enable-lan-discovery',
      reverse: true,
      enabled: !_locked,
    ));
    children.add(UOptSwitchRow(
      title: translate('Enable direct IP access'),
      bindKey: kOptionDirectServer,
      enabled: !_locked,
      onChanged: _refresh,
    ));
    if (option2bool(
        kOptionDirectServer, bind.mainGetOptionSync(key: kOptionDirectServer))) {
      children.add(UIntApplyRow(
        title: translate('Port'),
        bindKey: kOptionDirectAccessPort,
        hint: '21118',
        enabled: !_locked,
      ));
    }
    children.add(_whitelistRow());
    children.add(_idWhitelistRow());
    children.add(UOptSwitchRow(
      title: translate('auto_disconnect_option_tip'),
      bindKey: kOptionAllowAutoDisconnect,
      enabled: !_locked,
      onChanged: _refresh,
    ));
    if (option2bool(kOptionAllowAutoDisconnect,
        bind.mainGetOptionSync(key: kOptionAllowAutoDisconnect))) {
      children.add(UIntApplyRow(
        title: translate('Timeout in minutes'),
        bindKey: kOptionAutoDisconnectTimeout,
        hint: '10',
        enabled: !_locked,
      ));
    }
    children.add(UOptSwitchRow(
      title: translate('keep-awake-during-incoming-sessions-label'),
      bindKey: kOptionKeepAwakeDuringIncomingSessions,
      enabled: !_locked,
    ));
    if (bind.mainIsInstalled()) {
      children.add(UOptSwitchRow(
        title: translate('allow-only-conn-window-open-tip'),
        bindKey: 'allow-only-conn-window-open',
        enabled: !_locked,
      ));
      if (!isUnlockPinDisabled()) children.add(_unlockPinRow());
    }
    return [USection(title: '安全', children: children)];
  }

  Widget _whitelistRow() {
    final fixed = isOptionFixed(kOptionWhitelist);
    final can = !_locked && !fixed;
    return USwitchRow(
      title: translate('Use IP Whitelisting'),
      sub: translate('whitelist_tip'),
      value: whitelistNotEmpty(),
      enabled: can,
      onChanged: can ? (v) => changeWhiteList(callback: _refresh) : null,
    );
  }

  Widget _idWhitelistRow() {
    final fixed = isOptionFixed(kOptionIdWhitelist);
    final can = !_locked && !fixed;
    return USwitchRow(
      title: translate('Use ID whitelisting'),
      sub: translate('id_whitelist_tip'),
      value: idWhitelistNotEmpty(),
      enabled: can,
      onChanged: can ? (v) => changeIdWhiteList(callback: _refresh) : null,
    );
  }

  Widget _unlockPinRow() {
    final fixed = isOptionFixed(kOptionWhitelist);
    final can = !_locked && !fixed;
    return USwitchRow(
      title: translate('Unlock with PIN'),
      value: bind.mainGetUnlockPin().isNotEmpty,
      enabled: can,
      onChanged: can
          ? (v) => changeUnlockPinDialog(bind.mainGetUnlockPin(), _refresh)
          : null,
    );
  }

  Widget _clientLockSection() {
    return USection(title: '客户端锁定', children: [
      UActionRow(
        title: '客户端锁定',
        sub: '离开时锁定客户端，防止他人修改设置或退出（与菜单「安全锁定」相同）',
        action: '设置',
        onTap: () => uuShowClientLockDialog(context),
      ),
    ]);
  }

  Widget _bidMachineSection() {
    final on = bidIsMachineMode();
    return USection(title: '招标', children: [
      UActionRow(
        title: '投标机',
        sub: on
            ? '已启用：使用统一密码，仅允许主控 ID ${bidControllerId()} 连接'
            : '把本机设为投标机：统一固定密码 + 只允许指定主控 ID 连接',
        action: on ? '已启用' : '设置',
        onTap: () => uuShowBidMachineDialog(context),
      ),
    ]);
  }
}

class UUSettingsKeyboardTab extends StatefulWidget {
  const UUSettingsKeyboardTab({Key? key}) : super(key: key);

  @override
  State<UUSettingsKeyboardTab> createState() => _UUSettingsKeyboardTabState();
}

class _UUSettingsKeyboardTabState extends State<UUSettingsKeyboardTab> {
  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ShortcutModel.isEnabled();
    final list = <Widget>[
      USection(title: '功能快捷键', children: [
        USwitchRow(
          title: translate('Enable keyboard shortcuts in remote session'),
          sub: '在远程会话中使用快捷键控制本端功能',
          value: enabled,
          onChanged: (v) async {
            await ShortcutModel.setEnabled(v);
            _refresh();
          },
        ),
        if (enabled)
          USwitchRow(
            title: translate('Pass-through to remote'),
            sub: translate('shortcut-passthrough-tip'),
            value: ShortcutModel.isPassThrough(),
            onChanged: (v) async {
              await ShortcutModel.setPassThrough(v);
              _refresh();
            },
          ),
        if (enabled)
          UActionRow(
            title: translate('Configure shortcuts...'),
            sub: '自定义功能快捷键绑定',
            action: '编辑',
            onTap: () {
              Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const DesktopKeyboardShortcutsPage(),
              ));
            },
          ),
      ]),
    ];
    if (shouldShowKeyboardModeSetting()) {
      final mode = bind.mainGetUserDefaultOption(key: kOptionKeyboardMode);
      list.add(USection(title: '默认键盘模式', children: [
        USelectRow(
          title: '键盘模式',
          sub: '远程连接时键盘按键的识别方式',
          values: [kKeyMapMode, kKeyTranslateMode, kKeyLegacyMode],
          labels: [
            translate('Map mode'),
            translate('Translate mode'),
            translate('Legacy mode'),
          ],
          value: mode,
          enabled: !isOptionFixed(kOptionKeyboardMode),
          onChanged: (v) async {
            await bind.mainSetUserDefaultOption(key: kOptionKeyboardMode, value: v);
            _refresh();
          },
        ),
      ]));
    }
    return ListView(padding: EdgeInsets.zero, children: list);
  }
}

class UUSettingsNetworkTab extends StatefulWidget {
  const UUSettingsNetworkTab({Key? key}) : super(key: key);

  @override
  State<UUSettingsNetworkTab> createState() => _UUSettingsNetworkTabState();
}

class _UUSettingsNetworkTabState extends State<UUSettingsNetworkTab> {
  String _summary = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var txt = '不使用代理';
    try {
      final socks = await bind.mainGetSocks();
      if (socks.isNotEmpty && socks[0].trim().isNotEmpty) {
        txt = socks[0].trim();
      }
    } catch (_) {}
    if (mounted) setState(() => _summary = txt);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: EdgeInsets.zero, children: [
      USection(title: '网络', children: [
        UActionRow(
          title: translate('Socks5/Http(s) Proxy'),
          sub: _summary.isEmpty ? '正在读取…' : _summary,
          action: '修改',
          onTap: () => changeSocks5Proxy(onSaved: _load),
        ),
      ]),
    ]);
  }
}
