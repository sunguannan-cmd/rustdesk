import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/animated_rotation_widget.dart';
import 'package:flutter_hbb/common/widgets/custom_password.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/widgets/update_progress.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;
import '../widgets/button.dart';
import '../widgets/uu_account.dart';
import '../widgets/uu_kit.dart';

class DesktopHomePage extends StatefulWidget {
  const DesktopHomePage({Key? key}) : super(key: key);

  @override
  State<DesktopHomePage> createState() => _DesktopHomePageState();
}

const borderColor = Color(0xFF2F65BA);

class _DesktopHomePageState extends State<DesktopHomePage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  final _leftPaneScrollController = ScrollController();

  // uistyle: 设备列表首次就绪时自动选中第一台（照 UU「打开即看设备详情」）。
  // 只用一次，用户点过 × 关闭详情后不再强塞回来。
  bool _autoSelectedOnce = false;

  // uistyle: 照 UU 的分组折叠 —— 左栏两组各自可收起，默认都展开。
  bool _devicesGroupOpen = true;
  bool _helpGroupOpen = true;

  @override
  bool get wantKeepAlive => true;
  var systemError = '';
  StreamSubscription? _uniLinksSubscription;
  var svcStopped = false.obs;
  var watchIsCanScreenRecording = false;
  var watchIsProcessTrust = false;
  var watchIsInputMonitoring = false;
  var watchIsCanRecordAudio = false;
  Timer? _updateTimer;
  bool isCardClosed = false;

  /// uistyle: 左栏「我的设备」的数据来源切换钩子（见 [_leftPeers]）。
  Worker? _accountWorker;

  final RxBool _block = false.obs;

  final GlobalKey _childKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isIncomingOnly = bind.isIncomingOnly();
    // uistyle: 照 UU —— 左栏靠底色分層，不画分隔线；右上角浮一组功能图标。
    return _buildBlock(
        child: Stack(
      children: [
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildLeftPane(context),
              if (!isIncomingOnly) Expanded(child: buildRightPane(context)),
            ],
          ),
        ),
        if (!isIncomingOnly)
          Positioned(top: 4, right: 6, child: _UUWindowActions()),
      ],
    ));
  }

  Widget _buildBlock({required Widget child}) {
    return buildRemoteBlock(
        block: _block, mask: true, use: canBeBlocked, child: child);
  }

  /// 左栏列哪份设备清单。
  ///
  /// 登录后以服务端地址簿为准 —— 同一账号在别的机器上登录过的设备都会出现，
  /// 这才是「多机」的来源；没登录 / 地址簿还没拉回来时退回本机最近连接。
  List<Peer> _leftPeers(Peers model) {
    final ab = gFFI.abModel.currentAbPeers;
    if (gFFI.userModel.isLogin && ab.isNotEmpty) return ab.toList();
    return model.peers;
  }

  Widget buildLeftPane(BuildContext context) {
    final isIncomingOnly = bind.isIncomingOnly();

    // uistyle: 宽度照 UU 实测 247（窗口 918 时占 27%）。
    // 最小窗口 620 时若仍用 247 会挤掉右栏正文，故按窗口收一档，下限 200。
    final winWidth = MediaQuery.of(context).size.width;
    final leftWidth =
        isIncomingOnly ? 284.0 : (winWidth * 0.34).clamp(200.0, 247.0).toDouble();


    // uistyle: 分组标题与导航行改用 uu_kit 里的统一样式 —— 原来的两段各自
    // 写死 30/32 行高与 13/14.5 字号，和实测的 36 行高对不上，选中态还留着
    // 蓝色竖条（实测 UU 只有浅灰圆角块，没有竖条）。
    //
    // 设备行：在线点 + 平台色块 + 单行名称。实测 UU 的左侧图标是 21 见方，
    // 名称 14.5；行高 36，与分组标题同高，列表密度约为原来的一半。
    Widget deviceItem(Peer peer) {
      final name = peer.alias.isNotEmpty
          ? peer.alias
          : (peer.hostname.isNotEmpty ? peer.hostname : peer.id);
      return Obx(() {
        final selected = stateGlobal.selectedPeer.value?.id == peer.id;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: UU.panePaddingH),
          child: Material(
            color: selected ? UU.paneSelected(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(UU.rowRadius),
            child: InkWell(
              onTap: () {
                // uistyle: 照 UU —— 点设备进详情；「全部设备」是另一态，互斥切换。
                ConnectionPage.showAllDevices.value = false;
                stateGlobal.selectedPeer.value =
                    (selected) ? null : peer;
              },
              hoverColor: selected
                  ? Colors.transparent
                  : UU.fg(context).withOpacity(0.04),
              borderRadius: BorderRadius.circular(UU.rowRadius),
              child: SizedBox(
                height: UU.rowHeight,
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    // 在线点常驻占位：离线时透明，保证图标列对齐
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: peer.online
                            ? const Color(0xFF34C759)
                            : Colors.transparent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    UUDeviceBadge(
                        platform: peer.platform,
                        size: 21,
                        online: peer.online),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: UU.deviceText.copyWith(
                            color: UU.fg(context)),
                      ),
                    ),
                    // 多机并行：为该设备单独开一个会话窗口，主控可同时挂多台
                    if (peer.online)
                      Tooltip(
                        message: '在新窗口打开',
                        child: InkResponse(
                          onTap: () =>
                              rustDeskWinManager.newRemoteDesktop(peer.id),
                          radius: 13,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(Icons.open_in_new,
                                size: 14,
                                color: UU.fg3(context).withOpacity(0.8)),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          ),
        );
      });
    }

    /// 多机协作：在线设备各开一个会话窗口（上限 4 台）。
    /// rotate  = 轮换操作：切到哪台，哪台恢复原画质并可输入，其余降载
    /// monitor = 并排监看：全部低画质 + 只读，适合看进度
    Future<void> openMultiSessions(List<Peer> peers, String mode) async {
      const maxParallelSessions = 4;
      final targets =
          peers.where((p) => p.online).take(maxParallelSessions).toList();
      for (final p in targets) {
        await rustDeskWinManager.newRemoteDesktop(
          p.id,
          extraParams: {'multi_mode': mode},
        );
      }
    }

    final deviceList = gFFI.recentPeersModel;
    return ChangeNotifierProvider<Peers>.value(
      value: deviceList,
      child: Consumer<Peers>(
        builder: (context, model, _) {
          final peers = _leftPeers(model);
          final onlineCount = peers.where((p) => p.online).length;
          if (!_autoSelectedOnce && peers.isNotEmpty) {
            _autoSelectedOnce = true;
            final first = peers.first;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (stateGlobal.selectedPeer.value == null) {
                stateGlobal.selectedPeer.value = first;
              }
            });
          }
          return Container(
            width: leftWidth,
            color: UU.paneBg(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // uistyle: 照 UU 删掉左栏顶部的 logo + 产品名。
                // UU 的左栏从分组直接开始，「我的设备」中心线在 y=82 —— 也就是
                // 52 的标题栏 + 半个行高；红黄绿由系统绘制，这里只留白并接管拖动。
                const _UULeftPaneHeader(),
                // uistyle: 权限只留一行摘要（照 UU 的闸门），点开才是模态窗
                const Padding(
                  padding: EdgeInsets.fromLTRB(6, 0, 6, 2),
                  child: _GuideBar(),
                ),
                // 分组 1「我的设备」：整行可点收起，右侧挂多机入口
                UUGroupHeader(
                  icon: Icons.devices,
                  label: '我的设备',
                  expanded: _devicesGroupOpen,
                  onTap: () =>
                      setState(() => _devicesGroupOpen = !_devicesGroupOpen),
                  trailing: onlineCount > 1
                      ? PopupMenuButton<String>(
                          tooltip: '多机协作（最多 4 台）',
                          padding: EdgeInsets.zero,
                          icon: Icon(Icons.grid_view_rounded,
                              size: 16, color: UU.fg3(context)),
                          onSelected: (mode) =>
                              openMultiSessions(peers, mode),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: kMultiSessionModeRotate,
                              child: Text('轮换操作 · 4 台'),
                            ),
                            PopupMenuItem(
                              value: kMultiSessionModeMonitor,
                              child: Text('并排监看 · 4 台'),
                            ),
                          ],
                        )
                      : null,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _leftPaneScrollController,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_devicesGroupOpen) ...[
                          ...peers.map(deviceItem).toList(),
                          // 「全部设备」贴在设备组末尾 —— UU 也是把入口放在组内。
                          // 点它进「全部设备」列表态：既清掉选中设备（否则右栏
                          // 还是详情），也把 showAllDevices 置为真。
                          Obx(() => UUNavRow(
                                icon: Icons.grid_view_rounded,
                                label: '全部设备',
                                selected: ConnectionPage.showAllDevices.value,
                                onTap: () {
                                  stateGlobal.selectedPeer.value = null;
                                  ConnectionPage.showAllDevices.value = true;
                                },
                              )),
                        ],
                        const SizedBox(height: 6),
                        // 分组 2「远程协助」
                        UUGroupHeader(
                          icon: Icons.account_tree_outlined,
                          label: '远程协助',
                          expanded: _helpGroupOpen,
                          onTap: () =>
                              setState(() => _helpGroupOpen = !_helpGroupOpen),
                        ),
                        if (_helpGroupOpen) ...[
                          // 开始协助 = 输入对方 ID 直接连（UU 的同一入口）
                          Obx(() => UUNavRow(
                                icon: Icons.add_box_outlined,
                                label: '开始协助',
                                selected: !ConnectionPage.showAllDevices.value &&
                                    stateGlobal.selectedPeer.value == null,
                                onTap: () {
                                  ConnectionPage.showAllDevices.value = false;
                                  stateGlobal.selectedPeer.value = null;
                                  gFFI.peerTabModel
                                      .setCurrentTab(PeerTabIndex.recent.index);
                                },
                              )),
                          // 收藏设备 = 收藏列表
                          UUNavRow(
                            icon: Icons.bookmark_border,
                            label: '收藏设备',
                            onTap: () {
                              stateGlobal.selectedPeer.value = null;
                              ConnectionPage.showAllDevices.value = true;
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                // uistyle: UU 左栏底部是空的，但本机 ID 是这个工具的必要信息
                // （别人得知道 ID 才能连进来），降级成一行 12.5 的小字保留，
                // 不再占一整块。设置入口已移到右上角的 ☰ 里。
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: ListenableBuilder(
                    listenable: gFFI.serverModel.serverId,
                    builder: (_, __) => GestureDetector(
                      onDoubleTap: () {
                        Clipboard.setData(
                            ClipboardData(text: gFFI.serverModel.serverId.text));
                        showToast(translate('Copied'));
                      },
                      child: Row(
                        children: [
                          Text('本机 ID',
                              style: TextStyle(
                                  fontSize: 11.5, color: UU.fg3(context))),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              gFFI.serverModel.serverId.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  letterSpacing: 0.3,
                                  color: UU.fg2(context)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  buildRightPane(BuildContext context) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: ConnectionPage(),
    );
  }

  buildIDBoard(BuildContext context) {
    final model = gFFI.serverModel;
    return Container(
      margin: const EdgeInsets.only(left: 20, right: 11),
      height: 57,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Container(
            width: 2,
            decoration: const BoxDecoration(color: MyTheme.accent),
          ).marginOnly(top: 5),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 25,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          translate("ID"),
                          style: TextStyle(
                              fontSize: 16,
                              color: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.color
                                  ?.withOpacity(0.5)),
                        ).marginOnly(top: 5),
                        buildPopupMenu(context)
                      ],
                    ),
                  ),
                  Flexible(
                    child: GestureDetector(
                      onDoubleTap: () {
                        Clipboard.setData(
                            ClipboardData(text: model.serverId.text));
                        showToast(translate("Copied"));
                      },
                      child: TextFormField(
                        controller: model.serverId,
                        readOnly: true,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.only(top: 10, bottom: 10),
                        ),
                        style: TextStyle(
                          fontSize: 25,
                        ),
                      ).workaroundFreezeLinuxMint(),
                    ),
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildPopupMenu(BuildContext context) {
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    RxBool hover = false.obs;
    return InkWell(
      onTap: DesktopTabPage.onAddSetting,
      child: Tooltip(
        message: translate('Settings'),
        child: Obx(
          () => CircleAvatar(
            radius: 15,
            backgroundColor: hover.value
                ? Theme.of(context).scaffoldBackgroundColor
                : Theme.of(context).colorScheme.background,
            child: Icon(
              Icons.more_vert_outlined,
              size: 20,
              color: hover.value ? textColor : textColor?.withOpacity(0.5),
            ),
          ),
        ),
      ),
      onHover: (value) => hover.value = value,
    );
  }

  buildPasswordBoard(BuildContext context) {
    return ChangeNotifierProvider.value(
        value: gFFI.serverModel,
        child: Consumer<ServerModel>(
          builder: (context, model, child) {
            return buildPasswordBoard2(context, model);
          },
        ));
  }

  buildPasswordBoard2(BuildContext context, ServerModel model) {
    RxBool refreshHover = false.obs;
    RxBool editHover = false.obs;
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    final showOneTime = model.approveMode != 'click' &&
        model.verificationMethod != kUsePermanentPassword;
    return Container(
      margin: EdgeInsets.only(left: 20.0, right: 16, top: 13, bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Container(
            width: 2,
            height: 52,
            decoration: BoxDecoration(color: MyTheme.accent),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AutoSizeText(
                    translate("One-time Password"),
                    style: TextStyle(
                        fontSize: 16, color: textColor?.withOpacity(0.5)),
                    maxLines: 1,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onDoubleTap: () {
                            if (showOneTime) {
                              Clipboard.setData(
                                  ClipboardData(text: model.serverPasswd.text));
                              showToast(translate("Copied"));
                            }
                          },
                          child: TextFormField(
                            controller: model.serverPasswd,
                            readOnly: true,
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              contentPadding:
                                  EdgeInsets.only(top: 14, bottom: 10),
                            ),
                            style: TextStyle(fontSize: 17),
                          ).workaroundFreezeLinuxMint(),
                        ),
                      ),
                      if (showOneTime)
                        AnimatedRotationWidget(
                          onPressed: () => bind.mainUpdateTemporaryPassword(),
                          child: Tooltip(
                            message: translate('Refresh Password'),
                            child: Obx(() => RotatedBox(
                                quarterTurns: 2,
                                child: Icon(
                                  Icons.refresh,
                                  color: refreshHover.value
                                      ? textColor
                                      : Color(0xFFDDDDDD),
                                  size: 22,
                                ))),
                          ),
                          onHover: (value) => refreshHover.value = value,
                        ).marginOnly(right: 8, top: 4),
                      if (!bind.isDisableSettings())
                        InkWell(
                          child: Tooltip(
                            message: translate('Change Password'),
                            child: Obx(
                              () => Icon(
                                Icons.edit,
                                color: editHover.value
                                    ? textColor
                                    : Color(0xFFDDDDDD),
                                size: 22,
                              ).marginOnly(right: 8, top: 4),
                            ),
                          ),
                          onTap: () => DesktopSettingPage.switch2page(
                              SettingsTabKey.safety),
                          onHover: (value) => editHover.value = value,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  buildTip(BuildContext context) {
    final isOutgoingOnly = bind.isOutgoingOnly();
    return Padding(
      padding:
          const EdgeInsets.only(left: 20.0, right: 16, top: 16.0, bottom: 5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              if (!isOutgoingOnly)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    translate("Your Desktop"),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
            ],
          ),
          SizedBox(
            height: 10.0,
          ),
          if (!isOutgoingOnly)
            Text(
              translate("desk_tip"),
              overflow: TextOverflow.clip,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (isOutgoingOnly)
            Text(
              translate("outgoing_only_desk_tip"),
              overflow: TextOverflow.clip,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  Widget buildHelpCards(String updateUrl) {
    if (isWindows &&
        !bind.isDisableInstallation() &&
        bind.mainIsInstalled() &&
        !bind.isOutgoingOnly() &&
        !mainGetBoolOptionSync(kOptionStopService) &&
        !bind.mainIsInstalledDaemon(prompt: false)) {
      return buildInstallCard("", "install_daemon_tip", "Install", () async {
        await rustDeskWinManager.closeAllSubWindows();
        await start_service(true);
      });
    }
    if (!bind.isCustomClient() &&
        updateUrl.isNotEmpty &&
        !isCardClosed &&
        bind.mainUriPrefixSync().contains('rustdesk')) {
      final isToUpdate = (isWindows || isMacOS) && bind.mainIsInstalled();
      String btnText = isToUpdate ? 'Update' : 'Download';
      GestureTapCallback onPressed = () async {
        final Uri url = Uri.parse('https://rustdesk.com/download');
        await launchUrl(url);
      };
      if (isToUpdate) {
        onPressed = () {
          handleUpdate(updateUrl);
        };
      }
      return buildInstallCard(
          "Status",
          "${translate("new-version-of-{${bind.mainGetAppNameSync()}}-tip")} (${bind.mainGetNewVersion()}).",
          btnText,
          onPressed,
          closeButton: true,
          help: isToUpdate ? 'Changelog' : null,
          link: isToUpdate
              ? 'https://github.com/rustdesk/rustdesk/releases/tag/${bind.mainGetNewVersion()}'
              : null);
    }
    if (systemError.isNotEmpty) {
      return buildInstallCard("", systemError, "", () {});
    }

    if (isWindows && !bind.isDisableInstallation()) {
      if (!bind.mainIsInstalled()) {
        return buildInstallCard(
            "", bind.isOutgoingOnly() ? "" : "install_tip", "Install",
            () async {
          await rustDeskWinManager.closeAllSubWindows();
          bind.mainGotoInstall();
        });
      } else if (bind.mainIsInstalledLowerVersion()) {
        return buildInstallCard(
            "Status", "Your installation is lower version.", "Click to upgrade",
            () async {
          await rustDeskWinManager.closeAllSubWindows();
          bind.mainUpdateMe();
        });
      }
    } else if (isMacOS) {
      final isOutgoingOnly = bind.isOutgoingOnly();
      if (!(isOutgoingOnly || bind.mainIsCanScreenRecording(prompt: false))) {
        return buildInstallCard("Permissions", "config_screen", "Configure",
            () async {
          bind.mainIsCanScreenRecording(prompt: true);
          // macOS shows the request prompt only once per app, so later
          // presses would do nothing without opening the settings pane.
          launchUrl(Uri.parse(
              'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'));
          watchIsCanScreenRecording = true;
        }, help: 'Help', link: translate("doc_mac_permission"));
      } else if (!isOutgoingOnly && !bind.mainIsProcessTrusted(prompt: false)) {
        return buildInstallCard("Permissions", "config_acc", "Configure",
            () async {
          bind.mainIsProcessTrusted(prompt: true);
          watchIsProcessTrust = true;
        }, help: 'Help', link: translate("doc_mac_permission"));
      } else if (!bind.mainIsCanInputMonitoring(prompt: false)) {
        return buildInstallCard("Permissions", "config_input", "Configure",
            () async {
          bind.mainIsCanInputMonitoring(prompt: true);
          watchIsInputMonitoring = true;
        }, help: 'Help', link: translate("doc_mac_permission"));
      } else if (!isOutgoingOnly &&
          !svcStopped.value &&
          bind.mainIsInstalled() &&
          !bind.mainIsInstalledDaemon(prompt: false)) {
        return buildInstallCard("", "install_daemon_tip", "Install", () async {
          bind.mainIsInstalledDaemon(prompt: true);
        });
      }
      //// Disable microphone configuration for macOS. We will request the permission when needed.
      // else if ((await osxCanRecordAudio() !=
      //     PermissionAuthorizeType.authorized)) {
      //   return buildInstallCard("Permissions", "config_microphone", "Configure",
      //       () async {
      //     osxRequestAudio();
      //     watchIsCanRecordAudio = true;
      //   });
      // }
    } else if (isLinux) {
      if (bind.isOutgoingOnly()) {
        return Container();
      }
      final LinuxCards = <Widget>[];
      final drmSupported = bind.mainIsInstalled() &&
          bind.mainGetCommonSync(key: 'is-drm-capture-supported') == 'true';
      if (drmSupported && mainGetBoolOptionSync(kOptionAllowDrmCapture)) {
        // DRM capture reaches the session and the login screen: no warning.
      } else if (drmSupported &&
          !isOptionFixed(kOptionAllowDrmCapture) &&
          !bind.isDisableSettings()) {
        final currentIsWayland = bind.mainCurrentIsWayland();
        if (currentIsWayland || bind.mainIsLoginWayland()) {
          LinuxCards.add(buildInstallCard(
              "Warning",
              currentIsWayland ? "wayland-drm-tip" : "login-wayland-drm-tip",
              "Enable", () async {
            await mainSetBoolOption(kOptionAllowDrmCapture, true);
            setState(() {});
          },
              marginTop: LinuxCards.isEmpty ? 20.0 : 5.0,
              help: 'Help',
              link: currentIsWayland
                  ? 'https://rustdesk.com/docs/en/client/linux/#x11-required'
                  : 'https://rustdesk.com/docs/en/client/linux/#login-screen'));
        }
      } else if (bind.mainCurrentIsWayland()) {
        LinuxCards.add(buildInstallCard(
            "Warning", "wayland_experiment_tip", "", () async {},
            marginTop: LinuxCards.isEmpty ? 20.0 : 5.0,
            help: 'Help',
            link: 'https://rustdesk.com/docs/en/client/linux/#x11-required'));
      } else if (bind.mainIsLoginWayland()) {
        LinuxCards.add(buildInstallCard("Warning",
            "Login screen using Wayland is not supported", "", () async {},
            marginTop: LinuxCards.isEmpty ? 20.0 : 5.0,
            help: 'Help',
            link: 'https://rustdesk.com/docs/en/client/linux/#login-screen'));
      }
      if (LinuxCards.isNotEmpty) {
        return Column(
          children: LinuxCards,
        );
      }
    }
    if (bind.isIncomingOnly()) {
      final quitButtonText =
          bind.mainGetBuildinOption(key: kOptionQuitButtonText).trim();
      return Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton(
          onPressed: () {
            SystemNavigator.pop(); // Close the application
            // https://github.com/flutter/flutter/issues/66631
            if (isWindows) {
              exit(0);
            }
          },
          child: Text(quitButtonText.isEmpty ? translate('Quit') : quitButtonText),
        ),
      ).marginAll(14);
    }
    return Container();
  }

  Widget buildInstallCard(String title, String content, String btnText,
      GestureTapCallback onPressed,
      {double marginTop = 20.0,
      String? help,
      String? link,
      bool? closeButton,
      String? closeOption}) {
    if (bind.mainGetBuildinOption(key: kOptionHideHelpCards) == 'Y' &&
        content != 'install_daemon_tip') {
      return const SizedBox();
    }
    void closeCard() async {
      if (closeOption != null) {
        await bind.mainSetLocalOption(key: closeOption, value: 'N');
        if (bind.mainGetLocalOption(key: closeOption) == 'N') {
          setState(() {
            isCardClosed = true;
          });
        }
      } else {
        setState(() {
          isCardClosed = true;
        });
      }
    }

    return Stack(
      children: [
        Container(
          margin: EdgeInsets.fromLTRB(
              0, marginTop, 0, bind.isIncomingOnly() ? marginTop : 0),
          child: Container(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color.fromARGB(255, 226, 66, 188),
                  Color.fromARGB(255, 244, 114, 124),
                ],
              )),
              padding: EdgeInsets.all(20),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: (title.isNotEmpty
                          ? <Widget>[
                              Center(
                                  child: Text(
                                translate(title),
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17),
                              ).marginOnly(bottom: 6)),
                            ]
                          : <Widget>[]) +
                      <Widget>[
                        if (content.isNotEmpty)
                          Text(
                            translate(content),
                            style: TextStyle(
                                height: 1.5,
                                color: Colors.white,
                                fontWeight: FontWeight.normal,
                                fontSize: 15),
                          ).marginOnly(bottom: 20)
                      ] +
                      (btnText.isNotEmpty
                          ? <Widget>[
                              Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    FixedWidthButton(
                                      width: 150,
                                      padding: 8,
                                      isOutline: true,
                                      text: translate(btnText),
                                      textColor: Colors.white,
                                      borderColor: Colors.white,
                                      textSize: 20,
                                      radius: 10,
                                      onTap: onPressed,
                                    )
                                  ])
                            ]
                          : <Widget>[]) +
                      (help != null
                          ? <Widget>[
                              Center(
                                  child: InkWell(
                                      onTap: () async =>
                                          await launchUrl(Uri.parse(link!)),
                                      child: Text(
                                        translate(help),
                                        style: TextStyle(
                                            decoration:
                                                TextDecoration.underline,
                                            color: Colors.white,
                                            fontSize: 14),
                                      )).marginOnly(top: 6)),
                            ]
                          : <Widget>[]))),
        ),
        if (closeButton != null && closeButton == true)
          Positioned(
            top: 18,
            right: 0,
            child: IconButton(
              icon: Icon(
                Icons.close,
                color: Colors.white,
                size: 20,
              ),
              onPressed: closeCard,
            ),
          ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    // uistyle: 左栏「我的设备」读的是 gFFI.recentPeersModel，而它只在 Rust 侧
    // 推送 LoadEvent.recent 时才有数据。原版没有左栏设备列表，也没有任何人在
    // 启动时触发这次加载，导致列表永远是空的（显示「暂无最近设备」）。
    // 这里在首页初始化时主动拉一次；连上设备后 Rust 侧会自己再推一次。
    bind.mainLoadRecentPeers();
    // uistyle: 地址簿（服务端设备清单）每次拉到新数据都会从 Rust 侧推一次
    // LoadEvent.addressBook，abModel.peersModel 收到后 notifyListeners；
    // 这里跟着重建一次左栏，让「登录后看到全账号设备」立刻生效。
    gFFI.abModel.peersModel.addListener(_onAbChanged);
    // 登录 / 退出也要重算左栏数据源。
    _accountWorker = ever(gFFI.userModel.userName, (_) => setState(() {}));
    // uistyle: 没登录时把登录卡片弹出来。账号在服务端，第一次打开这台机器
    // 一定处于未登录状态，弹一次引导登录；登录过就再也不会自己弹。
    // 注意 barrierDismissible 留 true —— 服务端连不上时用户还能先关掉用别处。
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || bind.isOutgoingOnly()) return;
      if (gFFI.userModel.isLogin) return;
      showDialog(
        context: context,
        barrierDismissible: true,
        builder: (_) => const UUAccountDialog(),
      );
    });
    _updateTimer = periodic_immediate(const Duration(seconds: 1), () async {
      await gFFI.serverModel.fetchID();
      final error = await bind.mainGetError();
      if (systemError != error) {
        systemError = error;
        setState(() {});
      }
      final v = await mainGetBoolOption(kOptionStopService);
      if (v != svcStopped.value) {
        svcStopped.value = v;
        setState(() {});
      }
      if (watchIsCanScreenRecording) {
        if (bind.mainIsCanScreenRecording(prompt: false)) {
          watchIsCanScreenRecording = false;
          setState(() {});
        }
      }
      if (watchIsProcessTrust) {
        if (bind.mainIsProcessTrusted(prompt: false)) {
          watchIsProcessTrust = false;
          setState(() {});
        }
      }
      if (watchIsInputMonitoring) {
        if (bind.mainIsCanInputMonitoring(prompt: false)) {
          watchIsInputMonitoring = false;
          // Do not notify for now.
          // Monitoring may not take effect until the process is restarted.
          // rustDeskWinManager.call(
          //     WindowType.RemoteDesktop, kWindowDisableGrabKeyboard, '');
          setState(() {});
        }
      }
      if (watchIsCanRecordAudio) {
        if (isMacOS) {
          Future.microtask(() async {
            if ((await osxCanRecordAudio() ==
                PermissionAuthorizeType.authorized)) {
              watchIsCanRecordAudio = false;
              setState(() {});
            }
          });
        } else {
          watchIsCanRecordAudio = false;
          setState(() {});
        }
      }
    });
    Get.put<RxBool>(svcStopped, tag: 'stop-service');
    rustDeskWinManager.registerActiveWindowListener(onActiveWindowChanged);

    screenToMap(window_size.Screen screen) => {
          'frame': {
            'l': screen.frame.left,
            't': screen.frame.top,
            'r': screen.frame.right,
            'b': screen.frame.bottom,
          },
          'visibleFrame': {
            'l': screen.visibleFrame.left,
            't': screen.visibleFrame.top,
            'r': screen.visibleFrame.right,
            'b': screen.visibleFrame.bottom,
          },
          'scaleFactor': screen.scaleFactor,
        };

    bool isChattyMethod(String methodName) {
      switch (methodName) {
        case kWindowBumpMouse: return true;
      }

      return false;
    }

    rustDeskWinManager.setMethodHandler((call, fromWindowId) async {
      if (!isChattyMethod(call.method)) {
        debugPrint(
          "[Main] call ${call.method} with args ${call.arguments} from window $fromWindowId");
      }
      if (call.method == kWindowMainWindowOnTop) {
        windowOnTop(null);
      } else if (call.method == kWindowRefreshCurrentUser) {
        gFFI.userModel.refreshCurrentUser();
      } else if (call.method == kWindowGetScreenList) {
        return jsonEncode(
            (await window_size.getScreenList()).map(screenToMap).toList());
      } else if (call.method == kWindowActionRebuild) {
        reloadCurrentWindow();
      } else if (call.method == kWindowEventShow) {
        await rustDeskWinManager.registerActiveWindow(call.arguments["id"]);
      } else if (call.method == kWindowEventHide) {
        await rustDeskWinManager.unregisterActiveWindow(call.arguments['id']);
      } else if (call.method == kWindowConnect) {
        await connectMainDesktop(
          call.arguments['id'],
          isFileTransfer: call.arguments['isFileTransfer'],
          isViewCamera: call.arguments['isViewCamera'],
          isTerminal: call.arguments['isTerminal'],
          isTcpTunneling: call.arguments['isTcpTunneling'],
          isRDP: call.arguments['isRDP'],
          password: call.arguments['password'],
          forceRelay: call.arguments['forceRelay'],
          connToken: call.arguments['connToken'],
          loginMethod: call.arguments['loginMethod'] ?? '',
        );
      } else if (call.method == kWindowBumpMouse) {
        return RdPlatformChannel.instance.bumpMouse(
          dx: call.arguments['dx'],
          dy: call.arguments['dy']);
      } else if (call.method == kWindowEventMoveTabToNewWindow) {
        final args = call.arguments.split(',');
        int? windowId;
        try {
          windowId = int.parse(args[0]);
        } catch (e) {
          debugPrint("Failed to parse window id '${call.arguments}': $e");
        }
        WindowType? windowType;
        try {
          windowType = WindowType.values.byName(args[3]);
        } catch (e) {
          debugPrint("Failed to parse window type '${call.arguments}': $e");
        }
        if (windowId != null && windowType != null) {
          await rustDeskWinManager.moveTabToNewWindow(
              windowId, args[1], args[2], windowType);
        }
      } else if (call.method == kWindowEventOpenMonitorSession) {
        final args = jsonDecode(call.arguments);
        final windowId = args['window_id'] as int;
        final peerId = args['peer_id'] as String;
        final display = args['display'] as int;
        final displayCount = args['display_count'] as int;
        final windowType = args['window_type'] as int;
        final screenRect = parseParamScreenRect(args);
        await rustDeskWinManager.openMonitorSession(
            windowId, peerId, display, displayCount, screenRect, windowType);
      } else if (call.method == kWindowEventRemoteWindowCoords) {
        final windowId = int.tryParse(call.arguments);
        if (windowId != null) {
          return jsonEncode(
              await rustDeskWinManager.getOtherRemoteWindowCoords(windowId));
        }
      }
    });
    _uniLinksSubscription = listenUniLinks();

    if (bind.isIncomingOnly()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _updateWindowSize();
      });
    }
    WidgetsBinding.instance.addObserver(this);
  }

  _updateWindowSize() {
    RenderObject? renderObject = _childKey.currentContext?.findRenderObject();
    if (renderObject == null) {
      return;
    }
    if (renderObject is RenderBox) {
      final size = renderObject.size;
      if (size != imcomingOnlyHomeSize) {
        imcomingOnlyHomeSize = size;
        windowManager.setSize(getIncomingOnlyHomeSize());
      }
    }
  }

  void _onAbChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _uniLinksSubscription?.cancel();
    Get.delete<RxBool>(tag: 'stop-service');
    _updateTimer?.cancel();
    gFFI.abModel.peersModel.removeListener(_onAbChanged);
    _accountWorker?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      shouldBeBlocked(_block, canBeBlocked);
    }
  }
}

