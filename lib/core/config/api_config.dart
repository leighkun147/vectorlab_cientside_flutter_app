/// Backend endpoints — same gateways as the TMA client env (Cloudflare primary).
abstract final class ApiConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue:
        'https://vectorlab-backend-cloudflare.vectorlabs-dev.workers.dev',
  );

  static const String uiConfigCdnUrl = String.fromEnvironment(
    'UI_CONFIG_CDN_URL',
    defaultValue: 'https://cdn.vectorlab.com/ui-config-jsons',
  );

  static const String workerUrl = String.fromEnvironment(
    'WORKER_URL',
    defaultValue: 'https://vectorlabs-orchestrator.vectorlabs-dev.workers.dev',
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
    final base = apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    final q = Uri.encodeQueryComponent(redirect);
    return '$base/auth/telegram-login?redirect=$q';
  }
}
