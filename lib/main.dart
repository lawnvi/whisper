import 'dart:ui' show PlatformDispatcher;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:whisper/helper/app_log.dart';
import 'dart:async';
import 'dart:io';

import 'package:whisper/audio/audio_group_coordinator.dart';
import 'package:whisper/audio/audio_media_session.dart';
import 'package:whisper/audio/audio_platform.dart';
import 'package:whisper/audio/virtual_microphone.dart';
import 'package:whisper/remote_input/remote_input_datagrams.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:sodium/sodium.dart';
import 'package:whisper/debug/automation_hooks.dart';
import 'package:whisper/remote_files/mount/remote_mounts.dart';
import 'package:whisper/share_links/share_debug_hooks.dart';
import 'package:whisper/share_links/share_link_store.dart';
import 'package:whisper/helper/device_form_factor.dart';
import 'package:whisper/helper/wake_on_lan.dart';
import 'package:whisper/helper/orientation_policy.dart';
import 'package:whisper/helper/connection_request_notifications.dart';
import 'package:whisper/helper/desktop_screenshot.dart';
import 'package:whisper/helper/folder_transfer_stager.dart';
import 'package:whisper/helper/folder_transfer_store.dart';
import 'package:whisper/helper/file.dart';
import 'package:whisper/helper/image_memory_budget.dart';
import 'package:whisper/helper/local.dart';
import 'package:whisper/helper/privacy_log.dart';
import 'package:whisper/helper/system_power.dart';
import 'package:whisper/helper/transfer_notifications.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/page/deviceList.dart';
import 'package:whisper/helper/desktop_startup.dart';
import 'package:whisper/page/remote_files/file_browse_prompt.dart';
import 'package:whisper/audio/audio_codec.dart';
import 'package:whisper/page/window_stream/flow_desktop_offers.dart';
import 'package:whisper/page/window_stream/phone_touch_alert.dart';
import 'package:whisper/window_stream/linux/gnome_shell_helper.dart';
import 'package:whisper/window_stream/window_stream_coordinator.dart';
import 'package:whisper/state/desktop_quick_send_inbox.dart';
import 'package:whisper/state/peer_aliases.dart';
import 'package:whisper/cast_receiver/cast_receiver_manager.dart';
import 'package:whisper/cast_receiver/cast_playback_window.dart';
import 'package:whisper/widget/cast_playback_host.dart';
import 'package:whisper/widget/island/island_host.dart';
import 'package:whisper/socket/aead_engine.dart';
import 'package:whisper/socket/auth_session_keys.dart';
import 'package:whisper/socket/device_identity.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:whisper/new_ui/capture/capture_flow.dart';
import 'package:whisper/new_ui/capture/capture_overlay.dart';
import 'package:whisper/new_ui/paste_island/paste_island_app.dart';
import 'package:whisper/new_ui/shell/shell_window_chrome.dart';
import 'package:whisper/new_ui/tray/tray_panel.dart';
import 'package:whisper/theme/app_theme.dart';
import 'package:whisper/theme/whisper_window.dart';
import 'package:whisper/theme/app_typography.dart';
import 'package:window_manager/window_manager.dart';

import 'helper/helper.dart';
import 'helper/notification.dart';
import 'helper/toast.dart';
import 'l10n/app_localizations.dart';

enum AppDiagnosticKind { desktopWindowTheme, windowsTypography }

/// Removes what folder transfers left behind that can no longer be
/// continued. Best-effort; whatever fails is tried again at the next start.
Future<void> _removeFolderTransferLeftovers() async {
  try {
    final database = LocalDatabase();
    await const FolderTransferStore().removeLeftovers(database);
    await removeAbandonedFolderStaging(database, await downloadDir());
  } catch (_) {
    // See above.
  }
}