void setPasswordDialog({VoidCallback? notEmptyCallback}) async {
  final p0 = TextEditingController(text: "");
  final p1 = TextEditingController(text: "");
  var errMsg0 = "";
  var errMsg1 = "";
  final localPasswordSet =
      (await bind.mainGetCommon(key: "local-permanent-password-set")) == "true";
  final permanentPasswordSet =
      (await bind.mainGetCommon(key: "permanent-password-set")) == "true";
  final presetPassword = permanentPasswordSet && !localPasswordSet;
  var canSubmit = false;
  final RxString rxPass = "".obs;
  final rules = [
    DigitValidationRule(),
    UppercaseValidationRule(),
    LowercaseValidationRule(),
    // SpecialCharacterValidationRule(),
    MinCharactersValidationRule(8),
  ];
  final maxLength = bind.mainMaxEncryptLen();
  final statusTip = localPasswordSet
      ? translate('password-hidden-tip')
      : (presetPassword ? translate('preset-password-in-use-tip') : '');
  final showStatusTipOnMobile =
      statusTip.isNotEmpty && !isDesktop && !isWebDesktop;

  gFFI.dialogManager.show((setState, close, context) {
    updateCanSubmit() {
      canSubmit = p0.text.trim().isNotEmpty || p1.text.trim().isNotEmpty;
    }

    submit() async {
      if (!canSubmit) {
        return;
      }
      setState(() {
        errMsg0 = "";
        errMsg1 = "";
      });
      final pass = p0.text.trim();
      if (pass.isNotEmpty) {
        final Iterable violations = rules.where((r) => !r.validate(pass));
        if (violations.isNotEmpty) {
          setState(() {
            errMsg0 =
                '${translate('Prompt')}: ${violations.map((r) => r.name).join(', ')}';
          });
          return;
        }
      }
      if (p1.text.trim() != pass) {
        setState(() {
          errMsg1 =
              '${translate('Prompt')}: ${translate("The confirmation is not identical.")}';
        });
        return;
      }
      final ok = await bind.mainSetPermanentPasswordWithResult(password: pass);
      if (!ok) {
        setState(() {
          errMsg0 = '${translate('Prompt')}: ${translate("Failed")}';
        });
        return;
      }
      if (pass.isNotEmpty) {
        notEmptyCallback?.call();
      }
      close();
    }

    return CustomAlertDialog(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.key, color: MyTheme.accent),
          Text(translate("Set Password")).paddingOnly(left: 10),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 500),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: showStatusTipOnMobile ? 0.0 : 6.0,
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: translate('Password'),
                        errorText: errMsg0.isNotEmpty ? errMsg0 : null),
                    controller: p0,
                    autofocus: true,
                    onChanged: (value) {
                      rxPass.value = value.trim();
                      setState(() {
                        errMsg0 = '';
                        updateCanSubmit();
                      });
                    },
                    maxLength: maxLength,
                  ).workaroundFreezeLinuxMint(),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(child: PasswordStrengthIndicator(password: rxPass)),
              ],
            ).marginOnly(top: 2, bottom: showStatusTipOnMobile ? 2 : 8),
            SizedBox(
              height: showStatusTipOnMobile ? 0.0 : 8.0,
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: translate('Confirmation'),
                        errorText: errMsg1.isNotEmpty ? errMsg1 : null),
                    controller: p1,
                    onChanged: (value) {
                      setState(() {
                        errMsg1 = '';
                        updateCanSubmit();
                      });
                    },
                    maxLength: maxLength,
                  ).workaroundFreezeLinuxMint(),
                ),
              ],
            ),
            if (statusTip.isNotEmpty)
              Row(
                children: [
                  Icon(Icons.info, color: Colors.amber, size: 20)
                      .marginOnly(right: 6),
                  Expanded(
                      child: Text(
                    statusTip,
                    style: const TextStyle(fontSize: 15, height: 1.1),
                  ))
                ],
              ).marginOnly(top: 6, bottom: 2),
            SizedBox(
              height: showStatusTipOnMobile ? 0.0 : 8.0,
            ),
            Obx(() => Wrap(
                  runSpacing: showStatusTipOnMobile ? 2.0 : 8.0,
                  spacing: 4,
                  children: rules.map((e) {
                    var checked = e.validate(rxPass.value.trim());
                    return Chip(
                        label: Text(
                          e.name,
                          style: TextStyle(
                              color: checked
                                  ? const Color(0xFF0A9471)
                                  : Color.fromARGB(255, 198, 86, 157)),
                        ),
                        backgroundColor: checked
                            ? const Color(0xFFD0F7ED)
                            : Color.fromARGB(255, 247, 205, 232));
                  }).toList(),
                ))
          ],
        ),
      ),
      actions: (() {
        final cancelButton = dialogButton(
          "Cancel",
          icon: Icon(Icons.close_rounded),
          onPressed: close,
          isOutline: true,
        );
        final removeButton = dialogButton(
          "Remove",
          icon: Icon(Icons.delete_outline_rounded),
          onPressed: () async {
            setState(() {
              errMsg0 = "";
              errMsg1 = "";
            });
            final ok =
                await bind.mainSetPermanentPasswordWithResult(password: "");
            if (!ok) {
              setState(() {
                errMsg0 = '${translate('Prompt')}: ${translate("Failed")}';
              });
              return;
            }
            close();
          },
          buttonStyle: ButtonStyle(
              backgroundColor: MaterialStatePropertyAll(Colors.red)),
        );
        final okButton = dialogButton(
          "OK",
          icon: Icon(Icons.done_rounded),
          onPressed: canSubmit ? submit : null,
        );
        if (!isDesktop && !isWebDesktop && localPasswordSet) {
          return [
            Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    cancelButton,
                    const SizedBox(width: 4),
                    removeButton,
                    const SizedBox(width: 4),
                    okButton,
                  ],
                ),
              ),
            ),
          ];
        }
        return [
          cancelButton,
          if (localPasswordSet) removeButton,
          okButton,
        ];
      })(),
      onSubmit: canSubmit ? submit : null,
      onCancel: close,
    );
  });
}

