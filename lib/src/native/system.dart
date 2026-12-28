// What React Native's `Linking` gives its SDK, through the package's own
// native side: the app's settings page (the camera was refused), Android's
// NFC settings (NFC is off) and an https link (an organisation's privacy
// policy). Each answers whether a screen opened, and false off Android and
// iOS.
import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

/// Opens the phone's screens the flow sends the person to.
abstract interface class SystemLinks {
  /// The app's page in the phone's settings.
  Future<bool> openAppSettings();

  /// Android's NFC settings (the general settings when they are not there);
  /// false on iOS, which has no NFC switch.
  Future<bool> openNfcSettings();

  /// An https link in the browser; anything else is refused.
  Future<bool> openUrl(String url);
}

/// The package's native side.
final class ChannelSystemLinks implements SystemLinks {
  /// The package's native side.
  const ChannelSystemLinks();

  /// The native side's calls.
  @visibleForTesting
  static const MethodChannel channel =
      MethodChannel('com.verifner.flutter/system');

  Future<bool> _call(String method, [Map<String, Object?>? args]) async {
    try {
      return await channel.invokeMethod<bool>(method, args) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openAppSettings() => _call('openAppSettings');

  @override
  Future<bool> openNfcSettings() => _call('openNfcSettings');

  @override
  Future<bool> openUrl(String url) async {
    if (!isHttps(url)) return false;
    return _call('openUrl', {'url': url});
  }
}

/// Only an https link is opened: the URL comes from the network, and
/// another scheme could open another app.
bool isHttps(String url) {
  final u = Uri.tryParse(url.trim());
  return u != null && u.scheme == 'https' && u.host.isNotEmpty;
}
