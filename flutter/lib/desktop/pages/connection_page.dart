// main window right pane

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/popup_menu.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/ab_model.dart';

import '../../common.dart' hide Dialog;
import '../../common/formatter/id_formatter.dart';
import '../../common/widgets/peer_tab_page.dart';
import '../../common/widgets/autocomplete.dart';
import '../../models/platform_model.dart';
import '../../desktop/widgets/material_mod_popup_menu.dart' as mod_menu;
import '../../desktop/widgets/uu_all_devices.dart';
import '../../desktop/widgets/uu_favorites.dart';
import '../../desktop/widgets/uu_filetransfer_dialog.dart';
import '../../desktop/widgets/uu_portmap_dialog.dart';
import '../../desktop/widgets/uu_kit.dart';
import '../widgets/uu_assist_local_card.dart';
import '../../utils/wol.dart';

class OnlineStatusWidget extends StatefulWidget {
  const OnlineStatusWidget({Key? key, this.onSvcStatusChanged})
      : super(key: key);

  final VoidCallback? onSvcStatusChanged;

  @override
  State<OnlineStatusWidget> createState() => _OnlineStatusWidgetState();
}

/// State for the connection page.
class _OnlineStatusWidgetState extends State<OnlineStatusWidget> {
  final _svcStopped = Get.find<RxBool>(tag: 'stop-service');
  final _svcIsUsingPublicServer = true.obs;
  Timer? _updateTimer;

  double get em => 12.5;
  double? get height => bind.isIncomingOnly() ? null : em * 3;

  void onUsePublicServerGuide() {
    const url = "https://rustdesk.com/pricing";
    canLaunchUrlString(url).then((can) {
      if (can) {
        launchUrlString(url);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _updateTimer = periodic_immediate(Duration(seconds: 1), () async {
      updateStatus();
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isIncomingOnly = bind.isIncomingOnly();
    startServiceWidget() => Offstage(
          offstage: !_svcStopped.value,
          child: InkWell(
                  onTap: () async {
                    await start_service(true);
                  },
                  child: Text(translate("Start service"),
                      style: TextStyle(
                          decoration: TextDecoration.underline, fontSize: em)))
              .marginOnly(left: em),
        );

    setupServerWidget() => Flexible(
          child: Offstage(
            offstage: !(!_svcStopped.value &&
                stateGlobal.svcStatus.value == SvcStatus.ready &&
                _svcIsUsingPublicServer.value),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(', ', style: TextStyle(fontSize: em)),
                Flexible(
                  child: InkWell(
                    onTap: onUsePublicServerGuide,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            translate('setup_server_tip'),
                            style: TextStyle(
                                decoration: TextDecoration.underline,
                                fontSize: em),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              ],
            ),
          ),
        );

    basicWidget() => Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              height: 8,
              width: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: _svcStopped.value ||
                        stateGlobal.svcStatus.value == SvcStatus.connecting
                    ? kColorWarn
                    : (stateGlobal.svcStatus.value == SvcStatus.ready
                        ? Color.fromARGB(255, 50, 190, 166)
                        : Color.fromARGB(255, 224, 79, 95)),
              ),
            ).marginSymmetric(horizontal: em),
            Container(
              width: isIncomingOnly ? 226 : null,
              child: _buildConnStatusMsg(),
            ),
            // stop
            if (!isIncomingOnly) startServiceWidget(),
            // ready && public
            // No need to show the guide if is custom client.
            if (!isIncomingOnly) setupServerWidget(),
          ],
        );

    return Container(
      height: height,
      child: Obx(() => isIncomingOnly
          ? Column(
              children: [
                basicWidget(),
                Align(
                        child: startServiceWidget(),
                        alignment: Alignment.centerLeft)
                    .marginOnly(top: 2.0, left: 22.0),
              ],
            )
          : basicWidget()),
    ).paddingOnly(right: isIncomingOnly ? 8 : 0);
  }

  _buildConnStatusMsg() {
    widget.onSvcStatusChanged?.call();
    return Text(
      _svcStopped.value
          ? translate("Service is not running")
          : stateGlobal.svcStatus.value == SvcStatus.connecting
              ? translate("connecting_status")
              : stateGlobal.svcStatus.value == SvcStatus.notReady
                  ? translate("not_ready_status")
                  : translate('Ready'),
      style: TextStyle(fontSize: em),
    );
  }

  updateStatus() async {
    final status =
        jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
    final statusNum = status['status_num'] as int;
    if (statusNum == 0) {
      stateGlobal.svcStatus.value = SvcStatus.connecting;
    } else if (statusNum == -1) {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    } else if (statusNum == 1) {
      stateGlobal.svcStatus.value = SvcStatus.ready;
    } else {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    }
    _svcIsUsingPublicServer.value = await bind.mainIsUsingPublicServer();
    try {
      stateGlobal.videoConnCount.value = status['video_conn_count'] as int;
    } catch (_) {}
  }
}

/// Connection page for connecting to a remote peer.
class ConnectionPage extends StatefulWidget {
  const ConnectionPage({Key? key}) : super(key: key);

  /// uistyle: 右栏当前是不是「全部设备」列表页。
  /// UU 的左栏是一个三态导航：全部设备（列表）/ 某台设备（详情）/ 开始协助（输入 ID）。
  /// 这三种态之前混在 PeerTabPage 的 tab 里，导致「全部设备」点不动、列表与详情互相盖。
  /// 提到 ConnectionPage 一级做互斥状态，左栏点哪一项就切到哪一态。
  static final RxBool showAllDevices = false.obs;