/// uistyle: 照 UU 的权限闸门 —— 首页只留一行摘要，点开才是模态窗。
/// 原来常驻四项清单会把「我的设备」整体往下推，而且开完不消失、不会变绿，
/// 用户既看不出进度，也感觉没做完。现在摘要全开启后整行消失。
class _GuideBar extends StatefulWidget {
  const _GuideBar();

  @override
  State<_GuideBar> createState() => _GuideBarState();
}

class _GuideBarState extends State<_GuideBar> {
  Timer? _timer;

  // 只记「缺什么」，同一份状态同时喂给摘要行和模态窗
  bool _missScreen = false;
  bool _missAccess = false;
  bool _missInput = false;
  bool _missService = false;

  int get _missingCount =>
      (_missScreen ? 1 : 0) +
      (_missAccess ? 1 : 0) +
      (_missInput ? 1 : 0) +
      (_missService ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _refresh() {
    var missScreen = false;
    var missAccess = false;
    var missInput = false;
    var missService = false;
    try {
      final outgoingOnly = bind.isOutgoingOnly();
      if (isMacOS) {
        if (!outgoingOnly) {
          missScreen = !bind.mainIsCanScreenRecording(prompt: false);
          missAccess = !bind.mainIsProcessTrusted(prompt: false);
        }
        missInput = !bind.mainIsCanInputMonitoring(prompt: false);
      }
      if (!outgoingOnly &&
          bind.mainIsInstalled() &&
          !bind.mainIsInstalledDaemon(prompt: false)) {
        missService = true;
      }
    } catch (e) {
      debugPrint('perm check failed: $e');
      return;
    }
    if (!mounted) return;
    if (missScreen != _missScreen ||
        missAccess != _missAccess ||
        missInput != _missInput ||
        missService != _missService) {
      setState(() {
        _missScreen = missScreen;
        _missAccess = missAccess;
        _missInput = missInput;
        _missService = missService;
      });
    }
  }

  void _openAccessibility() {
    bind.mainIsProcessTrusted(prompt: true);
    launchUrl(Uri.parse(
        'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'));
  }

  void _openScreenRecording() {
    bind.mainIsCanScreenRecording(prompt: true);
    // macOS 每个进程只弹一次授权框，之后再点只能靠深链打开设置面板
    launchUrl(Uri.parse(
        'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'));
  }

  void _openInputMonitoring() {
    bind.mainIsCanInputMonitoring(prompt: true);
    launchUrl(Uri.parse(
        'x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent'));
  }

  /// 授权后必须换进程才生效（尤其屏幕录制），这里替用户完成「退出并重开」。
  /// 用 sh 延迟 0.6s 再 open，避开主进程还没退出时的单实例锁。
  Future<void> _restartApp() async {
    try {
      final exe = Platform.resolvedExecutable;
      if (isMacOS && exe.contains('/Contents/MacOS/')) {
        final bundle = exe.split('/Contents/MacOS/').first;
        await Process.start(
          '/bin/sh',
          ['-c', 'sleep 0.6; open "\$0"', bundle],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.start(exe, const [], mode: ProcessStartMode.detached);
      }
    } catch (e) {
      debugPrint('restart failed: $e');
      // 重开失败就别退：直接 exit 会把用户晾在「应用关了又没起来」的境地
      return;
    }
    exit(0);
  }

  @override
  Widget build(BuildContext context) {
    if (_missingCount == 0) return const SizedBox.shrink();
    const warn = Color(0xFFD9902B);
    return InkWell(
      onTap: _openDialog,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: warn.withOpacity(0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, size: 14, color: warn),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                // Windows/Linux 上缺的只有「系统服务」，叫「权限」不准确
                (isMacOS ? '权限待开启 ' : '服务待开启 ') + '$_missingCount 项',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: warn),
              ),
            ),
            const Text('去处理',
                style: TextStyle(fontSize: 13.5, color: warn)),
            const Icon(Icons.chevron_right, size: 14, color: warn),
          ],
        ),
      ),
    );
  }

  Future<void> _openDialog() async {
    const warn = Color(0xFFD9902B);
    const green = Color(0xFF34C759);

    await showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.28),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          // 用户从系统设置勾完回来时，把 ✓ 一起刷出来，不用关窗重开
          void go(VoidCallback open) {
            open();
            Future.delayed(const Duration(milliseconds: 1200), () {
              if (!mounted) return;
              _refresh();
              setDlg(() {});
            });
          }

        final tc = Theme.of(ctx).textTheme.titleLarge?.color ?? Colors.black;
        final muted = tc.withOpacity(0.5);
        final rowBg = Color.alphaBlend(
            tc.withOpacity(0.04), Theme.of(ctx).scaffoldBackgroundColor);

        Widget row({
          required IconData icon,
          required String title,
          required String desc,
          required bool ok,
          required VoidCallback? onTap,
          bool dimmed = false,
        }) {
          return Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
            decoration: BoxDecoration(
              color: rowBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(icon,
                    size: 20, color: ok ? green : (dimmed ? muted : warn)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: tc)),
                      const SizedBox(height: 3),
                      Text(desc,
                          style: TextStyle(fontSize: 13, color: muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (ok)
                  Row(children: [
                    const Icon(Icons.check_circle, size: 15, color: green),
                    const SizedBox(width: 4),
                    Text('已授权',
                        style: const TextStyle(fontSize: 13.5, color: green)),
                  ])
                else
                  TextButton(
                    onPressed: onTap,
                    style: TextButton.styleFrom(
                      foregroundColor: warn,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('去开启',
                        style: TextStyle(fontSize: 13.5)),
                  ),
              ],
            ),
          );
        }

        // 用 material 的 AlertDialog，不用 Dialog：
        // common.dart 里 RustDesk 自己定义了一个 `class Dialog<T>`（对话框管理器），
        // 两个 import 都有 Dialog，编译器会报 ambiguous_import。
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          contentPadding: EdgeInsets.zero,
          content: Container(
            width: 460,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(isMacOS ? '系统权限配置' : '系统服务配置',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: tc)),
                    ),
                    InkResponse(
                      onTap: () => Navigator.pop(ctx),
                      radius: 16,
                      child: Icon(Icons.close, size: 18, color: muted),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  isMacOS
                      ? '让远端看到并操作这台 Mac，需要下面两项权限。勾选后要重启本应用才会生效。'
                      : '让它作为系统服务常驻，开机自启、桌面会话不被系统休眠打断。装好后需要重启本应用。',
                  style: TextStyle(fontSize: 13.5, color: muted, height: 1.4),
                ),
                // macOS：辅助功能管操作、屏幕录制管画面，两项都是 macOS 独有的授权；
                // Windows/Linux 没有这两类权限，不能把它们当成「已授权」展示，
                // 否则会显示两颗绿勾，等于谎报状态。
                if (isMacOS) ...[
                  row(
                    icon: Icons.keyboard,
                    title: '辅助功能',
                    desc: '授权后远端键鼠才能操作这台 Mac',
                    ok: !_missAccess,
                    onTap: () => go(_openAccessibility),
                  ),
                  row(
                    icon: Icons.monitor,
                    title: '屏幕录制',
                    desc: '授权后远端才能看到这台 Mac 的画面',
                    ok: !_missScreen,
                    onTap: () => go(_openScreenRecording),
                  ),
                  if (_missInput || _missService) ...[
                    const SizedBox(height: 14),
                    Text('另外还需要',
                        style: TextStyle(fontSize: 13, color: muted)),
                    if (_missInput)
                      row(
                        icon: Icons.settings_remote,
                        title: '输入监控',
                        desc: 'Mac 控 Mac 时，把系统快捷键传到远端',
                        ok: false,
                        dimmed: true,
                        onTap: () => go(_openInputMonitoring),
                      ),
                    if (_missService)
                      row(
                        icon: Icons.dns_outlined,
                        title: '系统服务 · 开机自启',
                        desc: '让它作为服务常驻，不被系统休眠打断',
                        ok: false,
                        dimmed: true,
                        onTap: () =>
                            go(() => bind.mainIsInstalledDaemon(prompt: true)),
                      ),
                  ],
                ] else if (_missService)
                  row(
                    icon: Icons.dns_outlined,
                    title: '系统服务 · 开机自启',
                    desc: '让它作为服务常驻，开机自动运行',
                    ok: false,
                    onTap: () =>
                        go(() => bind.mainIsInstalledDaemon(prompt: true)),
                  ),
                if (isMacOS) ...[
                  const SizedBox(height: 12),
                  Text(
                    '若系统设置列表里没有本应用，点「去开启」跳到对应页面后，把 RustDesk 拖进列表再勾选。',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: muted.withOpacity(0.8),
                        height: 1.4),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: TextButton.styleFrom(foregroundColor: muted),
                      child: const Text('稍后'),
                    ),
                    const SizedBox(width: 6),
                    FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _restartApp();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: MyTheme.accent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                      ),
                      child: const Text('重启生效'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        },
      ),
    );
    // 弹窗关了之后立刻复查一次，用户勾完回来能马上看到摘要更新
    if (mounted) _refresh();
  }
}

