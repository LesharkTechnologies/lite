import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Android `FLAG_SECURE` bridge. On iOS the app-switcher snapshot is covered by
/// [PrivacyShield]; iOS does not allow blocking screenshots globally.
abstract final class SecureScreenChannel {
  static const MethodChannel _channel = MethodChannel(
    'ke.co.ispilo.lite/security',
  );

  static Future<void> setEnabled(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSecureScreen', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Running in a test or a platform without the native handler.
    } on PlatformException {
      // Never crash a screen because screenshot protection is unavailable.
    }
  }
}

/// Wraps a sensitive screen (OTP, KYC, payment, receipt, dispute evidence).
class SecureScreen extends StatefulWidget {
  const SecureScreen({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<SecureScreen> createState() => _SecureScreenState();
}

class _SecureScreenState extends State<SecureScreen> {
  @override
  void initState() {
    super.initState();
    SecureScreenChannel.setEnabled(widget.enabled);
  }

  @override
  void didUpdateWidget(SecureScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      SecureScreenChannel.setEnabled(widget.enabled);
    }
  }

  @override
  void dispose() {
    SecureScreenChannel.setEnabled(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
