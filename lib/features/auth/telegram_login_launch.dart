import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_custom_tabs/flutter_custom_tabs.dart' as tabs;
import 'package:url_launcher/url_launcher.dart' as url_launcher;

import '../../core/config/api_config.dart';
import '../../core/theme/vl_colors.dart';

/// Opens the hosted Telegram Login Widget in a warmed Custom Tab so an
/// existing Mini App account comes back through `vectorlab://auth-callback`
/// without a full browser cold start.
class TelegramLoginLauncher {
  tabs.CustomTabsSession? _session;
  Future<void>? _prepareInFlight;
  bool _openingFresh = false;

  Uri get loginUri => Uri.parse(ApiConfig.telegramLoginUrl());

  /// Start the browser process and prefetch the login page before the tap.
  void prepare() {
    _prepareInFlight ??= _prepare();
  }

  Future<void> _prepare() async {
    if (kIsWeb) return;
    try {
      _session = await tabs.warmupCustomTabs(
        options: const tabs.CustomTabsSessionOptions(
          prefersDefaultBrowser: true,
        ),
      );
      await tabs.mayLaunchUrl(loginUri, customTabsSession: _session);
    } catch (e) {
      debugPrint('[VL] telegram tab warmup: $e');
    }
  }

  Future<void> open() async {
    prepare();
    // The warmup started when the login screen appeared. Use it when it is
    // already done, and never hold the tap if the browser is still starting.
    final pending = _prepareInFlight;
    if (pending != null) {
      await Future.any<void>([
        pending,
        Future<void>.delayed(const Duration(milliseconds: 80)),
      ]);
    }

    final session = _session;
    final browser = session != null && (session.packageName ?? '').isNotEmpty
        ? tabs.CustomTabsBrowserConfiguration.session(session)
        : const tabs.CustomTabsBrowserConfiguration(
            prefersDefaultBrowser: true,
          );

    try {
      await tabs.launchUrl(
        loginUri,
        customTabsOptions: tabs.CustomTabsOptions(
          urlBarHidingEnabled: true,
          showTitle: false,
          shareState: tabs.CustomTabsShareState.off,
          instantAppsEnabled: false,
          bookmarksButtonEnabled: false,
          downloadButtonEnabled: false,
          animations: tabs.CustomTabsSystemAnimations.slideIn(),
          closeButton: tabs.CustomTabsCloseButton(
            icon: tabs.CustomTabsCloseButtonIcons.back,
          ),
          colorSchemes: tabs.CustomTabsColorSchemes.defaults(
            toolbarColor: VlColors.background,
            navigationBarColor: VlColors.background,
          ),
          browser: browser,
        ),
        safariVCOptions: const tabs.SafariViewControllerOptions(
          barCollapsingEnabled: true,
          dismissButtonStyle: tabs.SafariViewControllerDismissButtonStyle.close,
          preferredBarTintColor: VlColors.background,
          preferredControlTintColor: VlColors.text,
        ),
      );
    } catch (e) {
      debugPrint('[VL] custom tab failed, external browser: $e');
      final ok = await url_launcher.launchUrl(
        loginUri,
        mode: url_launcher.LaunchMode.externalApplication,
      );
      if (!ok) {
        throw Exception('Could not open Telegram login');
      }
    }
  }

  /// Phone-number login with a private cookie jar, so the browser cannot
  /// reuse the last Telegram account.
  Future<void> openFreshAccount() async {
    if (_openingFresh) return;
    _openingFresh = true;
    try {
      await close();
      const channel = MethodChannel('vectorlab/login');
      await channel.invokeMethod<void>('openFreshTelegram', {
        'url': ApiConfig.freshTelegramAuthUrl(),
      });
    } finally {
      Future<void>.delayed(const Duration(seconds: 2), () {
        _openingFresh = false;
      });
    }
  }

  Future<void> close() async {
    try {
      await tabs.closeCustomTabs();
    } catch (e) {
      debugPrint('[VL] close custom tabs: $e');
    }
  }
}

final telegramLoginLauncher = TelegramLoginLauncher();
