import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/custom_password.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/widgets/update_progress.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:flutter_hbb/uistyle_flags.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;
import '../widgets/button.dart';
import '../widgets/uu_account.dart';
import '../widgets/uu_account_popover.dart';
import '../widgets/uu_cast_popover.dart';
import '../widgets/uu_settings_dialog.dart';
import '../widgets/uu_kit.dart';
import '../widgets/uu_permission_guide.dart';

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

  // 2026-12-20（U8）：设备行右侧「在新窗口打开」只在鼠标悬停该行时出现（UU 平时不显示）。
  String? _hoverPeerId;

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
  // uistyle: 左栏在线状态轮询计数（每 3 个 1s tick 查一次）。
  int _onlineQueryTick = 0;
  int _accountFlagsTick = 0;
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
    final src = (gFFI.userModel.isLogin && ab.isNotEmpty)
        ? ab.toList()
        : model.peers;
    // 照 UU：左栏「我的设备」只列其它设备，本机只在「全部设备」里带「本机」标签出现；
    // 本机若混进左栏，选中后右栏还会出现「进入桌面」→ 自己连自己。
    return src.where((p) => !uuIsLocalPeer(p)).toList();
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
      // 2026-12-20（U25）：左栏与详情标题共用 uuPeerDisplayName（alias > hostname > id）。
      final name = uuPeerDisplayName(peer);
      return Obx(() {
        final selected = stateGlobal.selectedPeer.value?.id == peer.id;
        final hovered = _hoverPeerId == peer.id;
        return Padding(
          // 2026-12-20 实测（U3/U10）：选中块 x3.5..（右距 7.5）、高 33.5、底 #DFDFDF；
          // 行步进仍 36，内容在 36 内垂直居中。
          padding: const EdgeInsets.only(left: 3.5, right: 7.5),
          child: SizedBox(
            height: UU.rowHeight,
            child: Center(
              child: SizedBox(
                width: double.infinity,
                height: 33.5,
                child: Material(
                  color: selected ? UU.paneSelected(context) : Colors.transparent,
                  borderRadius: BorderRadius.circular(UU.rowRadius),
                  child: InkWell(
                    onTap: () {
                      // uistyle: 照 UU —— 点设备进详情；「全部设备」是另一态，互斥切换。
                      ConnectionPage.showAllDevices.value = false;
                      ConnectionPage.showFavorites.value = false;
                      stateGlobal.selectedPeer.value =
                          (selected) ? null : peer;
                    },
                    onHover: (v) {
                      if (!mounted) return;
                      if (v) {
                        if (_hoverPeerId != peer.id) {
                          setState(() => _hoverPeerId = peer.id);
                        }
                      } else if (_hoverPeerId == peer.id) {
                        setState(() => _hoverPeerId = null);
                      }
                    },
                    hoverColor: selected
                        ? Colors.transparent
                        : UU.fg(context).withOpacity(0.04),
                    borderRadius: BorderRadius.circular(UU.rowRadius),
                    child: Row(
                      children: [
                        // 外层左缩进 3.5 + 34.5 = 38 → 20 宽图标盒中心 x48。
                        const SizedBox(width: 34.5),
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              UUDeviceBadge(
                                  platform: peer.platform,
                                  size: 20,
                                  online: peer.online),
                              // U4：绿点 Ø7、中心 x27（图标盒左侧留白里）、亮绿 #4DDE51。
                              if (peer.online)
                                Positioned(
                                  left: -14.5,
                                  top: 6.5,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: UU.onlineGreen,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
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
                        // U8：UU 设备行平时没有右侧图标，「在新窗口打开」仅悬停时出现。
                        if (peer.online && hovered)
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
                        const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      });
    }

    final deviceList = gFFI.recentPeersModel;
    return ChangeNotifierProvider<Peers>.value(
      value: deviceList,
      child: Consumer<Peers>(
        builder: (context, model, _) {
          final peers = _leftPeers(model);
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
                // uistyle: 左栏不再挂权限行。权限引导改成「首次启动弹一次」，
                // 之后从右上角 ☰ 菜单 → 系统权限 手动打开。左栏这块空出来留给
                // 后期的 logo + 应用名（本次不动）。
                // 分组 1「我的设备」：整行可点收起，右侧挂多机入口
                // 2026-12-20（U5/U7）：组头图标换叠窗线框；UU 这里没有多机协作四宫格，撤掉入口。
                UUGroupHeader(
                  icon: Icons.devices,
                  leading: UUGroupGlyph(
                      kind: UUGroupGlyphKind.devices,
                      color: UU.fg2(context)),
                  label: '我的设备',
                  expanded: _devicesGroupOpen,
                  onTap: () =>
                      setState(() => _devicesGroupOpen = !_devicesGroupOpen),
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
                                leading: const UUFourDotsIcon(size: 17.5),
                                label: '全部设备',
                                selected: ConnectionPage.showAllDevices.value &&
                                    !ConnectionPage.showFavorites.value,
                                onTap: () {
                                  stateGlobal.selectedPeer.value = null;
                                  ConnectionPage.showFavorites.value = false;
                                  ConnectionPage.showAllDevices.value = true;
                                },
                              )),
                        ],
                        // 2026-12-20（U9）：两组之间不再垫 6pt，行步进与 UU 一样是 36 等距。
                        // 分组 2「远程协助」
                        UUGroupHeader(
                          icon: Icons.account_tree_outlined,
                          leading: UUGroupGlyph(
                              kind: UUGroupGlyphKind.assist,
                              color: UU.fg2(context)),
                          label: '远程协助',
                          expanded: _helpGroupOpen,
                          onTap: () =>
                              setState(() => _helpGroupOpen = !_helpGroupOpen),
                        ),
                        if (_helpGroupOpen) ...[
                          // 开始协助 = 输入对方 ID 直接连（UU 的同一入口）
                          Obx(() => UUNavRow(
                                icon: Icons.add_box_outlined,
                                leading: const UUBlueGlyph(
                                    icon: Icons.add, size: 20, iconSize: 13),
                                label: '开始协助',
                                selected: !ConnectionPage.showAllDevices.value &&
                                    !ConnectionPage.showFavorites.value &&
                                    stateGlobal.selectedPeer.value == null,
                                onTap: () {
                                  ConnectionPage.showAllDevices.value = false;
                                  ConnectionPage.showFavorites.value = false;
                                  stateGlobal.selectedPeer.value = null;
                                  gFFI.peerTabModel
                                      .setCurrentTab(PeerTabIndex.recent.index);
                                },
                              )),
                          // 2026-12-20（fav-4）：收藏设备独立页，高亮落在自身。
                          Obx(() => UUNavRow(
                            icon: Icons.bookmark_border,
                            leading: const UUBlueGlyph(
                                icon: Icons.star, size: 17.5, iconSize: 11),
                            label: '收藏设备',
                            selected: ConnectionPage.showFavorites.value,
                            onTap: () {
                              stateGlobal.selectedPeer.value = null;
                              ConnectionPage.showAllDevices.value = false;
                              ConnectionPage.showFavorites.value = true;
                            },
                          )),
                        ],
                      ],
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
    // uistyle: 在线状态回填（双保险）。原版链路是 Rust 推 callback_query_onlines
    // → Peers 模型 _updateOnlineState 改 peers[i].online 并 notifyListeners；
    // 但 UU 主页左栏显示的是地址簿 currentAbPeers，其引用/刷新时机与 Peers 模型
    // 不一定同步（实测两端一直显示离线）。这里在主页直接接同一事件，把结果写到
    // 地址簿与最近设备的 Peer 对象上并 setState，左栏与右栏详情立即重绘。
    platformFFI.registerEventHandler(
        _cbQueryOnlines, _onlineHandlerKey, (evt) async {
      _applyOnlines(evt);
    });
    // uistyle: 地址簿（服务端设备清单）每次拉到新数据都会从 Rust 侧推一次
    // LoadEvent.addressBook，abModel.peersModel 收到后 notifyListeners；
    // 这里跟着重建一次左栏，让「登录后看到全账号设备」立刻生效。
    gFFI.abModel.peersModel.addListener(_onAbChanged);
    // 登录 / 退出也要重算左栏数据源。
    _accountWorker = ever(gFFI.userModel.userName, (_) => setState(() {}));
    // uistyle 2026-12-14: 登录卡片不再自己弹 —— 用户明确要求「点右上头像才出现」。
    // 首次启动只做一件事：缺权限时弹一次引导（弹过就不再出现）。
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || bind.isOutgoingOnly()) return;
      await uuMaybeShowPermissionGuideOnce(context);
    });
    _updateTimer = periodic_immediate(const Duration(seconds: 1), () async {
      await gFFI.serverModel.fetchID();
      // 账号级功能开关（录屏/截屏是否显示），每 30 秒拉一次服务端配置。
      if (++_accountFlagsTick % 30 == 0) {
        UUAccountFlags.refresh();
      }
      // uistyle: 左栏「我的设备」的在线点 —— 地址簿 / 最近设备的 Peer 默认
      // online=false，UU 主页不经过原版 peers_view，没人发在线查询，在线设备也
      // 显示「离线」，右栏连「进入桌面」都被藏掉。这里每 3 秒向 hbbs 21115 查一次
      // 当前列表的在线状态，结果经 callback_query_onlines 回填到对应 Peers 模型。
      if (++_onlineQueryTick % 3 == 0) {
        final ids = <String>{
          ..._leftPeers(gFFI.recentPeersModel).map((e) => e.id),
          ...gFFI.recentPeersModel.peers.map((e) => e.id),
          // uistyle 2026-12-19: 地址簿设备（服务端账号清单）也必须纳入在线查询。
          // 之前只查最近设备，iMac 端最近列表为空、只靠地址簿显示 mini 时，
          // mini 的 id 从未进入 queryOnlines，callback 回填不到，界面一直显示离线。
          ...gFFI.abModel.currentAbPeers.map((e) => e.id),
        }.where((id) => id.isNotEmpty).toList(growable: false);
        if (ids.isNotEmpty) {
          bind.queryOnlines(ids: ids);
        }
      }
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

  // uistyle: 主页自己消费在线状态查询结果（见 initState 注释）。
  static const _cbQueryOnlines = 'callback_query_onlines';
  static const _onlineHandlerKey = 'desktop_home_page';

  void _applyOnlines(Map<String, dynamic> evt) {
    final onSet = (evt['onlines'] ?? '').toString().split(',').toSet();
    final offSet = (evt['offlines'] ?? '').toString().split(',').toSet();
    if (onSet.isEmpty && offSet.isEmpty) return;
    var changed = false;
    for (final list in <List<Peer>>[
      gFFI.abModel.currentAbPeers,
      gFFI.recentPeersModel.peers,
    ]) {
      for (final p in list) {
        if (onSet.contains(p.id)) {
          if (!p.online) {
            p.online = true;
            changed = true;
          }
        } else if (offSet.contains(p.id)) {
          if (p.online) {
            p.online = false;
            changed = true;
          }
        }
      }
    }
    if (changed) {
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    platformFFI.unregisterEventHandler(_cbQueryOnlines, _onlineHandlerKey);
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
    // 恒亮：本项目不做深色模式，右上胶囊固定白底（与会话顶栏一致）。
    return Material(
      color: Colors.transparent,
      // 2026-12-20（topright-5）：UU 4.48.4 胶囊实测 167×35、底 #FDFDFD 无描边、
      // 图标 17–18 墨色 #656565、中心间距 44。铃铛按裁决不加，故只 3 枚。
      child: Container(
        height: 35,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFFDFDFD),
          borderRadius: BorderRadius.circular(17.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // uistyle 2026-12-14: 这个位置只留图标，不绑功能 ——
            // 连过哪些设备在左栏已经能看，用户另有用途，先当占位。
            // 2026-12-20（U23）：图标造型按 UU 实机改为叠窗。
            // 2026-12-20（cast-1~5）：叠窗图标点开「无线副屏」浮层（叠窗本体按
            // topright-1 裁决不改）；铃铛按 topright-2 裁决不加。
            _actionIcon(
              context,
              icon: Icons.filter_none,
              tooltip: '无线副屏',
              onTap: () => showUUCastPopover(context),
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
      required VoidCallback? onTap}) {
    final child = SizedBox(
      width: 44,
      height: 35,
      // 2026-12-20（topright-5）：图标 17.5、墨色 #656565（原 16 / #AFAFAF 偏浅偏小）。
      child: Icon(icon, size: 17.5, color: const Color(0xFF656565)),
    );
    // 没有功能的占位图标不挂 Tooltip，免得鼠标悬停弹一个空框
    if (onTap == null) return child;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: InkResponse(
        onTap: onTap,
        radius: 20,
        child: child,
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
        onTap: () => showUUAccountPopover(context),
        radius: 20,
        child: SizedBox(
          width: 44,
          height: 35,
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: loggedIn
                    ? UU.accent
                    : const Color(0xFFAFAFAF),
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
                  : const Icon(Icons.person, size: 15, color: Colors.white),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _menuEntry(BuildContext context) {
    // 2026-12-20（menu-1/2）：UU 4.48.4 的 ☰ 是 139×165 浮层、圆角≈12、
    // 底 #F9F8F7 + 投影，六项 + 分隔线，图标 16 黑线 + 文字 15/500。
    const menuText = TextStyle(fontSize: 15, color: Color(0xFF1A1A1A));
    void handle(String v) {
      switch (v) {
        case 'secure':
          uuShowPermissionGuide(context);
          break;
        case 'settings':
          // 2026-12-20（set_*）：UU 4-tab 设置窗；内部「完整设置」可进原生页。
          showUUSettingsDialog(context);
          break;
        case 'help':
          launchUrl(Uri.parse('https://uuyc.163.com/'));
          break;
        case 'service':
          launchUrl(Uri.parse('https://uuyc.163.com/'));
          break;
        case 'about':
          showAboutDialog(
            context: context,
            applicationName: 'RustDesk',
            applicationVersion: '1.5.5',
          );
          break;
        case 'update':
          // 检查更新归设置页的更新入口；此菜单只做跳转。
          if (DesktopSettingPage.tabKeys.isNotEmpty) {
            DesktopSettingPage.switch2page(DesktopSettingPage.tabKeys[0]);
          }
          break;
      }
    }

    PopupMenuItem<String> item(String value, IconData icon, String label) => PopupMenuItem(
          value: value,
          height: 36,
          textStyle: menuText,
          child: Row(
            children: [
              Icon(icon, size: 16, color: const Color(0xFF1A1A1A)),
              const SizedBox(width: 10),
              Text(label),
            ],
          ),
        );

    return PopupMenuButton<String>(
      tooltip: '菜单',
      padding: EdgeInsets.zero,
      offset: const Offset(-120, 46),
      color: const Color(0xFFF9F8F7),
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      icon: const SizedBox(
        width: 44,
        height: 35,
        child: Icon(Icons.menu, size: 17.5, color: Color(0xFF656565)),
      ),
      onSelected: handle,
      itemBuilder: (_) => <PopupMenuEntry<String>>[
        item('secure', Icons.lock_outlined, '安全锁定'),
        item('settings', Icons.settings_outlined, '设置'),
        item('help', Icons.help_outline, '帮助与反馈'),
        item('service', Icons.headset_mic_outlined, '在线客服'),
        item('about', Icons.info_outline, '关于'),
        const PopupMenuDivider(height: 1),
        item('update', Icons.system_update_outlined, '检查更新'),
      ],
    );
  }

  void _showAccountSheet(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const UUAccountDialog(),
    );
  }
}