/// The log someone sends when something is wrong (surfaces.md「诊断信息」): also
/// the errors nothing else caught, which otherwise are gone with the console.
void _recordWhatGoesWrong() {
  unawaited(
    getApplicationSupportDirectory().then(
      (support) => AppLog.shared.start(Directory(p.join(support.path, 'logs'))),
      onError: (Object _) {},
    ),
  );
  final flutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    AppLog.shared.recordError('flutter', details.exception, details.stack);
    flutterError?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.shared.recordError('uncaught', error, stack);
    return false;
  };
}

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AppTypography.initialize();
  } catch (error) {
    // A missing font should fall back to system fonts, not block startup.
    privacyLog.event(PrivacyEvent.localOperation, <PrivacyField, Object>{
      PrivacyField.kind: AppDiagnosticKind.windowsTypography,
      PrivacyField.state: LocalOperationState.failed,
      PrivacyField.errorType: privacyLog.errorType(error),
    });
  }
  if (arguments.length >= 3 &&
      arguments[0] == 'multi_window' &&
      (arguments[2] == 'cast_playback' || arguments[2] == 'video_playback')) {
    runApp(CastPlaybackWindowApp(localVideo: arguments[2] == 'video_playback'));
    return;
  }
  if (arguments.length >= 3 &&
      arguments[0] == 'multi_window' &&
      arguments[2] == trayPanelArgument) {
    WidgetsFlutterBinding.ensureInitialized();
    // A small window: it has no use for the main window's GPU budget.
    unawaited(applyImageMemoryBudget(background: true));
    runApp(const TrayPanelApp());
    return;
  }
  if (arguments.length >= 3 &&
      arguments[0] == 'multi_window' &&
      arguments[2] == pasteIslandArgument) {
    unawaited(applyImageMemoryBudget(background: true));
    runApp(const PasteIslandApp());
    return;
  }
  if (arguments.length >= 3 &&
      arguments[0] == 'multi_window' &&
      arguments[2] == captureOverlayArgument) {
    WidgetsFlutterBinding.ensureInitialized();
    unawaited(startCaptureOverlay());
    return;
  }
  _recordWhatGoesWrong();
  await applyImageMemoryBudget();
  GpuCacheTrimmer.start();
  // Which devices are tablets, for their icons from the first frame, and
  // what they are called here.
  unawaited(DeviceFormFactors.shared.load());
  unawaited(PeerAliases.shared.load());
  unawaited(WakeTargets.shared.load());
  final sodium = await SodiumInit.init();
  WhisperAead.installNativeAcceleration(sodium);
  AuthSessionKeys.installNativeAcceleration(sodium);
  DeviceIdentity.installNativeAcceleration(sodium);
  StreamingChecksum.installNativeSha256Acceleration();

  if (!isMobile()) {
    await DesktopQuickSendInbox.shared.initialize(initialArguments: arguments);
  }

  try {
    await const LegacyFolderTransferCleanup(
      activeTransferPathsProvider: recoverableFolderTransferPaths,
    ).cleanup();
  } catch (_) {
    // Staging cleanup is best-effort and must not prevent app startup.
  }
  // Off the startup path: a folder left half received can be large.
  unawaited(_removeFolderTransferLeftovers());

  // iOS uses the runner's phone/tablet orientation policies; iPad can multitask.
  // The window decides, once there is one: WhisperOrientation.

  if (!isMobile()) {
    unawaited(
      const DesktopStartupManager().refresh().catchError((Object _) {}),
    );
    // 必须加上这一行。
    await windowManager.ensureInitialized();
    var width = await LocalSetting().windowWidth();
    var height = await LocalSetting().windowHeight();
    final themeMode = await LocalSetting().themeMode();
    final brightness = _brightnessForThemeMode(themeMode);
    await _applyDesktopWindowTheme(themeMode);

    WindowOptions windowOptions = WhisperWindow.options(Size(width, height));
    unawaited(
      windowManager.waitUntilReadyToShow(windowOptions, () async {
        // WindowOptions applies native frame values after the first theme sync.
        await _applyDesktopWindowTheme(themeMode);
        await WhisperWindow.enableMaterial(brightness);
        if (Platform.isWindows) {
          await windowManager.setMinimizable(true);
        }
        // Started at login: stay in the tray until someone opens the window.
        if (arguments.contains(desktopStartupHiddenArgument)) {
          return;
        }
        await windowManager.show();
        await windowManager.focus();
      }),
    );
  }

  // 初始化通知帮助类
  NotificationHelper notificationHelper = NotificationHelper();
  await notificationHelper.initialize();
  await ConnectionRequestNotifier().initialize(notificationHelper.plugin);
  TransferNotificationBridge().attach();
  SystemPowerBridge().attach();
  AudioMediaSessionBridge().attach(
    coordinator: AudioGroupCoordinator.shared,
    platform: AudioPlatform.shared,
  );
  if (isDesktop()) {
    unawaited(CastReceiverManager.shared.initialize());
    // Keyboard and mouse beside their WebSocket, on weak Wi-Fi.
    unawaited(
      LocalSetting().port().then(
        (port) => RemoteInputDatagrams.open(mainPort: port),
        onError: (Object _) => RemoteInputDatagrams.open(),
      ),
    );
    // Windows sent here from another device open in windows of their own.
    DesktopOfferOpener.shared.start();
    // Streamed windows' sound is decoded in the stream isolate, which opens
    // the copy of libopus this unpacks.
    unawaited(OpusAudioCodec.warmUp().catchError((Object _) {}));
    // Another device's files left mounted by a run that quit abruptly.
    unawaited(RemoteMounts.shared.cleanUpStale());
    unawaited(RemoteMounts.shared.load());
    // Another device's microphone has somewhere to go (Linux makes it).
    unawaited(VirtualMicrophone.shared.restore());
  }
  // Share links outlive restarts: the file server comes back with them.
  if (shareLinksSupported()) {
    unawaited(ShareLinkStore.shared.initialize());
  }
  if (Platform.isLinux) {
    // Keeps the GNOME helper's allowed-exe pointing at this executable (an
    // AppImage mounts somewhere new each time); nothing if not installed.
    unawaited(GnomeShellHelperController.shared.refresh());
  }
  // Debug builds only (not profile or release): they drive the app from a
  // test machine without the UI.
  if (kDebugMode) {
    registerAutomationHooks();
    registerShareDebugHooks();
  }
  runApp(MyApp());
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => WhisperOrientation.sync(),
  );
}

