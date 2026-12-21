import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/uu_settings_dialog.dart';

class WebSettingsPage extends StatelessWidget {
  const WebSettingsPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return _buildDesktopButton(context);
  }

  Widget _buildDesktopButton(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.more_vert),
      onPressed: () => showUUSettingsDialog(context),
    );
  }
}