  /// 2026-12-20（fav-1/4）：右栏「收藏设备」独立页。与 showAllDevices 互斥，
  /// 点左栏「收藏设备」只置这一项为真，高亮才会落在「收藏设备」本身。
  static final RxBool showFavorites = false.obs;

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

/// State for the connection page.
class _ConnectionPageState extends State<ConnectionPage>
    with SingleTickerProviderStateMixin, WindowListener {
  /// Controller for the id input bar.
  final _idController = IDTextEditingController();

  final RxBool _idInputFocused = false.obs;
  final FocusNode _idFocusNode = FocusNode();
  final TextEditingController fieldTextEditingController = TextEditingController();

  String selectedConnectionType = 'Connect';

  bool isWindowMinimized = false;

  final AllPeersLoader _allPeersLoader = AllPeersLoader();

  // https://github.com/flutter/flutter/issues/157244
  Iterable<Peer> _autocompleteOpts = [];

  final _menuOpen = false.obs;

  @override
  void initState() {
    super.initState();
    // 2026-12-20（empty-3）：UU 未登录/无设备时默认落在「全部设备」空态
    // （居中插画 + 立即登录），而不是「开始协助」页。
    if (!gFFI.userModel.isLogin) {
      ConnectionPage.showAllDevices.value = true;
      ConnectionPage.showFavorites.value = false;
    }
    _allPeersLoader.init(setState);
    _idFocusNode.addListener(onFocusChanged);
    Get.put<TextEditingController>(fieldTextEditingController);
    Get.put<IDTextEditingController>(_idController);
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    _idController.dispose();
    windowManager.removeListener(this);
    _allPeersLoader.clear();
    _idFocusNode.removeListener(onFocusChanged);
    _idFocusNode.dispose();
    fieldTextEditingController.dispose();
    if (Get.isRegistered<IDTextEditingController>()) {
      Get.delete<IDTextEditingController>();
    }
    if (Get.isRegistered<TextEditingController>()) {
      Get.delete<TextEditingController>();
    }
    super.dispose();
  }

  @override
  void onWindowEvent(String eventName) {
    super.onWindowEvent(eventName);
    if (eventName == 'minimize') {
      isWindowMinimized = true;
    } else if (eventName == 'maximize' || eventName == 'restore') {
      if (isWindowMinimized && isWindows) {
        // windows can't update when minimized.
        Get.forceAppUpdate();
      }
      isWindowMinimized = false;
    }
  }

  @override
  void onWindowEnterFullScreen() {
    // Remove edge border by setting the value to zero.
    stateGlobal.resizeEdgeSize.value = 0;
  }

  @override
  void onWindowLeaveFullScreen() {
    // Restore edge border to default edge size.
    stateGlobal.resizeEdgeSize.value = stateGlobal.isMaximized.isTrue
        ? kMaximizeEdgeSize
        : windowResizeEdgeSize;
  }

  @override
  void onWindowClose() {
    super.onWindowClose();
    bind.mainOnMainWindowClose();
  }

  void onFocusChanged() {
    _idInputFocused.value = _idFocusNode.hasFocus;
    if (_idFocusNode.hasFocus) {
      if (_allPeersLoader.needLoad) {
        _allPeersLoader.getAllPeers();
      }

      final textLength = fieldTextEditingController.value.text.length;
      // Select all to facilitate removing text, just following the behavior of address input of chrome.
      fieldTextEditingController.selection =
          TextSelection(baseOffset: 0, extentOffset: textLength);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOutgoingOnly = bind.isOutgoingOnly();
    return Obx(() {
      // uistyle: 照 UU 的三态右栏 —— 设备详情 / 全部设备列表 / 输入 ID 连接。
      final selected = stateGlobal.selectedPeer.value;
      if (selected != null) {
        return _DeviceDetailPane(key: ValueKey(selected.id), peer: selected);
      }
      // 2026-12-20（fav-1/2/3）：收藏设备独立页。
      if (ConnectionPage.showFavorites.value) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 51,
              padding: const EdgeInsets.symmetric(horizontal: 40),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                    bottom: BorderSide(color: Color(0xFFECECEC), width: 1)),
              ),
              child: Row(
                children: [
                  const Text('收藏设备',
                      style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF191919))),
                  const Spacer(),
                  // fav-2：右上「添加收藏设备」120×24 灰胶囊。
                  SizedBox(
                    width: 120,
                    height: 24,
                    child: Material(
                      color: const Color(0xFFECECEC),
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        onTap: () {
                          ConnectionPage.showFavorites.value = false;
                          ConnectionPage.showAllDevices.value = true;
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: const Center(
                          child: Text('添加收藏设备',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1A1A1A))),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: UUFavoritesPage(
                onOpen: (peer) {
                  ConnectionPage.showFavorites.value = false;
                  stateGlobal.selectedPeer.value = peer;
                },
              ),
            ),
          ],
        );
      }
      if (ConnectionPage.showAllDevices.value) {
        // 2026-12-20（all-1）：UU 四页统一 51 高白底页头 + 1px #ECECEC 底线，
        // 标题 15.5/600 #191919，左右留白 40。不再是 top:18 的裸 UUPageTitle。
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 51,
              padding: const EdgeInsets.symmetric(horizontal: 40),
              alignment: Alignment.centerLeft,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                    bottom: BorderSide(color: Color(0xFFECECEC), width: 1)),
              ),
              child: const Text('全部设备',
                  style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF191919))),
            ),
            Expanded(
              child: UUAllDevicesPage(
                onOpen: (peer) {
                  ConnectionPage.showAllDevices.value = false;
                  stateGlobal.selectedPeer.value = peer;
                },
              ),
            ),
          ],
        );
      }
      // uistyle: 「开始协助」态 —— 照 UU「远程协助」页（2026-12-16 截图）：
      //   顶部灰色页头「远程协助」+ 本设备卡 + 远控伙伴设备卡，不再铺最近设备列表。
      // uistyle 2026-12-16 晚: 用户定「不用做成 UU 的 915×675，等比缩小即可」。
      // 这一页按 UU 实测设计稿(右栏 682 宽)布局，再整体按右栏实际宽度等比缩放：
      // 间距/字号/左右留白都跟着缩，不再出现固定字号的卡片在窄窗口里挤成一团。
      return LayoutBuilder(builder: (context, constraints) {
        const double designWidth = 682.0;
        final double s =
            constraints.maxWidth.isFinite ? constraints.maxWidth / designWidth : 1.0;
        final double designHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight / s
            : 675.0;
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: designWidth,
            maxWidth: designWidth,
            minHeight: designHeight,
            maxHeight: designHeight,
            child: Transform.scale(
              scale: s,
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 2026-12-20（assist-1）：UU 4.48.4 页头已改白底 51 + #ECECEC，
                  // 与详情/全部设备/收藏统一；旧灰底 50 #EBEAED 作废。
                  Container(
                    height: 51,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                          bottom:
                              BorderSide(color: Color(0xFFECECEC), width: 1)),
                    ),
                    child: const Text('远程协助',
                        style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF191919))),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(40, 26, 41, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const UUAssistLocalCard(),
                          const SizedBox(height: 20),
                          _buildRemoteIDTextField(context),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      });
    });
  }

  /// Callback for the connect button.
  /// Connects to the selected peer.
  void onConnect(
      {bool isFileTransfer = false,
      bool isViewCamera = false,
      bool isTerminal = false,
      bool isTcpTunneling = false}) {
    var id = _idController.id;
    connect(context, id,
        isFileTransfer: isFileTransfer,
        isViewCamera: isViewCamera,
        isTerminal: isTerminal,
        isTcpTunneling: isTcpTunneling);
  }

  MenuEntrySubMenu<String> _requestApprovalMenu(BuildContext context) {
    MenuEntryButton<String> action(String title,
            {bool isFileTransfer = false,
            bool isViewCamera = false,
            bool isTerminal = false,
            bool isTcpTunneling = false}) =>
        MenuEntryButton<String>(
          childBuilder: (style) => Text(translate(title), style: style),
          proc: () => connect(context, _idController.id,
              loginMethod: 'request-approval',
              isFileTransfer: isFileTransfer,
              isViewCamera: isViewCamera,
              isTerminal: isTerminal,
              isTcpTunneling: isTcpTunneling),
          padding: EdgeInsets.symmetric(horizontal: kDesktopMenuPadding.left),
          dismissOnClicked: true,
        );

    return MenuEntrySubMenu<String>(
      text: translate('Request approval'),
      dismissParentOnCanceled: true,
      padding: EdgeInsets.symmetric(horizontal: kDesktopMenuPadding.left),
      arrowScale: MenuConfig.iconScale,
      entries: [
        action('Connect'),
        action('Transfer file', isFileTransfer: true),
        if (!isViewCameraMenuHidden()) action('View camera', isViewCamera: true),
        if (!isTerminalMenuHidden())
          action('${translate('Terminal')} (beta)', isTerminal: true),
        if (isDesktop && !isTcpTunnelingMenuHidden())
          action('TCP tunneling', isTcpTunneling: true),
      ],
    );
  }

  /// uistyle 2026-12-16: 「远控伙伴设备」卡 —— 照 UU 远程协助页：
  /// 标题 + 说明 + 分割线 + 「伙伴的设备 ID」输入框 + 连接按钮（空时灰态）。
  Widget _buildRemoteIDTextField(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 25),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEBEBEB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('远控伙伴设备',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: Color(0xFF191919))),
          const SizedBox(height: 7.5),
          const Text('通过其他设备的【设备 ID】及【设备验证码】启动远程控制',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF7A7A7A))),
          const SizedBox(height: 12),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8E8E8)),
          const SizedBox(height: 26),
          const Text('伙伴的设备 ID',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF191919))),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                // 2026-12-20（assist-3）：UU 实测输入框 180×32、纯白底、
                // 1px #EBEBEB 边、圆角 8。
                width: 180,
                height: 32,
                child: TextField(
                  controller: fieldTextEditingController,
                  focusNode: _idFocusNode,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(
                      fontSize: 13, color: Color(0xFF191919)),
                  cursorColor: UU.accent,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    hintText: '请输入设备 ID',
                    hintStyle: const TextStyle(
                        fontSize: 13, color: Color(0xFFB0B0B0)),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFEBEBEB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Color(0xFFEBEBEB)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide:
                          const BorderSide(color: UU.accent, width: 1.2),
                    ),
                  ),
                  inputFormatters: [IDTextInputFormatter()],
                  onChanged: (v) {
                    _idController.id = v;
                  },
                  onSubmitted: (_) {
                    if (fieldTextEditingController.text.trim().isNotEmpty) {
                      onConnect();
                    }
                  },
                ),
              ),
              const SizedBox(width: 40),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: fieldTextEditingController,
                builder: (context, value, _) {
                  final enabled = value.text.trim().isNotEmpty;
                  return SizedBox(
                    width: 82,
                    height: 30,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            enabled ? UU.accent : const Color(0xFFEFEFEF),
                        foregroundColor:
                            enabled ? Colors.white : const Color(0xFFB0B0B0),
                        disabledBackgroundColor: const Color(0xFFEFEFEF),
                        disabledForegroundColor: const Color(0xFFB0B0B0),
                        elevation: 0,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(82, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w500),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      onPressed: enabled ? () => onConnect() : null,
                      child: const Text('连接'),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// uistyle: 右侧设备详情面板。
/// 布局照 UU：设备名 + 在线状态 / 设备 ID / 连接方式 / 验证密码 / 进入桌面。
class _DeviceDetailPane extends StatefulWidget {
  final Peer peer;
  const _DeviceDetailPane({super.key, required this.peer});

  @override
  State<_DeviceDetailPane> createState() => _DeviceDetailPaneState();
}

class _DeviceDetailPaneState extends State<_DeviceDetailPane> {
  // uistyle: 界面始终处于「已登录」形态 —— 身份由账号体系带过去，
  // 右栏不再摆「验证密码」输入框，也没有「清除已保存密码」这种需要：
  // 同账号下的设备直接进，密码由账号体系负责，跟本页无关。
  // 发起连接时 password 传 null，Rust 用配置里存着的那个。

  // 2026-12-20（U25）：与左栏共用同一取名规则（alias > hostname > id，含地址簿别名）。
  String get _name => uuPeerDisplayName(widget.peer);

  /// 当前选中的是不是本机。本机不允许「进入桌面」/文件传输/端口映射等任何自连操作。
  bool get _isLocal => uuIsLocalPeer(widget.peer);

  /// 远程开机：输入被控机网卡 MAC，向局域网发魔术包（需被控机已开启 WOL）。
  Future<void> _wakeOnLanDialog() async {
    final id = widget.peer.id;
    final macCtrl = TextEditingController(
        text: bind.mainGetLocalOption(key: 'wol_mac_$id'));
    final bcCtrl = TextEditingController(
        text: bind.mainGetLocalOption(key: 'wol_bc_$id').isEmpty
            ? '255.255.255.255'
            : bind.mainGetLocalOption(key: 'wol_bc_$id'));
    String? err;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        InputDecoration fieldDeco(String hint) => InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(fontSize: 13, color: Color(0xFFA6A6AA)),
              filled: true,
              fillColor: const Color(0xFFF7F7F8),
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFE3E3E5)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide:
                    const BorderSide(color: Color(0xFF3378F6), width: 1.5),
              ),
            );
        Widget labelled(String label, Widget field) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF333333))),
                const SizedBox(height: 6),
                field,
              ],
            );
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
          contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
          title: const Text(
            '远程开机（局域网唤醒）',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Color(0xFF191919)),
          ),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '需被控电脑已在 BIOS 和网卡属性中开启 Wake-on-LAN，'
                    '且本机与它在同一局域网。',
                    style: TextStyle(
                        fontSize: 12.5, height: 1.5, color: Color(0xFF6B6B70)),
                  ),
                  const SizedBox(height: 16),
                  labelled(
                    '被控机 MAC 地址',
                    TextField(
                      controller: macCtrl,
                      decoration: fieldDeco('AA:BB:CC:DD:EE:FF'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  labelled(
                    '广播地址（一般不用改）',
                    TextField(
                      controller: bcCtrl,
                      decoration: fieldDeco('255.255.255.255'),
                    ),
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 10),
                    Text(err!,
                        style: const TextStyle(
                            color: Color(0xFFE5484D), fontSize: 12)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF6B6B70),
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('取消', style: TextStyle(fontSize: 13.5)),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: () async {
                try {
                  await sendWakeOnLan(macCtrl.text, broadcast: bcCtrl.text);
                  await bind.mainSetLocalOption(
                      key: 'wol_mac_$id', value: macCtrl.text.trim());
                  await bind.mainSetLocalOption(
                      key: 'wol_bc_$id', value: bcCtrl.text.trim());
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) {
                    setState(() {});
                  }
                } catch (e) {
                  setLocal(() =>
                      err = e.toString().replaceFirst('FormatException: ', ''));
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF3378F6),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('发送唤醒包', style: TextStyle(fontSize: 13.5)),
            ),
          ],
        );
      }),
    );
    macCtrl.dispose();
    bcCtrl.dispose();
  }

  void _connectDesktop() {
    if (_isLocal) {
      showToast('不能远程连接本机');
      return;
    }
    connect(context, widget.peer.id, loginMethod: 'password');
  }

  // uistyle: 四连快捷复用 RustDesk 既有能力，不做假入口。
  // 「观看模式」没有对应的只读连接参数，用「摄像头」(isViewCamera) 顶上，
  // 语义不同但至少是真实可用的功能。
  //
  // 这里必须走 connect() 而不是直接 connectMainDesktop()：
  // connect() 会先做 bind.mainHandleRelayId（把展示用的 ID 换成实际 relay id、
  // 置 forceRelay），再按 desktopType 分发到 connectMainDesktop。绕过它的话，
  // 走中继或需要 ID 重定向的设备会连不上。
  void _connectMode({bool file = false, bool tunnel = false}) {
    if (_isLocal) {
      showToast('不能远程连接本机');
      return;
    }
    connect(
      context,
      widget.peer.id,
      isFileTransfer: file,
      isTcpTunneling: tunnel,
      isRDP: false,
      loginMethod: 'password',
    );
  }

  // uistyle: 「观看模式」= 连上之后切仅观看。RustDesk 没有「只读连接」参数，
  // 只有会话内的 sessionToggleOption(view-only)，所以先登记意图再连接。
  void _connectViewOnly() {
    UUConnectIntent.requestViewOnly(widget.peer.id);
    _connectMode();
  }

  // uistyle: 「重启」同理只能会话内做（sessionRestartRemoteDevice），要先连上；
  // 对端若没开「允许远程重启」，Rust 侧会忽略这条指令，连接不会断。
  Future<void> _confirmRestart() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重启设备'),
        content: Text('连接后将重启「$_name」，重启期间画面会中断。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('重启')),
        ],
      ),
    );
    if (ok != true) return;
    UUConnectIntent.requestRestart(widget.peer.id);
    _connectMode();
  }

  /// 2026-12-20（U15）：标题行 ⋮ —— 刷新 / 重命名 / 删除设备（对齐 UU 实机）。
  Future<void> _refreshPeer() async {
    await gFFI.abModel.pullAb(force: ForcePullAb.current, quiet: false);
    bind.queryOnlines(ids: [widget.peer.id]);
    if (mounted) setState(() {});
  }

  Future<void> _renamePeer() async {
    final ctrl = TextEditingController(text: _name);
    // 2026-12-20（rename-1~6）：UU「修改设备名称」弹窗 392×152、圆角≈16，
    // 焦点输入框 2px #3378F6 描边，下左「最多 40 字符」+下右计数，
    // 底部「取消」灰底 /「保存更改」#3378F6 蓝底、24 高。
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: SizedBox(
          width: 392,
          height: 152,
          child: Container(
            padding: const EdgeInsets.fromLTRB(25, 20, 25, 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('修改设备名称',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1A1A1A))),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  maxLength: 40,
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    hintText: '输入新的设备名称',
                    counterText: '',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: Color(0xFF3378F6)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide:
                          const BorderSide(color: Color(0xFF3378F6), width: 2),
                    ),
                  ),
                  onSubmitted: (_) => Navigator.pop(ctx, true),
                ),
                const SizedBox(height: 4),
                const Text('最多可输入 40 个字符',
                    style: TextStyle(fontSize: 11, color: Color(0xFF9A9A9A))),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: 68,
                      height: 24,
                      child: TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFFF2F2F2),
                          foregroundColor: const Color(0xFF1A1A1A),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6)),
                        ),
                        child: const Text('取消', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 11),
                    SizedBox(
                      width: 75,
                      height: 24,
                      child: TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFF3378F6),
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6)),
                        ),
                        child: const Text('保存更改',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final alias = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true || !mounted || alias.isEmpty || alias == _name) return;
    final res =
        await gFFI.abModel.changeAlias(id: widget.peer.id, alias: alias);
    if (!mounted) return;
    if (res) {
      setState(() {});
    } else {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('重命名失败，请确认已登录账号后重试'),
          behavior: SnackBarBehavior.floating));
    }
  }

  Future<void> _deletePeer() async {
    // 2026-12-20（del-1~5）：UU 删除确认 260×219、圆角≈24、底 #EEEDEC，
    // 左上蓝圆「!」Ø51，标题 18/700，底部「取消」灰 /「确认」#3378F6 胶囊。
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFFEEEDEC),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: SizedBox(
          width: 260,
          height: 219,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 51,
                  height: 51,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: Color(0xFF3378F6)),
                  child: const Center(
                    child: Text('!',
                        style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('删除设备',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A1A))),
                const SizedBox(height: 6),
                Text('确定删除「$_name」吗？退出登录后将与当前账号解除绑定。',
                    style: const TextStyle(
                        fontSize: 14, color: Color(0xFF5A5A5A))),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 28,
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xFFE2E2E2),
                            foregroundColor: const Color(0xFF1A1A1A),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('取消', style: TextStyle(fontSize: 13)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 28,
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xFF3378F6),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('确认', style: TextStyle(fontSize: 13)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final res = await gFFI.abModel.deletePeers([widget.peer.id]);
    if (!mounted) return;
    if (res) {
      if (stateGlobal.selectedPeer.value?.id == widget.peer.id) {
        stateGlobal.selectedPeer.value = null;
      }
    } else {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('删除失败，请确认已登录账号后重试'),
          behavior: SnackBarBehavior.floating));
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = widget.peer.online;
    final muted = UU.fg3(context);

    // 2026-12-20（U13）：在线胶囊 50×20、底 #181818、绿点 Ø8 亮绿、白字 11/600。
    Widget statusPill() => Container(
          height: 20,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF181818),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: online ? UU.onlineGreen : const Color(0xFFE5736F),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                online ? '在线' : '离线',
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                    color: Colors.white),
              ),
            ],
          ),
        );

    // 2026-12-20（U17/U18/U19）：功能条白底 #FCFCFC、近黑 #1A1A1A 14.5/600 图标 16、
    // 分隔线 #E0E0E0 高 18。
    Widget barItem(IconData icon, String label, VoidCallback? onTap,
        {bool divider = true}) {
      final enabled = onTap != null;
      final color =
          enabled ? const Color(0xFF1A1A1A) : muted.withOpacity(0.5);
      return Expanded(
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onTap,
                hoverColor: UU.fg(context).withOpacity(0.03),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: color),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (divider)
              Container(width: 1, height: 18, color: const Color(0xFFE0E0E0)),
          ],
        ),
      );
    }

    // 2026-12-20（U16）：「进入桌面 →」白字 15/600、无底、水平居中、距预览底 36。
    Widget enterButton() => _isLocal
        ? const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              '当前设备',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                shadows: [Shadow(color: Colors.black45, blurRadius: 10)],
              ),
            ),
          )
        : InkWell(
          onTap: _connectDesktop,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  online ? '进入桌面' : '重新连接',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    shadows: [Shadow(color: Colors.black45, blurRadius: 10)],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.arrow_forward, size: 15, color: Colors.white),
              ],
            ),
          ),
        );

    // 2026-12-21：离线态预览里的双按钮（远程开机 / 重新连接）。
    Widget offlineButton({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      bool filled = false,
    }) {
      final fg = filled ? const Color(0xFF1A1A1A) : Colors.white;
      return SizedBox(
        height: 32,
        child: Material(
          color: filled ? Colors.white : Colors.white.withOpacity(0.16),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: filled
                    ? null
                    : Border.all(color: Colors.white.withOpacity(0.22)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14, color: fg),
                  const SizedBox(width: 5),
                  Text(label,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: fg)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 2026-12-20（U1/U12/U15）：右栏 header 高 45、底 1px #ECECEC 线；
    // 在线胶囊 + 设备名 17/700 #0A0A0A + 名字后 27pt 的 ⋮ 菜单。
    final header = Container(
      height: 45,
      padding: const EdgeInsets.symmetric(horizontal: 40),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFECECEC), width: 1)),
      ),
      child: Row(
        children: [
          statusPill(),
          const SizedBox(width: 11.5),
          Flexible(
            child: Text(
              _name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0A0A0A)),
            ),
          ),
          if (_isLocal) ...[
            const SizedBox(width: 8),
            const UUTag('本机'),
          ],
          // 2026-12-21：⋮ 紧贴设备名后。原来这里固定 27pt 间距，且用 icon: 让
          // PopupMenuButton 包成 48×48 IconButton，图标居中又多出 ~16pt，合起来离名字 40+。
          // 改为 child: 紧凑按钮（无 48 最小尺寸）+ 4pt 间距。
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            tooltip: '',
            padding: EdgeInsets.zero,
            offset: const Offset(0, 24),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child:
                  Icon(Icons.more_vert, size: 16, color: Color(0xFF8D8D8D)),
            ),
            onSelected: (v) {
              if (v == 'refresh') {
                _refreshPeer();
              } else if (v == 'rename') {
                _renamePeer();
              } else if (v == 'delete') {
                _deletePeer();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'refresh',
                  height: 36,
                  textStyle:
                      TextStyle(fontSize: 13.5, color: Color(0xFF1A1A1A)),
                  child: Text('刷新')),
              PopupMenuItem(
                  value: 'rename',
                  height: 36,
                  textStyle:
                      TextStyle(fontSize: 13.5, color: Color(0xFF1A1A1A)),
                  child: Text('重命名')),
              PopupMenuItem(
                  value: 'delete',
                  height: 36,
                  textStyle:
                      TextStyle(fontSize: 13.5, color: Color(0xFF1A1A1A)),
                  child: Text('删除设备')),
            ],
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: SingleChildScrollView(
            // 2026-12-20（U14）：正文左右留白 40 / 35；卡片距 header 底 30（UU 75.5-45）。
            padding: const EdgeInsets.fromLTRB(40, 30, 35, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 预览 + 功能条：一张卡片。预览比例照 UU 实测 606.5:240 ≈ 2.53。
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE5E5E5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius:
                            const BorderRadius.vertical(top: Radius.circular(7)),
                        child: AspectRatio(
                          // 2026-12-20（home-6）：UU 实机预览 600×240 = 2.5。
                          aspectRatio: 2.5,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Rust 侧不回传远端画面，这里按对端平台画一张虚拟桌面
                              // （壁纸 + 任务栏/菜单栏）。平台一眼可辨，但不冒充真截图。
                              _VirtualDesktop(
                                  platform: widget.peer.platform,
                                  online: online),
                              if (!online)
                                const Positioned.fill(
                                  child: IgnorePointer(
                                    child: ColoredBox(color: Color(0x4D000000)),
                                  ),
                                ),
                              // 2026-12-21：在线保留底部「进入桌面 →」；离线改为居中三层
                              //（状态标题 / 说明 / 双按钮），修掉离线时三行文字挤在
                              // 预览底部贴边、和底栏交界处观感断裂的问题。
                              if (online)
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 36),
                                    child: enterButton(),
                                  ),
                                )
                              else
                                Positioned.fill(
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 24),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            '设备当前离线',
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                              shadows: [
                                                Shadow(
                                                    color: Colors.black38,
                                                    blurRadius: 8),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            '可尝试重新连接；若设备已关机，'
                                            '可在同一局域网下远程开机',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              height: 1.4,
                                              color: Colors.white.withOpacity(0.78),
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              offlineButton(
                                                icon: Icons.power_settings_new,
                                                label: '远程开机',
                                                onTap: _wakeOnLanDialog,
                                              ),
                                              const SizedBox(width: 10),
                                              offlineButton(
                                                icon: Icons.refresh,
                                                label: '重新连接',
                                                onTap: _connectDesktop,
                                                filled: true,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        height: 51,
                        decoration: const BoxDecoration(
                          // 2026-12-20（home-7）：功能条底 #FCFCFC → #FDFDFD。
                          color: Color(0xFFFDFDFD),
                          borderRadius:
                              BorderRadius.vertical(bottom: Radius.circular(7)),
                          border: Border(
                              top: BorderSide(
                                  color: Color(0xFFECECEC), width: 1)),
                        ),
                        child: Row(
                          children: [
                            // uistyle: 只保留四项（终端、关机按产品决定不做），
                            // 右侧不再放「更多」格子 —— 弹层一并砍掉。
                            // 2026-12-21：离线 / 本机时四项统一置灰（onTap 传 null）。
                            // 2026-12-20（filetrans-1/2/3）：UU 视觉外壳 + 真实传输入口。
                            barItem(
                                Icons.folder_outlined,
                                '文件传输',
                                (_isLocal || !online)
                                    ? null
                                    : () => showUUFileTransferDialog(context,
                                        onRealTransfer: () =>
                                            _connectMode(file: true))),
                            barItem(Icons.play_circle_outline, '观看模式',
                                (_isLocal || !online) ? null : _connectViewOnly),
                            // 2026-12-20（portmap-1/2）：UU 视觉外壳 + 真实隧道入口。
                            barItem(
                                Icons.settings_ethernet,
                                '端口映射',
                                (_isLocal || !online)
                                    ? null
                                    : () => showUUPortMapDialog(context,
                                        onRealTunnel: () =>
                                            _connectMode(tunnel: true))),
                            barItem(Icons.restart_alt_rounded, '重启',
                                (_isLocal || !online) ? null : _confirmRestart,
                                divider: false),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 右栏预览里的「虚拟桌面」。
///
/// Rust 侧没有把远端画面回传给 UI 的接口（`src/ui_interface.rs` 里没有
/// capture / thumbnail / snapshot），所以这里不做真截图，只按对端平台画一张
/// 桌面缩略。为了让「哪台是 Win、哪台是 Mac」一眼可辨，各系统只保留最具
/// 辨识度的标志物，放大到能看清：
///   Windows —— 居中任务栏（田字标 + 搜索胶囊 + 托盘时钟）、窗口右上 ─ □ ✕、方角
///   macOS   —— 顶部菜单栏（苹果标 + 菜单项）、窗口左上红黄绿三色点、彩色 Dock、圆角
///   Linux   —— 顶部状态栏 + 左侧竖排启动器
/// 平台徽标：Windows 画四格田字、macOS 用苹果标、其余用通用图标。
/// 尺寸与颜色由调用方给，好在浅色 header（muted）和壁纸水印（白）两处复用。
class _PlatformMark extends StatelessWidget {
  const _PlatformMark(this.platform, {required this.size, required this.color});

  final String platform;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = platform.toLowerCase();
    if (p.contains('win')) {
      final gap = size * 0.11;
      final q = (size - gap) / 2;
      return SizedBox(
        width: size,
        height: size,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var r = 0; r < 2; r++)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 2; i++)
                    Container(width: q, height: q, color: color),
                ],
              ),
          ],
        ),
      );
    }
    if (p.contains('mac') || p.contains('osx') || p.contains('darwin')) {
      return Icon(Icons.apple, size: size * 1.16, color: color);
    }
    if (p.contains('linux')) return Icon(Icons.computer, size: size, color: color);
    if (p.contains('android')) {
      return Icon(Icons.smartphone, size: size, color: color);
    }
    if (p.contains('ios')) return Icon(Icons.phone_iphone, size: size, color: color);
    return Icon(Icons.devices, size: size, color: color);
  }
}