/// uistyle: 左栏顶部的标题栏让位区。
/// 窗口用 window_manager 的 TitleBarStyle.hidden，红黄绿仍由系统绘制在
/// (12, 38) 附近，这一块只负责两件事：把首行下推到 UU 的 y=82，以及接管拖动。
class _UULeftPaneHeader extends StatelessWidget {
  const _UULeftPaneHeader();

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanStart: (_) => windowManager.startDragging(),
        onDoubleTap: () async {
          if (await windowManager.isMaximized()) {
            windowManager.unmaximize();
          } else {
            windowManager.maximize();
          }
        },
        child: const SizedBox(height: UU.titleBarHeight, width: double.infinity),
      ),
    );
  }
}

/// uistyle: 右上角功能图标组 —— 照 UU 的白色胶囊 + 四个 16pt 图标。
/// 图标保留 UU 的排布，功能换成 RustDesk 真有的一一对应：
///   窗口叠放 → 为该设备另开一个会话窗口
///   铃铛     → 更新/版本信息
///   头像     → 账号（用户管理与系统登录的入口）
///   ☰       → 菜单（设置、关于、退出登录）
class _UUWindowActions extends StatelessWidget {
  const _UUWindowActions();

  @override
  Widget build(BuildContext context) {
    final dark = UU.isDark(context);
    return Material(
      color: Colors.transparent,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF2A2A2E) : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: UU.fg(context).withOpacity(dark ? 0.10 : 0.06)),
        ),
        child: Row(
          children: [
            _actionIcon(
              context,
              icon: Icons.window_outlined,
              tooltip: '在新窗口打开会话',
              onTap: () => _openNewSessionWindow(context),
            ),
            _actionIcon(
              context,
              icon: Icons.notifications_none,
              tooltip: '检查更新',
              onTap: () => showToast(translate('About')),
            ),
            _accountEntry(context),
            _menuEntry(context),
          ],
        ),
      ),
    );
  }

  Widget _actionIcon(BuildContext context,
      {required IconData icon,
      required String tooltip,
      required VoidCallback onTap}) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: InkResponse(
        onTap: onTap,
        radius: 20,
        child: SizedBox(
          width: 38,
          height: 44,
          child: Icon(icon, size: 17, color: UU.fg2(context)),
        ),
      ),
    );
  }

  /// 账号入口：UU 这里是一个圆形头像。已登录显示首字母，未登录显示人像。
  /// 用 Obx 订阅 —— 登录/退出后头像要立刻跟着变，否则得等下次重建。
  Widget _accountEntry(BuildContext context) {
    return Obx(() {
      final loggedIn = gFFI.userModel.isLogin;
      final name = gFFI.userModel.displayNameOrUserName;
      return Tooltip(
      message: loggedIn ? name : '登录',
      waitDuration: const Duration(milliseconds: 400),
      child: InkResponse(
        onTap: () => _showAccountSheet(context),
        radius: 20,
        child: SizedBox(
          width: 38,
          height: 44,
          child: Center(
            child: Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: loggedIn
                    ? UU.accent
                    : UU.fg3(context).withOpacity(0.18),
              ),
              child: loggedIn
                  ? Text(
                      name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'U',
                      style: const TextStyle(
                          fontSize: 12,
                          height: 1,
                          fontWeight: FontWeight.w600,
                          color: Colors.white),
                    )
                  : Icon(Icons.person_outline,
                      size: 15, color: UU.fg2(context)),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _menuEntry(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '菜单',
      padding: EdgeInsets.zero,
      offset: const Offset(0, 46),
      icon: SizedBox(
        width: 38,
        height: 44,
        child: Icon(Icons.menu, size: 19, color: UU.fg2(context)),
      ),
      onSelected: (v) {
        if (v == 'settings') {
          if (DesktopSettingPage.tabKeys.isNotEmpty) {
            DesktopSettingPage.switch2page(DesktopSettingPage.tabKeys[0]);
          }
        } else if (v == 'about') {
          showToast(translate('About'));
        } else if (v == 'account') {
          _showAccountSheet(context);
        } else if (v == 'logout') {
          gFFI.userModel.logOut();
          showToast('已退出登录');
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'account',
          child: Text(gFFI.userModel.isLogin ? '账号信息' : '登录账号'),
        ),
        const PopupMenuItem(value: 'settings', child: Text('设置')),
        const PopupMenuItem(value: 'about', child: Text('关于')),
        if (gFFI.userModel.isLogin)
          const PopupMenuItem(value: 'logout', child: Text('退出登录')),
      ],
    );
  }

  Future<void> _openNewSessionWindow(BuildContext context) async {
    final peers = gFFI.recentPeersModel.peers.where((p) => p.online).toList();
    if (peers.isEmpty) {
      showToast('当前没有在线设备');
      return;
    }
    await rustDeskWinManager.newRemoteDesktop(peers.first.id);
  }

  void _showAccountSheet(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const UUAccountDialog(),
    );
  }
}