Brightness _brightnessForThemeMode(ThemeMode mode) {
  switch (mode) {
    case ThemeMode.dark:
      return Brightness.dark;
    case ThemeMode.light:
      return Brightness.light;
    case ThemeMode.system:
      return WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }
}

Future<void> _applyDesktopWindowTheme(ThemeMode mode) async {
  if (isMobile()) {
    return;
  }

  final brightness = _brightnessForThemeMode(mode);
  await WhisperWindow.applyBrightness(brightness);
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();

  static void setLocale(BuildContext context, Locale newLocale) {
    _MyAppState? state = context.findAncestorStateOfType<_MyAppState>();
    state?.setLocale(newLocale);
  }

  static void setTheme(BuildContext context, ThemeMode mode) {
    _MyAppState? state = context.findAncestorStateOfType<_MyAppState>();
    state?.setTheme(mode);
  }
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  Locale? _locale;
  ThemeMode _themeMode = ThemeMode.light;
  bool _imagesInBackground = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadThemeMode();
    _loadLocale();
    if (isDesktop()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final screenshot = DesktopScreenshotController.shared;
        screenshot.onMarkUp = markUpScreenshot;
        screenshot.onPrepare = prepareScreenshotOverlay;
        screenshot.onPicture = loadScreenshotOverlay;
        screenshot.onAbandon = abandonScreenshotOverlay;
        screenshot.onNotice = (notice) {
          final context = appNavigatorKey.currentContext;
          if (context == null) return;
          final l10n = AppLocalizations.of(context)!;
          final (message, tone) = switch (notice) {
            ScreenshotNotice.copied => (
              l10n.screenshotCopied,
              AppToastTone.success,
            ),
            ScreenshotNotice.permissionDenied => (
              l10n.screenshotPermissionDenied,
              AppToastTone.warning,
            ),
            ScreenshotNotice.unavailable => (
              l10n.screenshotUnavailable,
              AppToastTone.error,
            ),
            ScreenshotNotice.failed => (
              l10n.screenshotFailed,
              AppToastTone.error,
            ),
          };
          showAppToast(message, tone: tone);
        };
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (isDesktop()) unawaited(DesktopScreenshotController.shared.shutdown());
    super.dispose();
  }

  /// A fold or an unfold is a new window: rotation is decided again.
  @override
  void didChangeMetrics() => WhisperOrientation.sync();

  @override
  void didChangePlatformBrightness() {
    if (_themeMode == ThemeMode.system) {
      unawaited(_applyDesktopWindowTheme(_themeMode));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final background =
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    if (_imagesInBackground == background) {
      return;
    }
    _imagesInBackground = background;
    unawaited(applyImageMemoryBudget(background: background));
  }

  Future<void> _loadThemeMode() async {
    final mode = await LocalSetting().themeMode();
    if (!mounted) {
      return;
    }
    setState(() {
      _themeMode = mode;
    });
    unawaited(_applyDesktopWindowTheme(mode));
  }

  Future<void> _loadLocale() async {
    final languageCode = await LocalSetting().localization();
    const supportedLanguageCodes = {'en', 'zh', 'es'};
    final nextLocale = supportedLanguageCodes.contains(languageCode)
        ? Locale(languageCode)
        : null;
    if (!mounted) {
      return;
    }
    setState(() {
      _locale = nextLocale;
    });
  }

  void setLocale(Locale locale) {
    setState(() {
      _locale = locale;
    });
  }

  void setTheme(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });
    unawaited(_applyDesktopWindowTheme(mode));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Whisper',
      navigatorKey: appNavigatorKey,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: _themeMode,
      // The right edge is what is being judged, not covered up.
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: _locale,
      builder: (context, child) {
        if (isDesktop()) {
          final l10n = AppLocalizations.of(context)!;
          // Keep native capture chrome in sync when locale or theme changes.
          unawaited(
            DesktopScreenshotController.shared.initialize(
              l10n.screenshotCapture,
              captureLabels: {
                'hint': l10n.screenshotSelectionHint,
                'adjustHint': l10n.screenshotAdjustHint,
                'confirm': l10n.screenshotConfirm,
                'cancel': l10n.cancel,
                'appearance': Theme.of(context).brightness.name,
              },
            ),
          );
        }
        // Windows opened from anywhere (not only the Flow page) carry
        // their overlay texts in the app's language.
        final strings = AppLocalizations.of(context);
        if (strings != null) {
          WindowStreamCoordinator.shared.updateStrings(strings);
        }
        final content = child ?? const SizedBox.shrink();
        final shell = FileBrowsePromptHost(child: content);
        if (isDesktop()) {
          final desktop = CastPlaybackHost(
            child: PhoneTouchAlertHost(child: shell),
          );
          return ShellWindowChrome(child: desktop);
        }
        return IslandHost(navigatorKey: appNavigatorKey, child: shell);
      },
      home: const DeviceListScreen(),
    );
  }
}
