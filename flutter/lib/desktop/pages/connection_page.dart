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

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../common/widgets/peer_tab_page.dart';
import '../../common/widgets/autocomplete.dart';
import '../../models/platform_model.dart';
import '../../desktop/widgets/material_mod_popup_menu.dart' as mod_menu;
import '../../desktop/widgets/uu_all_devices.dart';
import '../../desktop/widgets/uu_kit.dart';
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

  double get em => 14.0;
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
  final TextEditingController _idEditingController = TextEditingController();

  String selectedConnectionType = 'Connect';

  bool isWindowMinimized = false;

  final AllPeersLoader _allPeersLoader = AllPeersLoader();

  // https://github.com/flutter/flutter/issues/157244
  Iterable<Peer> _autocompleteOpts = [];

  final _menuOpen = false.obs;

  @override
  void initState() {
    super.initState();
    _allPeersLoader.init(setState);
    _idFocusNode.addListener(onFocusChanged);
    if (_idController.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final lastRemoteId = await bind.mainGetLastRemoteId();
        if (lastRemoteId != _idController.id) {
          setState(() {
            _idController.id = lastRemoteId;
          });
        }
      });
    }
    Get.put<TextEditingController>(_idEditingController);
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
    _idEditingController.dispose();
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

      final textLength = _idEditingController.value.text.length;
      // Select all to facilitate removing text, just following the behavior of address input of chrome.
      _idEditingController.selection =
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
      if (ConnectionPage.showAllDevices.value) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UUContentPadding(
              child: Padding(
                padding: EdgeInsets.only(top: 18),
                child: UUPageTitle('全部设备'),
              ),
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
      // uistyle: 「开始协助」态 —— 与「全部设备」共用同一套标题位置与留白。
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const UUContentPadding(
            child: Padding(
              padding: EdgeInsets.only(top: 18),
              child: UUPageTitle('开始协助'),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: UUContentPadding(
                    child: _buildRemoteIDTextField(context),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(child: PeerTabPage()),
              ],
            ),
          ),
          if (!isOutgoingOnly) const Divider(height: 1),
          if (!isOutgoingOnly) OnlineStatusWidget()
        ],
      );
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

  /// UI for the remote ID TextField.
  /// Search for a peer.
  Widget _buildRemoteIDTextField(BuildContext context) {
    // uistyle 2026-12-14: 原来这里是「白卡 + 大阴影 + 22 号标题」，和首页的
    // 浅灰卡、14.5 号正文完全两套。改成与首页卡片同一套：UU.fill 底、1px 描边、
    // 圆角 10、标题 14.5/500，输入框 15 号带描边，按钮 36 高主色蓝。
    var w = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
          color: UU.fill(context),
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          border: Border.all(color: UU.border(context))),
      child: Ink(
        child: Column(
          children: [
            Row(
              children: [
                Text('控制远程桌面',
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: UU.fg(context))),
                const SizedBox(width: 4),
                Tooltip(
                  waitDuration: const Duration(milliseconds: 300),
                  message: translate('id_input_tip'),
                  child: Icon(Icons.help_outline_outlined,
                      size: 14, color: UU.fg3(context)),
                ),
              ],
            ).marginOnly(bottom: 12),
            Row(
              children: [
                Expanded(
                    child: RawAutocomplete<Peer>(
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    if (textEditingValue.text == '') {
                      _autocompleteOpts = const Iterable<Peer>.empty();
                    } else if (_allPeersLoader.peers.isEmpty &&
                        !_allPeersLoader.isPeersLoaded) {
                      Peer emptyPeer = Peer(
                        id: '',
                        username: '',
                        hostname: '',
                        alias: '',
                        platform: '',
                        tags: [],
                        hash: '',
                        password: '',
                        forceAlwaysRelay: false,
                        rdpPort: '',
                        rdpUsername: '',
                        loginName: '',
                        device_group_name: '',
                        note: '',
                      );
                      _autocompleteOpts = [emptyPeer];
                    } else {
                      String textWithoutSpaces =
                          textEditingValue.text.replaceAll(" ", "");
                      if (int.tryParse(textWithoutSpaces) != null) {
                        textEditingValue = TextEditingValue(
                          text: textWithoutSpaces,
                          selection: textEditingValue.selection,
                        );
                      }
                      String textToFind = textEditingValue.text.toLowerCase();
                      _autocompleteOpts = _allPeersLoader.peers
                          .where((peer) =>
                              peer.id.toLowerCase().contains(textToFind) ||
                              peer.username
                                  .toLowerCase()
                                  .contains(textToFind) ||
                              peer.hostname
                                  .toLowerCase()
                                  .contains(textToFind) ||
                              peer.alias.toLowerCase().contains(textToFind))
                          .toList();
                      _allPeersLoader.queryOnlines(_autocompleteOpts);
                    }
                    return _autocompleteOpts;
                  },
                  focusNode: _idFocusNode,
                  textEditingController: _idEditingController,
                  fieldViewBuilder: (
                    BuildContext context,
                    TextEditingController fieldTextEditingController,
                    FocusNode fieldFocusNode,
                    VoidCallback onFieldSubmitted,
                  ) {
                    updateTextAndPreserveSelection(
                        fieldTextEditingController, _idController.text);
                        return Obx(() => TextField(
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: TextInputType.visiblePassword,
                          focusNode: fieldFocusNode,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.3,
                            color: UU.fg(context),
                          ),
                          maxLines: 1,
                          cursorColor: UU.accent,
                          decoration: InputDecoration(
                              filled: true,
                              fillColor: Theme.of(context).scaffoldBackgroundColor,
                              counterText: '',
                              isDense: true,
                              hintText: _idInputFocused.value
                                  ? null
                                  : translate('Enter Remote ID'),
                              hintStyle: TextStyle(
                                  fontSize: 15, color: UU.fg3(context)),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 11),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide:
                                      BorderSide(color: UU.border(context))),
                              enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide:
                                      BorderSide(color: UU.border(context))),
                              focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide:
                                      const BorderSide(color: UU.accent))),
                          controller: fieldTextEditingController,
                          inputFormatters: [IDTextInputFormatter()],
                          onChanged: (v) {
                            _idController.id = v;
                          },
                          onSubmitted: (_) {
                            onConnect();
                          },
                        ).workaroundFreezeLinuxMint());
                  },
                  onSelected: (option) {
                    setState(() {
                      _idController.id = option.id;
                      FocusScope.of(context).unfocus();
                    });
                  },
                  optionsViewBuilder: (BuildContext context,
                      AutocompleteOnSelected<Peer> onSelected,
                      Iterable<Peer> options) {
                    options = _autocompleteOpts;
                    double maxHeight = options.length * 50;
                    if (options.length == 1) {
                      maxHeight = 52;
                    } else if (options.length == 3) {
                      maxHeight = 146;
                    } else if (options.length == 4) {
                      maxHeight = 193;
                    }
                    maxHeight = maxHeight.clamp(0, 200);

                    return Align(
                      alignment: Alignment.topLeft,
                      child: Container(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.3),
                                blurRadius: 5,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: Material(
                                elevation: 4,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: maxHeight,
                                    maxWidth: 319,
                                  ),
                                  child: _allPeersLoader.peers.isEmpty &&
                                          !_allPeersLoader.isPeersLoaded
                                      ? Container(
                                          height: 80,
                                          child: Center(
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ))
                                      : Padding(
                                          padding:
                                              const EdgeInsets.only(top: 5),
                                          child: ListView(
                                            children: options
                                                .map((peer) =>
                                                    AutocompletePeerTile(
                                                        onSelect: () =>
                                                            onSelected(peer),
                                                        peer: peer))
                                                .toList(),
                                          ),
                                        ),
                                ),
                              ))),
                    );
                  },
                )),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12.0),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                SizedBox(
                  height: 36.0,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: UU.accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      minimumSize: const Size(0, 36),
                      textStyle: const TextStyle(fontSize: 13.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () {
                      onConnect();
                    },
                    child: Text(translate("Connect")),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 36.0,
                  width: 36.0,
                  decoration: BoxDecoration(
                    border: Border.all(color: UU.border(context)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: StatefulBuilder(
                      builder: (context, setState) {
                        var offset = Offset(0, 0);
                        return Obx(() => InkWell(
                              child: _menuOpen.value
                                  ? Transform.rotate(
                                      angle: pi,
                                      child: Icon(IconFont.more, size: 16),
                                    )
                                  : Icon(IconFont.more, size: 16),
                              onTapDown: (e) {
                                offset = e.globalPosition;
                              },
                              onTap: () async {
                                _menuOpen.value = true;
                                final x = offset.dx;
                                final y = offset.dy;
                                await mod_menu
                                    .showMenu(
                                  context: context,
                                  position: RelativeRect.fromLTRB(x, y, x, y),
                                  items: [
                                    (
                                      'Transfer file',
                                      () => onConnect(isFileTransfer: true)
                                    ),
                                    if (!isViewCameraMenuHidden())
                                      (
                                        'View camera',
                                        () => onConnect(isViewCamera: true)
                                      ),
                                    if (!isTerminalMenuHidden())
                                      (
                                        '${translate('Terminal')} (beta)',
                                        () => onConnect(isTerminal: true)
                                      ),
                                    // `connect` routes this through the
                                    // desktop path only; the peer card gates
                                    // it the same way.
                                    if (isDesktop && !isTcpTunnelingMenuHidden())
                                      (
                                        'TCP tunneling',
                                        () => onConnect(isTcpTunneling: true)
                                      ),
                                  ]
                                      .map<MenuEntryBase<String>>(
                                          (e) => MenuEntryButton<String>(
                                            childBuilder: (TextStyle? style) =>
                                                Text(
                                              translate(e.$1),
                                              style: style,
                                            ),
                                            proc: () => e.$2(),
                                            padding: EdgeInsets.symmetric(
                                                horizontal:
                                                    kDesktopMenuPadding.left),
                                            dismissOnClicked: true,
                                          ))
                                      .followedBy([
                                        MenuEntryDivider<String>(),
                                        _requestApprovalMenu(context),
                                      ])
                                      .map((e) => e.build(
                                          context,
                                          const MenuConfig(
                                              commonColor: CustomPopupMenuTheme
                                                  .commonColor,
                                              height:
                                                  CustomPopupMenuTheme.height,
                                              dividerHeight:
                                                  CustomPopupMenuTheme
                                                      .dividerHeight)))
                                      .expand((i) => i)
                                      .toList(),
                                  elevation: 8,
                                )
                                    .then((_) {
                                  _menuOpen.value = false;
                                });
                              },
                            ));
                      },
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
    return Container(
        constraints: const BoxConstraints(maxWidth: 600), child: w);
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

  String get _name {
    final p = widget.peer;
    if (p.alias.isNotEmpty) return p.alias;
    if (p.hostname.isNotEmpty) return p.hostname;
    return p.id;
  }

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
        return AlertDialog(
          title: const Text('远程开机（局域网唤醒）'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '需被控电脑已在 BIOS 和网卡属性中开启 Wake-on-LAN，'
                  '且本机与它在同一局域网。',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: macCtrl,
                  decoration: const InputDecoration(
                    labelText: '被控机 MAC 地址',
                    hintText: 'AA:BB:CC:DD:EE:FF',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: bcCtrl,
                  decoration: const InputDecoration(
                    labelText: '广播地址（一般不用改）',
                    hintText: '255.255.255.255',
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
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
                  setLocal(() => err = e.toString().replaceFirst('FormatException: ', ''));
                }
              },
              child: const Text('发送唤醒包'),
            ),
          ],
        );
      }),
    );
    macCtrl.dispose();
    bcCtrl.dispose();
  }

  void _connectDesktop() =>
      connect(context, widget.peer.id, loginMethod: 'password');

  // uistyle: 四连快捷复用 RustDesk 既有能力，不做假入口。
  // 「观看模式」没有对应的只读连接参数，用「摄像头」(isViewCamera) 顶上，
  // 语义不同但至少是真实可用的功能。
  //
  // 这里必须走 connect() 而不是直接 connectMainDesktop()：
  // connect() 会先做 bind.mainHandleRelayId（把展示用的 ID 换成实际 relay id、
  // 置 forceRelay），再按 desktopType 分发到 connectMainDesktop。绕过它的话，
  // 走中继或需要 ID 重定向的设备会连不上。
  void _connectMode({bool file = false, bool tunnel = false}) {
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

  @override
  Widget build(BuildContext context) {
    final online = widget.peer.online;
    final muted = UU.fg3(context);

    // uistyle: 标题行照实测 —— 左「● 在线」深色胶囊，右设备名（名字后不再挂 ⋮）。
    // 原来是状态单独一行、名字另起一行，与 UU 差一档层次。
    Widget statusPill() => Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1D21),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: online
                      ? const Color(0xFF3DDC84)
                      : const Color(0xFFE5736F),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                online ? '在线' : '离线',
                style: const TextStyle(
                    fontSize: 11.5, height: 1.0, color: Colors.white),
              ),
            ],
          ),
        );

    // uistyle: 功能条 —— 实测贴死在预览图下沿，同属一张卡片，中间一条细竖线分隔。
    // 原来这条四连浮在预览图外面，看起来是两块东西。
    Widget barItem(IconData icon, String label, VoidCallback? onTap,
        {bool divider = true}) {
      final enabled = onTap != null;
      final color = enabled ? UU.fg2(context) : muted.withOpacity(0.5);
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
                    Icon(icon, size: 15, color: color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: color),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (divider)
              Container(width: 1, height: 16, color: UU.border(context)),
          ],
        ),
      );
    }

    // uistyle: 标题行右侧不再挂 ⋮ 菜单。
    // 复制 ID（同账号下不需要）、摄像头（用不上）、清除已保存密码（密码归账号体系）、
    // 关闭详情（切左栏设备即可）四项经确认全部无用，整块去掉。

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              statusPill(),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: UU.fg(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 预览 + 功能条：一张卡片。实测预览区约 2.5:1，圆角 8，中缝一条描边。
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: UU.border(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(7)),
                  child: AspectRatio(
                    aspectRatio: 2.5,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Rust 侧不回传远端画面，这里按对端平台画一张虚拟桌面
                        // （壁纸 + 任务栏/菜单栏）。平台一眼可辨，但不冒充真截图。
                        _VirtualDesktop(
                            platform: widget.peer.platform, online: online),
                        if (!online)
                          const Positioned.fill(
                            child: IgnorePointer(
                              child: ColoredBox(color: Color(0x4D000000)),
                            ),
                          ),
                        // uistyle: 无论在线与否都保留可点的发起入口。
                        // 之前整块被 if (online) 藏掉，在线状态一旦误判（或会话
                        // 误触关闭后状态未刷新）就没有任何手动重新连接的按钮。
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: _connectDesktop,
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        online ? '进入桌面' : '重新连接',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white,
                                          shadows: [
                                            Shadow(
                                                color: Colors.black
                                                    .withOpacity(0.35),
                                                blurRadius: 10),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Icon(Icons.arrow_forward,
                                          size: 16, color: Colors.white),
                                    ],
                                  ),
                                ),
                              ),
                              if (!online) ...[
                                const SizedBox(height: 4),
                                Text(
                                  '当前显示离线，点击仍可尝试连接',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.white.withOpacity(0.75)),
                                ),
                                const SizedBox(height: 2),
                                InkWell(
                                  onTap: _wakeOnLanDialog,
                                  borderRadius: BorderRadius.circular(6),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.power_settings_new,
                                            size: 13,
                                            color: Colors.white
                                                .withOpacity(0.9)),
                                        const SizedBox(width: 4),
                                        Text(
                                          '远程开机',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.white
                                                  .withOpacity(0.9),
                                              decoration:
                                                  TextDecoration.underline,
                                              decorationColor:
                                                  Colors.white54),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: UU.fill(context),
                    borderRadius:
                        const BorderRadius.vertical(bottom: Radius.circular(7)),
                    border: Border(top: BorderSide(color: UU.border(context))),
                  ),
                  child: Row(
                    children: [
                      // uistyle: 只保留四项（终端、关机按产品决定不做），
                      // 右侧不再放「更多」格子 —— 弹层一并砍掉。
                      // 四项始终可点：在线状态误判时也能手动发起。
                      barItem(Icons.folder_outlined, '文件传输',
                          () => _connectMode(file: true)),
                      barItem(Icons.play_circle_outline, '观看模式',
                          _connectViewOnly),
                      barItem(Icons.settings_ethernet, '端口映射',
                          () => _connectMode(tunnel: true)),
                      barItem(Icons.restart_alt_rounded, '重启',
                          _confirmRestart,
                          divider: false),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // uistyle: 设备信息卡 —— UU 详情页在预览下方补一条「设备 ID / 连接方式」，
          // 用浅灰圆角卡承载，不放密码（同账号免密，密码归账号体系）。
          _uuInfoCard(context),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  /// uistyle: 设备信息卡（设备 ID + 连接方式），对齐 UU 详情页的只读信息区。
  Widget _uuInfoCard(BuildContext context) {
    final p = widget.peer;
    // 连接方式：同账号下的地址簿设备走 P2P 直连；强制中继才显示中继。
    final connType = p.forceAlwaysRelay ? '中继' : '直连';
    Widget infoRow(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                child: Text(
                  label,
                  style: TextStyle(fontSize: 13, color: UU.fg2(context)),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                      fontSize: 13,
                      color: UU.fg(context),
                      fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: UU.fill(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: UU.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          infoRow('设备 ID', formatID(p.id)),
          Divider(height: 1, color: UU.border(context)),
          infoRow('连接方式', connType),
        ],
      ),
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