class _VirtualDesktop extends StatelessWidget {
  const _VirtualDesktop({required this.platform, required this.online});

  final String platform;
  final bool online;

  /// windows / macos / linux
  String get _family {
    final p = platform.toLowerCase();
    if (p.contains('win')) return 'windows';
    if (p.contains('mac') || p.contains('osx') || p.contains('darwin')) {
      return 'macos';
    }
    return 'linux';
  }

  @override
  Widget build(BuildContext context) {
    final fam = _family;
    final isWin = fam == 'windows';
    final isMac = fam == 'macos';

    final wall = !online
        ? const [Color(0xFF6E747B), Color(0xFF51575E), Color(0xFF343A40)]
        : isWin
            ? const [Color(0xFF0A2A55), Color(0xFF2069BF), Color(0xFF05162A)]
            : isMac
                ? const [Color(0xFF2C1E52), Color(0xFF8C4478), Color(0xFFF2905F)]
                : const [Color(0xFF0E2E34), Color(0xFF2C6B61), Color(0xFF06171B)];

    return LayoutBuilder(builder: (ctx, c) {
      final w = c.maxWidth;
      final h = c.maxHeight;
      if (w <= 4 || h <= 4) return const SizedBox.shrink();

      // 标志性尺寸：任务栏/菜单栏越显眼，平台越好认
      final barH = isWin
          ? (h * 0.145).clamp(15.0, 34.0).toDouble()
          : (h * 0.095).clamp(12.0, 24.0).toDouble();
      final winRad = isMac
          ? (h * 0.05).clamp(6.0, 14.0).toDouble()
          : (h * 0.022).clamp(3.0, 7.0).toDouble();

      Widget glow(Alignment al, double frac, double op) => Positioned.fill(
            child: Align(
              alignment: al,
              child: FractionallySizedBox(
                widthFactor: frac,
                heightFactor: frac,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [
                      Colors.white.withOpacity(op),
                      Colors.white.withOpacity(0),
                    ]),
                  ),
                ),
              ),
            ),
          );

