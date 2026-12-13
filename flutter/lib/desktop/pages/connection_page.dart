// main window right pane

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common/widgets/connection_page_title.dart';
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
    var w = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.07),
                blurRadius: 20,
                offset: const Offset(0, 4)),
          ]),
      child: Ink(
        child: Column(
          children: [
            getConnectionPageTitle(context, false).marginOnly(bottom: 15),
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
                          style: const TextStyle(
                            fontFamily: 'WorkSans',
                            fontSize: 21,
                            height: 1.3,
                          ),
                          maxLines: 1,
                          cursorColor:
                              Theme.of(context).textTheme.titleLarge?.color,
                          decoration: InputDecoration(
                              filled: false,
                              counterText: '',
                              hintText: _idInputFocused.value
                                  ? null
                                  : translate('Enter Remote ID'),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11)),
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
              padding: const EdgeInsets.only(top: 13.0),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                SizedBox(
                  height: 40.0,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      onConnect();
                    },
                    child: Text(translate("Connect")),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 40.0,
                  width: 40.0,
                  decoration: BoxDecoration(
                    border: Border.all(color: Theme.of(context).dividerColor),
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
  // uistyle: 内部使用，界面始终处于「已登录」形态 —— 身份由账号体系带过去，
  // 右栏不再摆「验证密码」输入框（等价于 UU 登录态下的样子）。
  // 这里只保留「这台设备存没存过密码」的判断，供「更多」菜单里的清除入口使用；
  // 发起连接时 password 传 null，Rust 会直接用配置里存着的那个。
  bool _hasSavedPwd = false;

  @override
  void initState() {
    super.initState();
    _loadSavedPassword();
  }

  Future<void> _loadSavedPassword() async {
    var has = false;
    try {
      has = await bind.mainPeerHasPassword(id: widget.peer.id);
    } catch (e) {
      debugPrint('mainPeerHasPassword failed: $e');
    }
    if (!mounted) return;
    setState(() => _hasSavedPwd = has);
  }

  Future<void> _forgetSavedPassword() async {
    try {
      await bind.mainForgetPassword(id: widget.peer.id);
    } catch (e) {
      debugPrint('mainForgetPassword failed: $e');
    }
    if (!mounted) return;
    setState(() => _hasSavedPwd = false);
  }

  String get _name {
    final p = widget.peer;
    if (p.alias.isNotEmpty) return p.alias;
    if (p.hostname.isNotEmpty) return p.hostname;
    return p.id;
  }

  IconData get _icon {
    final p = widget.peer.platform.toLowerCase();
    if (p.contains('windows')) return Icons.desktop_windows;
    if (p.contains('mac') || p.contains('osx')) return Icons.laptop_mac;
    if (p.contains('linux')) return Icons.computer;
    if (p.contains('android')) return Icons.smartphone;
    if (p.contains('ios')) return Icons.phone_iphone;
    return Icons.devices;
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
  void _connectMode(
      {bool file = false, bool cam = false, bool term = false, bool tunnel = false}) {
    connect(
      context,
      widget.peer.id,
      isFileTransfer: file,
      isViewCamera: cam,
      isTerminal: term,
      isTcpTunneling: tunnel,
      isRDP: false,
      loginMethod: 'password',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    final muted = textColor?.withOpacity(0.45) ?? Colors.grey;
    final online = widget.peer.online;
    final accent = MyTheme.accent;

    // uistyle: 状态不再单独占一行（原来是一枚独立胶囊），改成缀在设备名后面 ——
    // 离线用浅红，在线用绿，跟名字同一基线，扫一眼就是「谁 + 在不在」。
    final statusColor =
        online ? const Color(0xFF34C759) : const Color(0xFFE5736F);

    // uistyle: 照 UU 的一排四连 —— 图标与文字**左右**排列，项间一条细竖线，
    // 整条压到 40px。原来图标在上、文字在下，四列各自成块，比 UU 重得多。
    Widget shortcut(IconData icon, String label, VoidCallback? onTap,
        {bool divider = true}) {
      final enabled = onTap != null;
      final faint = muted.withOpacity(enabled ? 1 : 0.45);
      return Expanded(
        child: Row(
          children: [
            Expanded(
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  onTap: onTap,
                  hoverColor: (textColor ?? Colors.black).withOpacity(0.04),
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 15, color: enabled ? accent : faint),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: enabled ? textColor : faint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (divider)
              Container(
                width: 1,
                height: 13,
                color: (textColor ?? Colors.black).withOpacity(0.10),
              ),
          ],
        ),
      );
    }

    // uistyle: 左右留白从 24/20 收到 20/18 —— 窄窗（620 宽时右栏 427）下
    // 四连与密码行本来够用，留白收一档能让它们更从容，宽窗观感几乎不变。
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶行：只剩右上「更多」菜单（状态胶囊已并入设备名）
          Align(
            alignment: Alignment.centerRight,
            child: PopupMenuButton<String>(
                tooltip: '更多',
                padding: EdgeInsets.zero,
                icon: Icon(Icons.more_horiz, size: 18, color: muted),
                onSelected: (v) {
                  if (v == 'copy') {
                    Clipboard.setData(ClipboardData(text: widget.peer.id));
                    showToast('已复制设备 ID');
                  }
                  if (v == 'forget') _forgetSavedPassword();
                  if (v == 'close') stateGlobal.selectedPeer.value = null;
                },
                itemBuilder: (_) => [
                  // uistyle: 设备 ID 是手动转告/粘贴的高频字段，给一个顺手入口
                  const PopupMenuItem(
                      value: 'copy', child: Text('复制设备 ID')),
                  if (_hasSavedPwd)
                    const PopupMenuItem(
                        value: 'forget', child: Text('清除已保存密码')),
                  const PopupMenuItem(value: 'close', child: Text('关闭详情')),
                ],
              ),
          ),
          const SizedBox(height: 2),
          // 设备名 + 状态（同一行，状态缀在名字后面）
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: textColor),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                online ? '在线' : '离线',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.0,
                  color: statusColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 预览区：按对端平台画一张「虚拟桌面」（壁纸 + 窗口 + 任务栏/菜单栏），
          // 右上角压一枚「示意」角标，不谎称是真截图 —— Rust 侧没有把远端画面
          // 回传 UI 的接口。在线时中央叠「进入桌面」，离线时整幅转灰并给说明。
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _VirtualDesktop(
                      platform: widget.peer.platform, online: online),
                  // 离线：整幅压暗，保证中央说明可读
                  if (!online)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(color: Color(0x4D000000)),
                      ),
                    ),
                  if (online)
                    Center(
                      child: SizedBox(
                        height: 38,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF1B1D21),
                            elevation: 0,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 26),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9)),
                          ),
                          onPressed: _connectDesktop,
                          child: const Text('进入桌面',
                              style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500)),
                        ),
                      ),
                    )
                  else
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_icon,
                              size: 34,
                              color: Colors.white.withOpacity(0.6)),
                          const SizedBox(height: 8),
                          Text(
                            '设备离线，无法发起连接',
                            style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withOpacity(0.75)),
                          ),
                        ],
                      ),
                    ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.28),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '示意画面',
                        style: TextStyle(
                            fontSize: 10.5,
                            color: Colors.white.withOpacity(0.72)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // 四连快捷（照 UU 的一排四个，均分；图标与文字横排，项间细竖线）
          SizedBox(
            height: 40,
            child: Row(
              children: [
                shortcut(Icons.folder_outlined, '文件传输',
                    online ? () => _connectMode(file: true) : null),
                shortcut(Icons.code, '终端',
                    online ? () => _connectMode(term: true) : null),
                shortcut(Icons.settings_ethernet, '端口映射',
                    online ? () => _connectMode(tunnel: true) : null),
                shortcut(Icons.videocam_outlined, '摄像头',
                    online ? () => _connectMode(cam: true) : null,
                    divider: false),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.bolt, size: 13, color: muted),
              const SizedBox(width: 4),
              // uistyle: 只表达部署策略（不走中继），不冒充实测链路类型
              Text('直连 · 不经中继',
                  style: TextStyle(fontSize: 12.5, color: muted)),
            ],
          ),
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
// main window right pane

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common/widgets/connection_page_title.dart';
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
      // uistyle: 左栏选中设备后，右侧换成设备详情（照 UU 的「选中即详情」）
      final selected = stateGlobal.selectedPeer.value;
      if (selected != null) {
        return _DeviceDetailPane(key: ValueKey(selected.id), peer: selected);
      }
      return Column(
      children: [
        Expanded(
            child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: _buildRemoteIDTextField(context),
                ),
              ),
            ),
            SizedBox(height: 12),
            Divider().paddingOnly(right: 12),
            Expanded(child: PeerTabPage()),
          ],
        ).paddingOnly(left: 12.0)),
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
    var w = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.07),
                blurRadius: 20,
                offset: const Offset(0, 4)),
          ]),
      child: Ink(
        child: Column(
          children: [
            getConnectionPageTitle(context, false).marginOnly(bottom: 15),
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
                          style: const TextStyle(
                            fontFamily: 'WorkSans',
                            fontSize: 21,
                            height: 1.3,
                          ),
                          maxLines: 1,
                          cursorColor:
                              Theme.of(context).textTheme.titleLarge?.color,
                          decoration: InputDecoration(
                              filled: false,
                              counterText: '',
                              hintText: _idInputFocused.value
                                  ? null
                                  : translate('Enter Remote ID'),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11)),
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
              padding: const EdgeInsets.only(top: 13.0),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                SizedBox(
                  height: 40.0,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      onConnect();
                    },
                    child: Text(translate("Connect")),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 40.0,
                  width: 40.0,
                  decoration: BoxDecoration(
                    border: Border.all(color: Theme.of(context).dividerColor),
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
  // uistyle: 内部使用，界面始终处于「已登录」形态 —— 身份由账号体系带过去，
  // 右栏不再摆「验证密码」输入框（等价于 UU 登录态下的样子）。
  // 这里只保留「这台设备存没存过密码」的判断，供「更多」菜单里的清除入口使用；
  // 发起连接时 password 传 null，Rust 会直接用配置里存着的那个。
  bool _hasSavedPwd = false;

  @override
  void initState() {
    super.initState();
    _loadSavedPassword();
  }

  Future<void> _loadSavedPassword() async {
    var has = false;
    try {
      has = await bind.mainPeerHasPassword(id: widget.peer.id);
    } catch (e) {
      debugPrint('mainPeerHasPassword failed: $e');
    }
    if (!mounted) return;
    setState(() => _hasSavedPwd = has);
  }

  Future<void> _forgetSavedPassword() async {
    try {
      await bind.mainForgetPassword(id: widget.peer.id);
    } catch (e) {
      debugPrint('mainForgetPassword failed: $e');
    }
    if (!mounted) return;
    setState(() => _hasSavedPwd = false);
  }

  String get _name {
    final p = widget.peer;
    if (p.alias.isNotEmpty) return p.alias;
    if (p.hostname.isNotEmpty) return p.hostname;
    return p.id;
  }

  IconData get _icon {
    final p = widget.peer.platform.toLowerCase();
    if (p.contains('windows')) return Icons.desktop_windows;
    if (p.contains('mac') || p.contains('osx')) return Icons.laptop_mac;
    if (p.contains('linux')) return Icons.computer;
    if (p.contains('android')) return Icons.smartphone;
    if (p.contains('ios')) return Icons.phone_iphone;
    return Icons.devices;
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
  void _connectMode(
      {bool file = false, bool cam = false, bool term = false, bool tunnel = false}) {
    connect(
      context,
      widget.peer.id,
      isFileTransfer: file,
      isViewCamera: cam,
      isTerminal: term,
      isTcpTunneling: tunnel,
      isRDP: false,
      loginMethod: 'password',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    final muted = textColor?.withOpacity(0.45) ?? Colors.grey;
    final online = widget.peer.online;
    final accent = MyTheme.accent;

    // uistyle: 状态不再单独占一行（原来是一枚独立胶囊），改成缀在设备名后面 ——
    // 离线用浅红，在线用绿，跟名字同一基线，扫一眼就是「谁 + 在不在」。
    final statusColor =
        online ? const Color(0xFF34C759) : const Color(0xFFE5736F);

    // uistyle: 照 UU 的一排四连 —— 图标与文字**左右**排列，项间一条细竖线，
    // 整条压到 40px。原来图标在上、文字在下，四列各自成块，比 UU 重得多。
    Widget shortcut(IconData icon, String label, VoidCallback? onTap,
        {bool divider = true}) {
      final enabled = onTap != null;
      final faint = muted.withOpacity(enabled ? 1 : 0.45);
      return Expanded(
        child: Row(
          children: [
            Expanded(
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  onTap: onTap,
                  hoverColor: (textColor ?? Colors.black).withOpacity(0.04),
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 15, color: enabled ? accent : faint),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: enabled ? textColor : faint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (divider)
              Container(
                width: 1,
                height: 13,
                color: (textColor ?? Colors.black).withOpacity(0.10),
              ),
          ],
        ),
      );
    }

    // uistyle: 左右留白从 24/20 收到 20/18 —— 窄窗（620 宽时右栏 427）下
    // 四连与密码行本来够用，留白收一档能让它们更从容，宽窗观感几乎不变。
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶行：只剩右上「更多」菜单（状态胶囊已并入设备名）
          Align(
            alignment: Alignment.centerRight,
            child: PopupMenuButton<String>(
                tooltip: '更多',
                padding: EdgeInsets.zero,
                icon: Icon(Icons.more_horiz, size: 18, color: muted),
                onSelected: (v) {
                  if (v == 'copy') {
                    Clipboard.setData(ClipboardData(text: widget.peer.id));
                    showToast('已复制设备 ID');
                  }
                  if (v == 'forget') _forgetSavedPassword();
                  if (v == 'close') stateGlobal.selectedPeer.value = null;
                },
                itemBuilder: (_) => [
                  // uistyle: 设备 ID 是手动转告/粘贴的高频字段，给一个顺手入口
                  const PopupMenuItem(
                      value: 'copy', child: Text('复制设备 ID')),
                  if (_hasSavedPwd)
                    const PopupMenuItem(
                        value: 'forget', child: Text('清除已保存密码')),
                  const PopupMenuItem(value: 'close', child: Text('关闭详情')),
                ],
              ),
          ),
          const SizedBox(height: 2),
          // 设备名 + 状态（同一行，状态缀在名字后面）
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: textColor),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                online ? '在线' : '离线',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.0,
                  color: statusColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 预览区：按对端平台画一张「虚拟桌面」（壁纸 + 窗口 + 任务栏/菜单栏），
          // 右上角压一枚「示意」角标，不谎称是真截图 —— Rust 侧没有把远端画面
          // 回传 UI 的接口。在线时中央叠「进入桌面」，离线时整幅转灰并给说明。
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _VirtualDesktop(
                      platform: widget.peer.platform, online: online),
                  // 离线：整幅压暗，保证中央说明可读
                  if (!online)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(color: Color(0x4D000000)),
                      ),
                    ),
                  if (online)
                    Center(
                      child: SizedBox(
                        height: 38,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF1B1D21),
                            elevation: 0,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 26),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9)),
                          ),
                          onPressed: _connectDesktop,
                          child: const Text('进入桌面',
                              style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500)),
                        ),
                      ),
                    )
                  else
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_icon,
                              size: 34,
                              color: Colors.white.withOpacity(0.6)),
                          const SizedBox(height: 8),
                          Text(
                            '设备离线，无法发起连接',
                            style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withOpacity(0.75)),
                          ),
                        ],
                      ),
                    ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.28),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '示意画面',
                        style: TextStyle(
                            fontSize: 10.5,
                            color: Colors.white.withOpacity(0.72)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // 四连快捷（照 UU 的一排四个，均分；图标与文字横排，项间细竖线）
          SizedBox(
            height: 40,
            child: Row(
              children: [
                shortcut(Icons.folder_outlined, '文件传输',
                    online ? () => _connectMode(file: true) : null),
                shortcut(Icons.code, '终端',
                    online ? () => _connectMode(term: true) : null),
                shortcut(Icons.settings_ethernet, '端口映射',
                    online ? () => _connectMode(tunnel: true) : null),
                shortcut(Icons.videocam_outlined, '摄像头',
                    online ? () => _connectMode(cam: true) : null,
                    divider: false),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.bolt, size: 13, color: muted),
              const SizedBox(width: 4),
              // uistyle: 只表达部署策略（不走中继），不冒充实测链路类型
              Text('直连 · 不经中继',
                  style: TextStyle(fontSize: 12.5, color: muted)),
            ],
          ),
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
