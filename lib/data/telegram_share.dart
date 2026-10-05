import 'package:url_launcher/url_launcher.dart';

/// Opens the same Telegram share sheet the Mini App opens.
///
/// The Worker returns `shareUrl` / `startLink` as
/// `https://t.me/<bot>/Vectorlab?startapp=...`. This launches that URL in
/// the Telegram app. The Flutter app does not mint its own links, and the
/// recipient opens the Mini App.
const miniAppBotUsername = 'VectorLabEthiopiaBot';
const miniAppSlug = 'Vectorlab';

String miniAppStartLink(String startParam) {
  return 'https://t.me/$miniAppBotUsername/$miniAppSlug?startapp=$startParam';
}

String telegramShareSheetUrl(String startLink, String text) {
  return 'https://t.me/share/url?url=${Uri.encodeComponent(startLink)}&text=${Uri.encodeComponent(text)}';
}

bool _isTelegramHttp(Uri uri) {
  if (uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 't.me' || host == 'telegram.me';
}

/// Launch a Worker-built `t.me` URL in the Telegram app.
Future<void> openTelegramUrl(String raw) async {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !_isTelegramHttp(uri)) {
    throw StateError('Share link must be a https://t.me URL from the Worker');
  }
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) {
    throw StateError('Could not open Telegram');
  }
}

/// Prefer the Worker's `shareUrl`, then its `startLink` inside the same
/// `t.me/share/url` sheet the Mini App uses when the photo card is unavailable.
Future<void> openWorkerTelegramShare(
  Map<String, dynamic> card, {
  String fallbackText = '',
}) async {
  final shareUrl = card['shareUrl']?.toString().trim() ?? '';
  if (shareUrl.isNotEmpty) {
    await openTelegramUrl(shareUrl);
    return;
  }
  final startLink = card['startLink']?.toString().trim() ?? '';
  if (startLink.isNotEmpty) {
    await openTelegramUrl(telegramShareSheetUrl(startLink, fallbackText));
    return;
  }
  throw StateError('Invite card was not prepared');
}
