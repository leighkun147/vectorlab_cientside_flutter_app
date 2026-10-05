/// Backend endpoints — same gateways as the TMA, on vectorlabs.stream.
/// `/api/*` is the backend Worker. `/orchestrator/*` is the pack Worker.
abstract final class ApiConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://vectorlabs.stream',
  );

  static const String uiConfigCdnUrl = String.fromEnvironment(
    'UI_CONFIG_CDN_URL',
    defaultValue: 'https://cdn.vectorlab.com/ui-config-jsons',
  );

  static const String workerUrl = String.fromEnvironment(
    'WORKER_URL',
    defaultValue: 'https://vectorlabs.stream/orchestrator',
  );

  /// OpenSSL AES salt for encrypted academic packs (TMA `VITE_ACADEMIC_PACK_SALT`).
  static const String academicPackSalt = String.fromEnvironment(
    'ACADEMIC_PACK_SALT',
    defaultValue: '_vl_master_salt_2026',
  );

  /// When true (or when Worker returns 401), Study can load local demo packs
  /// so quiz UI can be developed without Telegram auth.
  static const bool allowDemoPacks = bool.fromEnvironment(
    'ALLOW_DEMO_PACKS',
    defaultValue: true,
  );

  /// Google Play tester password length. The value itself lives in D1
  /// (`play_tester_access`) and is set from the admin console.
  static const int playTesterPasswordLength = 8;

  /// Hosted Telegram Login Widget. BotFather's linked domain is this
  /// workers.dev host. vectorlabs.stream makes the widget say
  /// "Bot domain invalid".
  static const String telegramLoginBaseUrl = String.fromEnvironment(
    'TELEGRAM_LOGIN_URL',
    defaultValue:
        'https://vectorlab-backend-cloudflare.vectorlabs-dev.workers.dev',
  );

  /// Hosted Telegram Login Widget page (Custom Tabs / in-app browser).
  /// Public Play policy pages on the same Worker as the API.
  static String get privacyPolicyUrl {
    final base = apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    return '$base/privacy';
  }

  static String get accountDeletionUrl {
    final base = apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    return '$base/privacy/delete-account';
  }

  static String telegramLoginUrl({
    String redirect = 'vectorlab://auth-callback',
  }) {
    final base = telegramLoginBaseUrl.replaceAll(RegExp(r'/$'), '');
    final q = Uri.encodeQueryComponent(redirect);
    return '$base/auth/telegram-login?redirect=$q';
  }

  /// Telegram phone login for an account other than the one Chrome remembers.
  /// The origin is the public site, which is the name Telegram shows.
  static String freshTelegramAuthUrl() {
    final origin = telegramLoginBaseUrl.replaceAll(RegExp(r'/$'), '');
    return Uri.https('oauth.telegram.org', '/auth', {
      'bot_id': '8890029116',
      'origin': origin,
      'embed': '1',
      'request_access': 'write',
      'return_to': telegramLoginUrl(),
    }).toString();
  }
}
