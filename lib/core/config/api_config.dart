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

  /// When true (or when Worker returns 401), Study can load local demo packs
  /// so quiz UI can be developed without Telegram auth.
  static const bool allowDemoPacks = bool.fromEnvironment(
    'ALLOW_DEMO_PACKS',
    defaultValue: true,
  );
  /// Hosted Telegram Login Widget page (Custom Tabs / in-app browser).
  static String telegramLoginUrl({
    String redirect = 'vectorlab://auth-callback',
  }) {
    final base = apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    final q = Uri.encodeQueryComponent(redirect);
    return '$base/auth/telegram-login?redirect=$q';
  }
}