      // 一扇窗口。macStyle 决定标题栏是红黄绿三点还是 ─ □ ✕。
      Widget pane({
        required double left,
        required double top,
        required double width,
        required double height,
        required double opacity,
        required bool macStyle,
      }) {
        final pad = (height * 0.11).clamp(2.5, 11.0).toDouble();
        final line = (height * 0.055).clamp(1.8, 5.5).toDouble();
        final th = (height * 0.2).clamp(9.0, 24.0).toDouble();
        final glyph = (th * 0.48).clamp(4.0, 9.0).toDouble();
        final tl = (th * 0.5).clamp(3.2, 7.0).toDouble();
        final ink = Colors.black.withOpacity(0.13);

        // 外层 Column 是 stretch，包一层 Align 才能让分数宽度生效
        Widget bar(double f) => Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: f,
                child: Container(
                  height: line,
                  decoration: BoxDecoration(
                    color: ink,
                    borderRadius: BorderRadius.circular(line / 2),
                  ),
                ),
              ),
            );

        // macOS 标题栏：左三色点 + 居中标题
        Widget macTitle() => Container(
              height: th,
              color: Colors.white.withOpacity(0.5),
              padding: EdgeInsets.symmetric(horizontal: th * 0.4),
              child: Row(
                children: [
                  for (final col in const [
                    Color(0xFFFF5F57),
                    Color(0xFFFEBC2E),
                    Color(0xFF28C840),
                  ])
                    Padding(
                      padding: EdgeInsets.only(right: tl * 0.7),
                      child: Container(
                        width: tl,
                        height: tl,
                        decoration:
                            BoxDecoration(shape: BoxShape.circle, color: col),
                      ),
                    ),
                  Expanded(
                    child: Center(
                      child: Container(
                        width: width * 0.24,
                        height: (th * 0.1).clamp(1.0, 2.0).toDouble(),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  ),
                  // 让标题在视觉上居中
                  SizedBox(width: tl * 3.7),
                ],
              ),
            );

        // Windows 标题栏：左应用标 + 标题 + 右 ─ □ ✕
        Widget winTitle() => Container(
              height: th,
              color: Colors.white.withOpacity(0.72),
              padding: EdgeInsets.symmetric(horizontal: th * 0.32),
              child: Row(
                children: [
                  Container(
                    width: glyph,
                    height: glyph,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2069BF).withOpacity(0.9),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  SizedBox(width: th * 0.3),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: width * 0.28,
                        height: (th * 0.12).clamp(1.0, 2.5).toDouble(),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  ),
                  Icon(Icons.remove,
                      size: glyph, color: Colors.black.withOpacity(0.4)),
                  SizedBox(width: th * 0.3),
                  Icon(Icons.crop_square,
                      size: glyph * 0.86, color: Colors.black.withOpacity(0.4)),
                  SizedBox(width: th * 0.3),
                  Icon(Icons.close,
                      size: glyph, color: Colors.black.withOpacity(0.4)),
                ],
              ),
            );

        return Positioned(
          left: left,
          top: top,
          width: width,
          height: height,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(opacity),
              borderRadius: BorderRadius.circular(winRad),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(online ? 0.3 : 0.18),
                  blurRadius: (height * 0.18).clamp(4.0, 22.0).toDouble(),
                  offset: Offset(0, (height * 0.06).clamp(1.0, 5.0).toDouble()),
                ),
              ],
            ),
            child: Column(
              children: [
                macStyle ? macTitle() : winTitle(),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(pad),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 左侧栏
                        Container(
                          width: width * 0.2,
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(winRad * 0.6),
                          ),
                          padding: EdgeInsets.symmetric(
                              horizontal: pad * 0.4, vertical: pad * 0.5),
                          child: Column(
                            children: [
                              for (var i = 0; i < 3; i++)
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: FractionallySizedBox(
                                      widthFactor: i == 0 ? 0.9 : 0.62,
                                      child: Container(
                                        height: line * 0.9,
                                        decoration: BoxDecoration(
                                          color: ink,
                                          borderRadius: BorderRadius.circular(
                                              line / 2),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(width: pad * 0.8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              bar(0.42),
                              SizedBox(height: line * 1.2),
                              bar(0.86),
                              SizedBox(height: line * 0.8),
                              bar(0.7),
                              SizedBox(height: line * 1.4),
                              Expanded(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: ink.withOpacity(0.55),
                                    borderRadius:
                                        BorderRadius.circular(winRad * 0.7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      // Windows 任务栏：左侧田字标、居中搜索胶囊、右侧托盘
      Widget windowsTaskbar() => Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: barH,
              color: Colors.black.withOpacity(0.5),
              padding: EdgeInsets.symmetric(horizontal: barH * 0.5),
              child: Row(
                children: [
                  // 田字标（Windows logo）
                  SizedBox(
                    width: barH * 0.46,
                    height: barH * 0.46,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var r = 0; r < 2; r++)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (var i = 0; i < 2; i++)
                                Container(
                                  width: barH * 0.19,
                                  height: barH * 0.19,
                                  color: Colors.white.withOpacity(0.92),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  SizedBox(width: barH * 0.55),
                  // 搜索胶囊
                  Container(
                    width: w * 0.17,
                    height: barH * 0.42,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(barH),
                      border: Border.all(
                          color: Colors.white.withOpacity(0.14), width: 0.8),
                    ),
                  ),
                  const Spacer(),
                  // 托盘图标
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: EdgeInsets.only(right: barH * 0.26),
                      child: Container(
                        width: barH * 0.2,
                        height: barH * 0.2,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.42),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  SizedBox(width: barH * 0.2),
                  // 时钟
                  Container(
                    width: barH * 1.5,
                    height: barH * 0.24,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ],
              ),
            ),
          );

      // macOS 顶部菜单栏：苹果标 + 四个菜单项 + 右侧状态
      Widget macMenuBar() => Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: Container(
              height: barH,
              color: Colors.black.withOpacity(0.42),
              padding: EdgeInsets.symmetric(horizontal: barH * 0.5),
              child: Row(
                children: [
                  Icon(Icons.apple,
                      size: barH * 0.82,
                      color: Colors.white.withOpacity(0.95)),
                  SizedBox(width: barH * 0.55),
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: EdgeInsets.only(right: barH * 0.55),
                      child: Container(
                        width: barH * (i == 0 ? 1.5 : 1.0),
                        height: (barH * 0.16).clamp(1.5, 3.5).toDouble(),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.62),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  const Spacer(),
                  for (var i = 0; i < 2; i++)
                    Padding(
                      padding: EdgeInsets.only(right: barH * 0.3),
                      child: Container(
                        width: barH * 0.3,
                        height: barH * 0.14,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  Container(
                    width: barH * 0.9,
                    height: barH * 0.22,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ],
              ),
            ),
          );

      // macOS Dock：彩色应用图标，是最强的辨识符号
      Widget macDock() => Positioned(
            left: w * 0.24,
            right: w * 0.24,
            bottom: h * 0.03,
            child: Container(
              height: barH * 1.7,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.24),
                borderRadius: BorderRadius.circular(barH * 0.55),
                border: Border.all(
                    color: Colors.white.withOpacity(0.22), width: 0.8),
              ),
              padding: EdgeInsets.symmetric(horizontal: barH * 0.3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final col in const [
                    Color(0xFF3B82F6),
                    Color(0xFF22C55E),
                    Color(0xFFF59E0B),
                    Color(0xFF8B5CF6),
                    Color(0xFF94A3B8),
                  ])
                    Container(
                      width: barH * 0.92,
                      height: barH * 0.92,
                      decoration: BoxDecoration(
                        color: online ? col : col.withOpacity(0.55),
                        borderRadius: BorderRadius.circular(barH * 0.24),
                      ),
                    ),
                ],
              ),
            ),
          );

      // Linux：顶栏 + 左侧竖排启动器
      Widget linuxBars() => Positioned.fill(
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: Container(
                    height: barH,
                    color: Colors.black.withOpacity(0.4),
                    padding: EdgeInsets.symmetric(horizontal: barH * 0.6),
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        Container(
                          width: barH * 0.42,
                          height: barH * 0.16,
                          color: Colors.white.withOpacity(0.6),
                        ),
                        const Spacer(),
                        Container(
                          width: barH * 0.9,
                          height: barH * 0.16,
                          color: Colors.white.withOpacity(0.45),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: w * 0.02,
                  top: h * 0.2,
                  child: Column(
                    children: [
                      for (final col in const [
                        Color(0xFF22C55E),
                        Color(0xFF3B82F6),
                        Color(0xFFF59E0B),
                      ])
                        Padding(
                          padding: EdgeInsets.only(bottom: barH * 0.28),
                          child: Container(
                            width: barH * 0.8,
                            height: barH * 0.8,
                            decoration: BoxDecoration(
                              color: online ? col : col.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(barH * 0.22),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );

      return Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: wall,
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
          glow(Alignment.topLeft, 0.95, online ? 0.22 : 0.10),
          glow(Alignment.bottomRight, 0.8, online ? 0.14 : 0.06),
          // 后窗
          pane(
            left: w * 0.4,
            top: h * (isMac ? 0.4 : 0.42),
            width: w * 0.55,
            height: h * 0.38,
            opacity: 0.66,
            macStyle: isMac,
          ),
          // 前窗
          pane(
            left: w * 0.07,
            top: h * (isMac ? 0.14 : 0.1),
            width: w * 0.6,
            height: h * 0.55,
            opacity: 0.93,
            macStyle: isMac,
          ),
          // 壁纸右上的系统徽标：配色只差个色相，认不准平台；
          // 这一枚 logo + 名称是硬标识，扫一眼就能分出 Win / Mac
          Positioned(
            right: w * 0.045,
            top: h * 0.19,
            child: IgnorePointer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(
                    opacity: online ? 0.86 : 0.5,
                    child: _PlatformMark(
                      platform,
                      size: (h * 0.1).clamp(17.0, 34.0).toDouble(),
                      color: Colors.white.withOpacity(0.94),
                    ),
                  ),
                  SizedBox(height: (h * 0.018).clamp(3.0, 6.0).toDouble()),
                  Text(
                    isWin ? 'Windows' : (isMac ? 'macOS' : 'Linux'),
                    style: TextStyle(
                      fontSize: (h * 0.042).clamp(9.0, 12.0).toDouble(),
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      color: Colors.white.withOpacity(online ? 0.86 : 0.55),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isWin) windowsTaskbar(),
          if (isMac) ...[macMenuBar(), macDock()],
          if (!isWin && !isMac) linuxBars(),
        ],
      );
    });
  }
}
