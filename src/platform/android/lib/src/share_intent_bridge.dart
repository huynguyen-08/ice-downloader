import 'package:flutter/services.dart';

/// Receives URLs shared to FaltCalt Downloader via Android `ACTION_SEND`.
class ShareIntentBridge {
  const ShareIntentBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel = methodChannel ??
            const MethodChannel('com.faltcalt.downloader/engine'),
        _eventChannel = eventChannel ??
            const EventChannel('com.faltcalt.downloader/share_intent');

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  Future<String?> consumeInitialSharedText() async {
    try {
      return await _methodChannel.invokeMethod<String>('getInitialSharedText');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Stream<String> sharedTextStream() {
    return _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is String && event.trim().isNotEmpty)
        .cast<String>();
  }
}
