import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('zh'),
  ];

  /// No description provided for @mobileControlSpace.
  ///
  /// In zh, this message translates to:
  /// **'空格'**
  String get mobileControlSpace;

  /// No description provided for @mobileControlEnter.
  ///
  /// In zh, this message translates to:
  /// **'回车'**
  String get mobileControlEnter;

  /// No description provided for @mobileControlSymbols.
  ///
  /// In zh, this message translates to:
  /// **'数字与符号'**
  String get mobileControlSymbols;

  /// No description provided for @mobileControlMoreSymbols.
  ///
  /// In zh, this message translates to:
  /// **'更多符号'**
  String get mobileControlMoreSymbols;

  /// No description provided for @mobileControlDirectKeys.
  ///
  /// In zh, this message translates to:
  /// **'直接按键'**
  String get mobileControlDirectKeys;

  /// No description provided for @mobileControlReturnKeys.
  ///
  /// In zh, this message translates to:
  /// **'返回直接按键'**
  String get mobileControlReturnKeys;

  /// No description provided for @mobileControlDraftHint.
  ///
  /// In zh, this message translates to:
  /// **'中文、表情或一段文字…'**
  String get mobileControlDraftHint;

  /// No description provided for @mobileControlScrollShort.
  ///
  /// In zh, this message translates to:
  /// **'滚动'**
  String get mobileControlScrollShort;

  /// No description provided for @mobileControlLeftShort.
  ///
  /// In zh, this message translates to:
  /// **'左键'**
  String get mobileControlLeftShort;

  /// No description provided for @mobileControlRightShort.
  ///
  /// In zh, this message translates to:
  /// **'右键'**
  String get mobileControlRightShort;

  /// No description provided for @mobileControlPermission.
  ///
  /// In zh, this message translates to:
  /// **'请在 Mac 的“系统设置 → 隐私与安全性 → 辅助功能”中允许 Whisper，然后重新开始。'**
  String get mobileControlPermission;

  /// No description provided for @mobileControlTitle.
  ///
  /// In zh, this message translates to:
  /// **'控制电脑'**
  String get mobileControlTitle;

  /// No description provided for @mobileControlStart.
  ///
  /// In zh, this message translates to:
  /// **'开始控制'**
  String get mobileControlStart;

  /// No description provided for @mobileControlStop.
  ///
  /// In zh, this message translates to:
  /// **'停止控制'**
  String get mobileControlStop;

  /// No description provided for @mobileControlReady.
  ///
  /// In zh, this message translates to:
  /// **'已就绪'**
  String get mobileControlReady;

  /// No description provided for @mobileControlActive.
  ///
  /// In zh, this message translates to:
  /// **'正在控制'**
  String get mobileControlActive;

  /// No description provided for @remoteInputPeerControlling.
  ///
  /// In zh, this message translates to:
  /// **'正在控制本机'**
  String get remoteInputPeerControlling;

  /// No description provided for @remoteInputPeerReceiving.
  ///
  /// In zh, this message translates to:
  /// **'正在控制本机'**
  String get remoteInputPeerReceiving;

  /// No description provided for @remoteInputPeerReady.
  ///
  /// In zh, this message translates to:
  /// **'已就绪，等待切入'**
  String get remoteInputPeerReady;

  /// No description provided for @mobileControlPreparing.
  ///
  /// In zh, this message translates to:
  /// **'正在连接控制'**
  String get mobileControlPreparing;

  /// No description provided for @mobileControlAir.
  ///
  /// In zh, this message translates to:
  /// **'体感鼠标'**
  String get mobileControlAir;

  /// No description provided for @mobileControlTouchpad.
  ///
  /// In zh, this message translates to:
  /// **'触控板'**
  String get mobileControlTouchpad;

  /// No description provided for @mobileControlTouchHint.
  ///
  /// In zh, this message translates to:
  /// **'单指移动 · 轻点左击\n双指轻点右击 · 双指滑动滚动'**
  String get mobileControlTouchHint;

  /// No description provided for @mobileControlHoldScroll.
  ///
  /// In zh, this message translates to:
  /// **'按住转腕滚动'**
  String get mobileControlHoldScroll;

  /// No description provided for @mobileControlScroll.
  ///
  /// In zh, this message translates to:
  /// **'滑动滚动'**
  String get mobileControlScroll;

  /// No description provided for @mobileControlLeft.
  ///
  /// In zh, this message translates to:
  /// **'左键'**
  String get mobileControlLeft;

  /// No description provided for @mobileControlRight.
  ///
  /// In zh, this message translates to:
  /// **'右键'**
  String get mobileControlRight;

  /// No description provided for @mobileControlText.
  ///
  /// In zh, this message translates to:
  /// **'文字输入'**
  String get mobileControlText;

  /// No description provided for @mobileControlMainKeys.
  ///
  /// In zh, this message translates to:
  /// **'主键盘'**
  String get mobileControlMainKeys;

  /// No description provided for @mobileControlFunctionKeys.
  ///
  /// In zh, this message translates to:
  /// **'功能与导航键'**
  String get mobileControlFunctionKeys;

  /// No description provided for @mobileControlSendText.
  ///
  /// In zh, this message translates to:
  /// **'发送文字'**
  String get mobileControlSendText;

  /// No description provided for @mobileControlTextHint.
  ///
  /// In zh, this message translates to:
  /// **'先在电脑选中输入框，再输入并发送文字。'**
  String get mobileControlTextHint;

  /// No description provided for @mobileControlTextTooLong.
  ///
  /// In zh, this message translates to:
  /// **'每次最多发送 4 KiB 文字。'**
  String get mobileControlTextTooLong;

  /// No description provided for @mobileControlTextUnconfirmed.
  ///
  /// In zh, this message translates to:
  /// **'未确认是否输入成功，草稿已保留'**
  String get mobileControlTextUnconfirmed;

  /// No description provided for @mobileControlTextSent.
  ///
  /// In zh, this message translates to:
  /// **'已发送到电脑'**
  String get mobileControlTextSent;

  /// No description provided for @mobileControlSensitivity.
  ///
  /// In zh, this message translates to:
  /// **'体感移动速度'**
  String get mobileControlSensitivity;

  /// No description provided for @mobileControlCalibrate.
  ///
  /// In zh, this message translates to:
  /// **'校准'**
  String get mobileControlCalibrate;

  /// No description provided for @mobileControlCalibrating.
  ///
  /// In zh, this message translates to:
  /// **'请保持手机静止片刻…'**
  String get mobileControlCalibrating;

  /// No description provided for @mobileControlCalibrationDone.
  ///
  /// In zh, this message translates to:
  /// **'校准完成'**
  String get mobileControlCalibrationDone;

  /// No description provided for @mobileControlReceiving.
  ///
  /// In zh, this message translates to:
  /// **'本机正由 {name} 控制'**
  String mobileControlReceiving(String name);

  /// No description provided for @mobileControlShortcutHint.
  ///
  /// In zh, this message translates to:
  /// **'点选修饰键，再点普通键组合发送；完成后自动解除。'**
  String get mobileControlShortcutHint;

  /// No description provided for @screenshotCapture.
  ///
  /// In zh, this message translates to:
  /// **'区域截图'**
  String get screenshotCapture;

  /// Tooltip of the screenshot button when its global shortcut is active; {shortcut} is the shortcut in the platform's own notation, such as ⌥⌘S, Ctrl+Alt+S or Win+Shift+S.
  ///
  /// In zh, this message translates to:
  /// **'截图（{shortcut}）'**
  String screenshotButtonTooltip(String shortcut);

  /// Tooltip of the screenshot button when no global shortcut is active.
  ///
  /// In zh, this message translates to:
  /// **'截图'**
  String get screenshotButtonTooltipPlain;

  /// No description provided for @screenshotSelectionHint.
  ///
  /// In zh, this message translates to:
  /// **'单击选择窗口 · 拖动框选区域 · Esc 取消'**
  String get screenshotSelectionHint;

  /// No description provided for @screenshotAdjustHint.
  ///
  /// In zh, this message translates to:
  /// **'拖动移动 · 拖边调整 · Enter 复制 · Esc 取消'**
  String get screenshotAdjustHint;

  /// No description provided for @screenshotConfirm.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get screenshotConfirm;

  /// No description provided for @screenshotMarkUp.
  ///
  /// In zh, this message translates to:
  /// **'标注'**
  String get screenshotMarkUp;

  /// No description provided for @captureRect.
  ///
  /// In zh, this message translates to:
  /// **'框'**
  String get captureRect;

  /// No description provided for @captureEllipse.
  ///
  /// In zh, this message translates to:
  /// **'圈'**
  String get captureEllipse;

  /// No description provided for @captureArrow.
  ///
  /// In zh, this message translates to:
  /// **'箭头'**
  String get captureArrow;

  /// No description provided for @capturePen.
  ///
  /// In zh, this message translates to:
  /// **'画笔'**
  String get capturePen;

  /// No description provided for @captureText.
  ///
  /// In zh, this message translates to:
  /// **'文字'**
  String get captureText;

  /// No description provided for @captureMosaic.
  ///
  /// In zh, this message translates to:
  /// **'马赛克'**
  String get captureMosaic;

  /// No description provided for @captureUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get captureUndo;

  /// No description provided for @captureRedo.
  ///
  /// In zh, this message translates to:
  /// **'重做'**
  String get captureRedo;

  /// No description provided for @captureSave.
  ///
  /// In zh, this message translates to:
  /// **'存为文件'**
  String get captureSave;

  /// No description provided for @messageCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get messageCopy;

  /// No description provided for @diagTitle.
  ///
  /// In zh, this message translates to:
  /// **'诊断信息'**
  String get diagTitle;

  /// No description provided for @diagDatabase.
  ///
  /// In zh, this message translates to:
  /// **'数据库'**
  String get diagDatabase;

  /// No description provided for @diagServer.
  ///
  /// In zh, this message translates to:
  /// **'连接服务'**
  String get diagServer;

  /// No description provided for @diagDiscovery.
  ///
  /// In zh, this message translates to:
  /// **'发现设备'**
  String get diagDiscovery;

  /// No description provided for @diagOk.
  ///
  /// In zh, this message translates to:
  /// **'正常'**
  String get diagOk;

  /// No description provided for @diagFailed.
  ///
  /// In zh, this message translates to:
  /// **'出错了'**
  String get diagFailed;

  /// No description provided for @healthTitle.
  ///
  /// In zh, this message translates to:
  /// **'Whisper 没有正常运行'**
  String get healthTitle;

  /// No description provided for @healthDatabase.
  ///
  /// In zh, this message translates to:
  /// **'本地数据库打不开，聊天记录和设备都用不了，也发现不了其他设备。'**
  String get healthDatabase;

  /// No description provided for @healthStartup.
  ///
  /// In zh, this message translates to:
  /// **'启动时出错了，发现不了其他设备，其他设备也连不上这台。'**
  String get healthStartup;

  /// No description provided for @healthServer.
  ///
  /// In zh, this message translates to:
  /// **'连接服务没有启动，其他设备连不上这台。'**
  String get healthServer;

  /// No description provided for @healthDiscovery.
  ///
  /// In zh, this message translates to:
  /// **'发现设备没有启动，附近的设备可能显示不出来。'**
  String get healthDiscovery;

  /// No description provided for @diagRestartHint.
  ///
  /// In zh, this message translates to:
  /// **'可以先重启 Whisper。还不行就把诊断信息发给我们。'**
  String get diagRestartHint;

  /// No description provided for @diagView.
  ///
  /// In zh, this message translates to:
  /// **'查看'**
  String get diagView;

  /// No description provided for @diagCopy.
  ///
  /// In zh, this message translates to:
  /// **'拷贝'**
  String get diagCopy;

  /// No description provided for @diagCopied.
  ///
  /// In zh, this message translates to:
  /// **'诊断信息已拷贝'**
  String get diagCopied;

  /// No description provided for @diagFeedback.
  ///
  /// In zh, this message translates to:
  /// **'反馈问题'**
  String get diagFeedback;

  /// No description provided for @diagFeedbackCopied.
  ///
  /// In zh, this message translates to:
  /// **'诊断信息已拷贝，粘贴到问题里就行'**
  String get diagFeedbackCopied;

  /// No description provided for @diagPrivacy.
  ///
  /// In zh, this message translates to:
  /// **'不含消息、文件和设备名，只有系统版本、本机网络地址和运行记录。只有你发出去才会离开这台设备。'**
  String get diagPrivacy;

  /// No description provided for @diagOldHistory.
  ///
  /// In zh, this message translates to:
  /// **'旧版本的聊天记录读取不了，还在原来的位置，没有被删除。'**
  String get diagOldHistory;

  /// No description provided for @healthOldHistory.
  ///
  /// In zh, this message translates to:
  /// **'旧版本的聊天记录读取不了'**
  String get healthOldHistory;

  /// No description provided for @screenshotCopied.
  ///
  /// In zh, this message translates to:
  /// **'截图已复制'**
  String get screenshotCopied;

  /// No description provided for @screenshotPermissionDenied.
  ///
  /// In zh, this message translates to:
  /// **'请在系统设置 → 隐私与安全性中允许 Whisper 录制屏幕，然后重启 Whisper'**
  String get screenshotPermissionDenied;

  /// No description provided for @screenshotUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前环境无法进行区域截图；Linux 请检查桌面的截图 Portal 服务是否已安装并运行'**
  String get screenshotUnavailable;

  /// No description provided for @screenshotFailed.
  ///
  /// In zh, this message translates to:
  /// **'截图或复制到剪贴板失败，请重试'**
  String get screenshotFailed;

  /// No description provided for @screenshotShortcutTitle.
  ///
  /// In zh, this message translates to:
  /// **'截图快捷键'**
  String get screenshotShortcutTitle;

  /// No description provided for @screenshotShortcutUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'快捷键未注册 · 点击配置'**
  String get screenshotShortcutUnavailable;

  /// No description provided for @screenshotShortcutInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请使用有效组合键，并避开其他功能已用的快捷键'**
  String get screenshotShortcutInvalid;

  /// No description provided for @settingsInputLockShortcutTitle.
  ///
  /// In zh, this message translates to:
  /// **'键鼠锁定快捷键'**
  String get settingsInputLockShortcutTitle;

  /// No description provided for @screenshotShortcutFailed.
  ///
  /// In zh, this message translates to:
  /// **'快捷键保存失败，可能已被占用、被取消或桌面环境不支持，请尝试其他组合'**
  String get screenshotShortcutFailed;

  /// No description provided for @connectDeviceTitle.
  ///
  /// In zh, this message translates to:
  /// **'连接设备'**
  String get connectDeviceTitle;

  /// No description provided for @connectRequest.
  ///
  /// In zh, this message translates to:
  /// **'连接请求'**
  String get connectRequest;

  /// No description provided for @transferNotificationTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在传输 {count} 个文件'**
  String transferNotificationTitle(int count);

  /// No description provided for @transferNotificationBodySending.
  ///
  /// In zh, this message translates to:
  /// **'发送中 {percent}% · {speed} · 剩余 {remaining}'**
  String transferNotificationBodySending(
    int percent,
    String speed,
    String remaining,
  );

  /// No description provided for @transferNotificationBodyReceiving.
  ///
  /// In zh, this message translates to:
  /// **'接收中 {percent}% · {speed} · 剩余 {remaining}'**
  String transferNotificationBodyReceiving(
    int percent,
    String speed,
    String remaining,
  );

  /// No description provided for @transferNotificationBodyMixed.
  ///
  /// In zh, this message translates to:
  /// **'收发中 {percent}% · {speed} · 剩余 {remaining}'**
  String transferNotificationBodyMixed(
    int percent,
    String speed,
    String remaining,
  );

  /// No description provided for @transferNotificationCompleted.
  ///
  /// In zh, this message translates to:
  /// **'传输完成 · {count} 个文件'**
  String transferNotificationCompleted(int count);

  /// No description provided for @transferNotificationInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'传输已中断,回到应用可恢复'**
  String get transferNotificationInterrupted;

  /// No description provided for @connect.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get connect;

  /// No description provided for @confirm.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get confirm;

  /// No description provided for @allow.
  ///
  /// In zh, this message translates to:
  /// **'允许'**
  String get allow;

  /// No description provided for @refuse.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get refuse;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @setting.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get setting;

  /// No description provided for @trust.
  ///
  /// In zh, this message translates to:
  /// **'自动接受连接'**
  String get trust;

  /// No description provided for @writeClipboard.
  ///
  /// In zh, this message translates to:
  /// **'写入剪贴板'**
  String get writeClipboard;

  /// No description provided for @deleteDevice.
  ///
  /// In zh, this message translates to:
  /// **'删除设备'**
  String get deleteDevice;

  /// No description provided for @serverPortTitle.
  ///
  /// In zh, this message translates to:
  /// **'服务端口'**
  String get serverPortTitle;

  /// No description provided for @clipboardAutoSync.
  ///
  /// In zh, this message translates to:
  /// **'自动同步剪贴板'**
  String get clipboardAutoSync;

  /// No description provided for @close2tray.
  ///
  /// In zh, this message translates to:
  /// **'关闭时隐藏到托盘'**
  String get close2tray;

  /// No description provided for @nickname.
  ///
  /// In zh, this message translates to:
  /// **'昵称'**
  String get nickname;

  /// No description provided for @port.
  ///
  /// In zh, this message translates to:
  /// **'服务端口'**
  String get port;

  /// No description provided for @timeoutTitle.
  ///
  /// In zh, this message translates to:
  /// **'连接超时'**
  String get timeoutTitle;

  /// No description provided for @disconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开'**
  String get disconnect;

  /// No description provided for @keepConnect.
  ///
  /// In zh, this message translates to:
  /// **'保持'**
  String get keepConnect;

  /// No description provided for @menuShow.
  ///
  /// In zh, this message translates to:
  /// **'显示'**
  String get menuShow;

  /// No description provided for @menuHide.
  ///
  /// In zh, this message translates to:
  /// **'隐藏'**
  String get menuHide;

  /// No description provided for @menuClipboard.
  ///
  /// In zh, this message translates to:
  /// **'发送剪贴板'**
  String get menuClipboard;

  /// No description provided for @menuSendFile.
  ///
  /// In zh, this message translates to:
  /// **'发送文件'**
  String get menuSendFile;

  /// No description provided for @filePickerOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开文件选择器'**
  String get filePickerOpenFailed;

  /// No description provided for @clipboardImageSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板图片发送失败'**
  String get clipboardImageSendFailed;

  /// No description provided for @clipboardFilesSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板文件发送失败'**
  String get clipboardFilesSendFailed;

  /// No description provided for @messageSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'消息发送失败，请重试'**
  String get messageSendFailed;

  /// No description provided for @clipboardFilesCount.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =1{1 个文件} other{{count} 个文件}}'**
  String clipboardFilesCount(num count);

  /// No description provided for @exit.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get exit;

  /// No description provided for @delete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get delete;

  /// No description provided for @warning.
  ///
  /// In zh, this message translates to:
  /// **'警告'**
  String get warning;

  /// No description provided for @close.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get close;

  /// 删除设备描述
  ///
  /// In zh, this message translates to:
  /// **'删除 {device}'**
  String deleteDeviceTitle(String device);

  /// No description provided for @deleteDeviceDesc.
  ///
  /// In zh, this message translates to:
  /// **'断开连接并删除与该设备的所有消息，不可恢复'**
  String get deleteDeviceDesc;

  /// No description provided for @connectFailed.
  ///
  /// In zh, this message translates to:
  /// **'连接失败'**
  String get connectFailed;

  /// No description provided for @connectAlreadyInProgress.
  ///
  /// In zh, this message translates to:
  /// **'连接正在进行中'**
  String get connectAlreadyInProgress;

  /// No description provided for @startServerFailed.
  ///
  /// In zh, this message translates to:
  /// **'服务启动失败'**
  String get startServerFailed;

  /// No description provided for @deleteMessageTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除消息'**
  String get deleteMessageTitle;

  /// No description provided for @selectMessages.
  ///
  /// In zh, this message translates to:
  /// **'多选'**
  String get selectMessages;

  /// No description provided for @selectedMessageCount.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 条'**
  String selectedMessageCount(int count);

  /// No description provided for @deleteSelectedMessagesTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除 {count} 条消息'**
  String deleteSelectedMessagesTitle(int count);

  /// No description provided for @deleteSelectedMessagesDesc.
  ///
  /// In zh, this message translates to:
  /// **'将删除所选消息，无法撤销。'**
  String get deleteSelectedMessagesDesc;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言 {language}'**
  String language(Object language);

  /// No description provided for @pushNotification.
  ///
  /// In zh, this message translates to:
  /// **'推送安卓通知'**
  String get pushNotification;

  /// No description provided for @ignoreNotification.
  ///
  /// In zh, this message translates to:
  /// **'忽略安卓通知'**
  String get ignoreNotification;

  /// No description provided for @back.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get back;

  /// No description provided for @selectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get selectAll;

  /// No description provided for @clearAll.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get clearAll;

  /// No description provided for @selectNotifyApp.
  ///
  /// In zh, this message translates to:
  /// **'选择通知应用'**
  String get selectNotifyApp;

  /// No description provided for @open.
  ///
  /// In zh, this message translates to:
  /// **'打开'**
  String get open;

  /// No description provided for @openInFinder.
  ///
  /// In zh, this message translates to:
  /// **'在访达中显示'**
  String get openInFinder;

  /// No description provided for @openInDir.
  ///
  /// In zh, this message translates to:
  /// **'所在文件夹'**
  String get openInDir;

  /// No description provided for @deleteFile.
  ///
  /// In zh, this message translates to:
  /// **'删除文件'**
  String get deleteFile;

  /// No description provided for @copyMessage.
  ///
  /// In zh, this message translates to:
  /// **'复制消息'**
  String get copyMessage;

  /// No description provided for @copyFile.
  ///
  /// In zh, this message translates to:
  /// **'复制文件'**
  String get copyFile;

  /// No description provided for @fileCopied.
  ///
  /// In zh, this message translates to:
  /// **'文件已复制'**
  String get fileCopied;

  /// No description provided for @fileCopyFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法复制文件'**
  String get fileCopyFailed;

  /// No description provided for @shareFile.
  ///
  /// In zh, this message translates to:
  /// **'分享'**
  String get shareFile;

  /// No description provided for @shareFileFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法分享文件'**
  String get shareFileFailed;

  /// No description provided for @themeMode.
  ///
  /// In zh, this message translates to:
  /// **'主题模式'**
  String get themeMode;

  /// No description provided for @followSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get followSystem;

  /// No description provided for @connectedNow.
  ///
  /// In zh, this message translates to:
  /// **'当前已连接'**
  String get connectedNow;

  /// No description provided for @nearbyAvailable.
  ///
  /// In zh, this message translates to:
  /// **'附近可连接'**
  String get nearbyAvailable;

  /// No description provided for @noMessagesYet.
  ///
  /// In zh, this message translates to:
  /// **'没有消息'**
  String get noMessagesYet;

  /// No description provided for @sharedFile.
  ///
  /// In zh, this message translates to:
  /// **'发送了一个文件'**
  String get sharedFile;

  /// No description provided for @localeNameZhHans.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get localeNameZhHans;

  /// No description provided for @localeNameEnglish.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get localeNameEnglish;

  /// No description provided for @localeNameSpanish.
  ///
  /// In zh, this message translates to:
  /// **'Español'**
  String get localeNameSpanish;

  /// No description provided for @autoConnectTrustedDevices.
  ///
  /// In zh, this message translates to:
  /// **'自动连接已配对设备'**
  String get autoConnectTrustedDevices;

  /// No description provided for @windowsLockScreenInput.
  ///
  /// In zh, this message translates to:
  /// **'锁屏与 UAC 时接收键鼠'**
  String get windowsLockScreenInput;

  /// No description provided for @windowsLockScreenInputDesc.
  ///
  /// In zh, this message translates to:
  /// **'将安装系统服务，让已配对设备可在本机锁屏时输入密码。需要管理员确认。'**
  String get windowsLockScreenInputDesc;

  /// No description provided for @windowsLockScreenInputUninstallDesc.
  ///
  /// In zh, this message translates to:
  /// **'卸载后将无法操作本机的锁屏和 UAC 提示。需要管理员确认。'**
  String get windowsLockScreenInputUninstallDesc;

  /// No description provided for @windowsLockScreenInputNotInstalled.
  ///
  /// In zh, this message translates to:
  /// **'未安装'**
  String get windowsLockScreenInputNotInstalled;

  /// No description provided for @windowsLockScreenInputRunning.
  ///
  /// In zh, this message translates to:
  /// **'运行中'**
  String get windowsLockScreenInputRunning;

  /// No description provided for @windowsLockScreenInputStopped.
  ///
  /// In zh, this message translates to:
  /// **'未运行'**
  String get windowsLockScreenInputStopped;

  /// No description provided for @windowsLockScreenInputOutdated.
  ///
  /// In zh, this message translates to:
  /// **'需更新'**
  String get windowsLockScreenInputOutdated;

  /// No description provided for @windowsLockScreenInputInstall.
  ///
  /// In zh, this message translates to:
  /// **'安装'**
  String get windowsLockScreenInputInstall;

  /// No description provided for @windowsLockScreenInputRepair.
  ///
  /// In zh, this message translates to:
  /// **'修复'**
  String get windowsLockScreenInputRepair;

  /// No description provided for @windowsLockScreenInputUninstall.
  ///
  /// In zh, this message translates to:
  /// **'卸载'**
  String get windowsLockScreenInputUninstall;

  /// No description provided for @windowsLockScreenInputWorking.
  ///
  /// In zh, this message translates to:
  /// **'正在等待系统服务就绪…'**
  String get windowsLockScreenInputWorking;

  /// No description provided for @windowsLockScreenInputFailed.
  ///
  /// In zh, this message translates to:
  /// **'锁屏键鼠服务设置失败'**
  String get windowsLockScreenInputFailed;

  /// No description provided for @windowsElevatedInput.
  ///
  /// In zh, this message translates to:
  /// **'操作 UAC 提示'**
  String get windowsElevatedInput;

  /// No description provided for @windowsElevatedInputEnableDesc.
  ///
  /// In zh, this message translates to:
  /// **'开启后已配对设备可操作 UAC 提示，但本机上以你身份运行的程序也能借此绕过 UAC。需要管理员确认。'**
  String get windowsElevatedInputEnableDesc;

  /// No description provided for @windowsElevatedInputDisableDesc.
  ///
  /// In zh, this message translates to:
  /// **'关闭后已配对设备无法操作 UAC 提示，锁屏输入不受影响。需要管理员确认。'**
  String get windowsElevatedInputDisableDesc;

  /// No description provided for @windowsElevatedInputEnable.
  ///
  /// In zh, this message translates to:
  /// **'开启'**
  String get windowsElevatedInputEnable;

  /// No description provided for @windowsElevatedInputDisable.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get windowsElevatedInputDisable;

  /// No description provided for @windowsElevatedInputFailed.
  ///
  /// In zh, this message translates to:
  /// **'UAC 控制设置失败'**
  String get windowsElevatedInputFailed;

  /// No description provided for @launchAtStartup.
  ///
  /// In zh, this message translates to:
  /// **'开机自启动'**
  String get launchAtStartup;

  /// No description provided for @launchAtStartupDesc.
  ///
  /// In zh, this message translates to:
  /// **'登录桌面后自动启动 Whisper，便于自动连接互信设备'**
  String get launchAtStartupDesc;

  /// No description provided for @launchAtStartupFailed.
  ///
  /// In zh, this message translates to:
  /// **'开机自启动设置失败'**
  String get launchAtStartupFailed;

  /// No description provided for @androidBackgroundKeepAlive.
  ///
  /// In zh, this message translates to:
  /// **'后台保活连接'**
  String get androidBackgroundKeepAlive;

  /// No description provided for @androidBackgroundKeepAliveActiveTitle.
  ///
  /// In zh, this message translates to:
  /// **'Whisper 正在监听局域网连接'**
  String get androidBackgroundKeepAliveActiveTitle;

  /// No description provided for @androidBackgroundKeepAliveActiveDesc.
  ///
  /// In zh, this message translates to:
  /// **'可在后台接收附近设备的连接请求'**
  String get androidBackgroundKeepAliveActiveDesc;

  /// No description provided for @androidBatteryOptimization.
  ///
  /// In zh, this message translates to:
  /// **'电池优化白名单'**
  String get androidBatteryOptimization;

  /// No description provided for @fileTransferQueued.
  ///
  /// In zh, this message translates to:
  /// **'排队中'**
  String get fileTransferQueued;

  /// No description provided for @fileTransferPreparingResume.
  ///
  /// In zh, this message translates to:
  /// **'准备续传 {progress}%'**
  String fileTransferPreparingResume(String progress);

  /// No description provided for @fileTransferNegotiating.
  ///
  /// In zh, this message translates to:
  /// **'正在准备'**
  String get fileTransferNegotiating;

  /// No description provided for @fileTransferWaitingReconnect.
  ///
  /// In zh, this message translates to:
  /// **'等待重连 {progress}%'**
  String fileTransferWaitingReconnect(String progress);

  /// No description provided for @fileTransferPaused.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get fileTransferPaused;

  /// No description provided for @fileTransferVerifying.
  ///
  /// In zh, this message translates to:
  /// **'校验中'**
  String get fileTransferVerifying;

  /// No description provided for @fileTransferWaitingPeerVerification.
  ///
  /// In zh, this message translates to:
  /// **'等待对方校验'**
  String get fileTransferWaitingPeerVerification;

  /// No description provided for @fileTransferFailedNotice.
  ///
  /// In zh, this message translates to:
  /// **'文件传输失败'**
  String get fileTransferFailedNotice;

  /// No description provided for @fileTransferCanceled.
  ///
  /// In zh, this message translates to:
  /// **'已取消'**
  String get fileTransferCanceled;

  /// File card, a short warning word: a received file that has since been deleted or moved from this device.
  ///
  /// In zh, this message translates to:
  /// **'已删除'**
  String get fileMissingHere;

  /// File card, a short warning word before the reason: this device's file did not get to the other device.
  ///
  /// In zh, this message translates to:
  /// **'发送失败'**
  String get fileSendFailed;

  /// File card, a short warning word before the reason: a file from the other device did not arrive.
  ///
  /// In zh, this message translates to:
  /// **'接收失败'**
  String get fileReceiveFailed;

  /// No description provided for @audioShareCaptureConnecting.
  ///
  /// In zh, this message translates to:
  /// **'采集端：正在连接远端扬声器'**
  String get audioShareCaptureConnecting;

  /// No description provided for @audioSharePlaybackPreparing.
  ///
  /// In zh, this message translates to:
  /// **'播放端：正在准备播放共享声音'**
  String get audioSharePlaybackPreparing;

  /// No description provided for @audioShareCaptureActiveStop.
  ///
  /// In zh, this message translates to:
  /// **'采集端：正在共享本机声音，点击停止'**
  String get audioShareCaptureActiveStop;

  /// No description provided for @audioSharePlaybackActiveStop.
  ///
  /// In zh, this message translates to:
  /// **'播放端：正在作为扬声器播放，点击停止'**
  String get audioSharePlaybackActiveStop;

  /// No description provided for @audioShareStart.
  ///
  /// In zh, this message translates to:
  /// **'把本机声音共享给对方'**
  String get audioShareStart;

  /// No description provided for @remoteInputScrollMultiplierTitle.
  ///
  /// In zh, this message translates to:
  /// **'滚轮速度'**
  String get remoteInputScrollMultiplierTitle;

  /// No description provided for @audioShareUnsupportedCapture.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持系统音频采集'**
  String get audioShareUnsupportedCapture;

  /// No description provided for @audioGroupSelectSinks.
  ///
  /// In zh, this message translates to:
  /// **'选择播放设备'**
  String get audioGroupSelectSinks;

  /// No description provided for @audioGroupStart.
  ///
  /// In zh, this message translates to:
  /// **'开始同步播放'**
  String get audioGroupStart;

  /// No description provided for @audioGroupRoleStereo.
  ///
  /// In zh, this message translates to:
  /// **'立体声'**
  String get audioGroupRoleStereo;

  /// No description provided for @audioGroupRoleLeft.
  ///
  /// In zh, this message translates to:
  /// **'左声道'**
  String get audioGroupRoleLeft;

  /// No description provided for @audioGroupRoleRight.
  ///
  /// In zh, this message translates to:
  /// **'右声道'**
  String get audioGroupRoleRight;

  /// No description provided for @audioGroupRoleMono.
  ///
  /// In zh, this message translates to:
  /// **'单声道'**
  String get audioGroupRoleMono;

  /// No description provided for @audioGroupSelectAtLeastOne.
  ///
  /// In zh, this message translates to:
  /// **'至少选择一台播放设备'**
  String get audioGroupSelectAtLeastOne;

  /// No description provided for @audioGroupSyncCalibrating.
  ///
  /// In zh, this message translates to:
  /// **'正在估算同步'**
  String get audioGroupSyncCalibrating;

  /// No description provided for @audioGroupSyncGood.
  ///
  /// In zh, this message translates to:
  /// **'同步良好'**
  String get audioGroupSyncGood;

  /// No description provided for @audioGroupSyncFair.
  ///
  /// In zh, this message translates to:
  /// **'同步一般'**
  String get audioGroupSyncFair;

  /// No description provided for @audioGroupSyncUnstable.
  ///
  /// In zh, this message translates to:
  /// **'同步波动'**
  String get audioGroupSyncUnstable;

  /// No description provided for @audioShareFailed.
  ///
  /// In zh, this message translates to:
  /// **'共享声音失败：{error}'**
  String audioShareFailed(String error);

  /// No description provided for @remoteInputSourceConnecting.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享：正在连接对方'**
  String get remoteInputSourceConnecting;

  /// No description provided for @remoteInputSinkConnecting.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享：正在准备接收控制'**
  String get remoteInputSinkConnecting;

  /// No description provided for @remoteInputEdgeActiveStop.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享：边缘穿越已启用，点击停止'**
  String get remoteInputEdgeActiveStop;

  /// No description provided for @remoteInputSourceActiveStop.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享：正在控制对方，点击停止'**
  String get remoteInputSourceActiveStop;

  /// No description provided for @remoteInputSinkActiveStop.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享：正在接收控制，点击停止'**
  String get remoteInputSinkActiveStop;

  /// No description provided for @remoteInputStart.
  ///
  /// In zh, this message translates to:
  /// **'启用键鼠共享'**
  String get remoteInputStart;

  /// No description provided for @remoteInputStopCurrentFirst.
  ///
  /// In zh, this message translates to:
  /// **'请先停止当前键鼠共享会话'**
  String get remoteInputStopCurrentFirst;

  /// No description provided for @remoteInputLocalUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前设备不支持键鼠共享'**
  String get remoteInputLocalUnsupported;

  /// No description provided for @remoteInputPeerUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前连接设备不支持键鼠共享'**
  String get remoteInputPeerUnsupported;

  /// No description provided for @remoteInputRequiresMutualTrust.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享需要两台设备已配对'**
  String get remoteInputRequiresMutualTrust;

  /// No description provided for @remoteInputPeerMustTrustThisDevice.
  ///
  /// In zh, this message translates to:
  /// **'对方还没有信任本机，请先在对方设备上信任本机'**
  String get remoteInputPeerMustTrustThisDevice;

  /// No description provided for @remoteInputLayoutRequired.
  ///
  /// In zh, this message translates to:
  /// **'请先把对方屏幕拖到本机屏幕边缘'**
  String get remoteInputLayoutRequired;

  /// No description provided for @remoteInputEnabledMoveToEdge.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享已开启，移到屏幕边缘开始控制对方'**
  String get remoteInputEnabledMoveToEdge;

  /// No description provided for @remoteInputFailed.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享失败：{error}'**
  String remoteInputFailed(String error);

  /// No description provided for @remoteInputWorkspaceStop.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get remoteInputWorkspaceStop;

  /// No description provided for @remoteInputWorkspaceNoTargets.
  ///
  /// In zh, this message translates to:
  /// **'没有可用的桌面被控设备'**
  String get remoteInputWorkspaceNoTargets;

  /// No description provided for @remoteInputWorkspaceCanvasTitle.
  ///
  /// In zh, this message translates to:
  /// **'屏幕排列'**
  String get remoteInputWorkspaceCanvasTitle;

  /// No description provided for @remoteInputWorkspaceExitShortcut.
  ///
  /// In zh, this message translates to:
  /// **'按 {shortcut} 退出共享'**
  String remoteInputWorkspaceExitShortcut(String shortcut);

  /// No description provided for @remoteInputWorkspaceStatusActive.
  ///
  /// In zh, this message translates to:
  /// **'正在控制 {peer}'**
  String remoteInputWorkspaceStatusActive(String peer);

  /// No description provided for @audioPlaybackNotificationSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'正在播放系统音频'**
  String get audioPlaybackNotificationSubtitle;

  /// No description provided for @mediaActionPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get mediaActionPause;

  /// No description provided for @mediaActionPlay.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get mediaActionPlay;

  /// No description provided for @mediaActionDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开'**
  String get mediaActionDisconnect;

  /// No description provided for @notificationChannelKeepAlive.
  ///
  /// In zh, this message translates to:
  /// **'后台保活'**
  String get notificationChannelKeepAlive;

  /// No description provided for @notificationChannelKeepAliveDesc.
  ///
  /// In zh, this message translates to:
  /// **'在后台运行时保持 Whisper 连接'**
  String get notificationChannelKeepAliveDesc;

  /// No description provided for @notificationChannelMedia.
  ///
  /// In zh, this message translates to:
  /// **'媒体播放'**
  String get notificationChannelMedia;

  /// No description provided for @notificationChannelTransfer.
  ///
  /// In zh, this message translates to:
  /// **'文件传输'**
  String get notificationChannelTransfer;

  /// No description provided for @notificationChannelTransferDesc.
  ///
  /// In zh, this message translates to:
  /// **'文件传输进度'**
  String get notificationChannelTransferDesc;

  /// No description provided for @notificationChannelGeneral.
  ///
  /// In zh, this message translates to:
  /// **'消息'**
  String get notificationChannelGeneral;

  /// No description provided for @notificationChannelGeneralDesc.
  ///
  /// In zh, this message translates to:
  /// **'新消息与提醒'**
  String get notificationChannelGeneralDesc;

  /// Android notification channel for questions asked while Whisper is in the background (a device wants to browse files, a window sent here)
  ///
  /// In zh, this message translates to:
  /// **'需要你回答的请求'**
  String get notificationChannelRequests;

  /// No description provided for @emptyAppsTitle.
  ///
  /// In zh, this message translates to:
  /// **'没有可用应用'**
  String get emptyAppsTitle;

  /// No description provided for @emptyAppsSearchTitle.
  ///
  /// In zh, this message translates to:
  /// **'没有找到应用'**
  String get emptyAppsSearchTitle;

  /// No description provided for @fileDropRejected.
  ///
  /// In zh, this message translates to:
  /// **'无法发送这些文件'**
  String get fileDropRejected;

  /// No description provided for @validationNicknameRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入昵称'**
  String get validationNicknameRequired;

  /// No description provided for @validationNicknameTooLong.
  ///
  /// In zh, this message translates to:
  /// **'昵称不能超过 64 个字符'**
  String get validationNicknameTooLong;

  /// No description provided for @settingsSectionPermissionsSharing.
  ///
  /// In zh, this message translates to:
  /// **'权限与共享'**
  String get settingsSectionPermissionsSharing;

  /// No description provided for @settingsSectionPermissionsSharingDesc.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板、信任、音频和键鼠权限'**
  String get settingsSectionPermissionsSharingDesc;

  /// No description provided for @currentVersion.
  ///
  /// In zh, this message translates to:
  /// **'当前版本 {version}'**
  String currentVersion(String version);

  /// No description provided for @updateUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'已是最新版本'**
  String get updateUpToDate;

  /// No description provided for @updateCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法检查更新，请稍后重试'**
  String get updateCheckFailed;

  /// No description provided for @updateAvailableTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现新版本 {version}'**
  String updateAvailableTitle(String version);

  /// No description provided for @updateAvailableBody.
  ///
  /// In zh, this message translates to:
  /// **'当前版本 {currentVersion}，可更新到 {latestVersion}。'**
  String updateAvailableBody(String currentVersion, String latestVersion);

  /// No description provided for @downloadAndInstallUpdate.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get downloadAndInstallUpdate;

  /// No description provided for @viewRelease.
  ///
  /// In zh, this message translates to:
  /// **'查看更新说明'**
  String get viewRelease;

  /// No description provided for @updateInstallerOpened.
  ///
  /// In zh, this message translates to:
  /// **'更新包已校验，已交给系统安装器'**
  String get updateInstallerOpened;

  /// No description provided for @updateInstallFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开更新安装包，请稍后重试'**
  String get updateInstallFailed;

  /// No description provided for @aboutWhisper.
  ///
  /// In zh, this message translates to:
  /// **'关于 Whisper'**
  String get aboutWhisper;

  /// No description provided for @aboutWhisperDescription.
  ///
  /// In zh, this message translates to:
  /// **'面向个人设备的局域网协作工具'**
  String get aboutWhisperDescription;

  /// No description provided for @officialWebsite.
  ///
  /// In zh, this message translates to:
  /// **'官方网站'**
  String get officialWebsite;

  /// No description provided for @sourceCode.
  ///
  /// In zh, this message translates to:
  /// **'GitHub 源代码'**
  String get sourceCode;

  /// No description provided for @appListClearSearch.
  ///
  /// In zh, this message translates to:
  /// **'清除应用搜索'**
  String get appListClearSearch;

  /// No description provided for @settingsLoadFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'无法加载设置'**
  String get settingsLoadFailedTitle;

  /// No description provided for @appListLoadFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'无法加载应用'**
  String get appListLoadFailedTitle;

  /// No description provided for @appListSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存通知应用选择'**
  String get appListSaveFailed;

  /// No description provided for @notificationApps.
  ///
  /// In zh, this message translates to:
  /// **'通知应用'**
  String get notificationApps;

  /// No description provided for @notificationForwardingUpdateFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法更新通知转发，请重试'**
  String get notificationForwardingUpdateFailed;

  /// No description provided for @dangerousActions.
  ///
  /// In zh, this message translates to:
  /// **'危险操作'**
  String get dangerousActions;

  /// No description provided for @pairingNewDeviceTitle.
  ///
  /// In zh, this message translates to:
  /// **'配对新设备'**
  String get pairingNewDeviceTitle;

  /// No description provided for @pairingNewDeviceCompareCode.
  ///
  /// In zh, this message translates to:
  /// **'{device} 请求连接，请确认数字一致'**
  String pairingNewDeviceCompareCode(String device);

  /// No description provided for @pairingIdentityChangedTitle.
  ///
  /// In zh, this message translates to:
  /// **'设备身份已变化'**
  String get pairingIdentityChangedTitle;

  /// No description provided for @pairingIdentityChangedDescription.
  ///
  /// In zh, this message translates to:
  /// **'{device} 的身份公钥与上次配对不同。仅在你确认设备已重装或重置后继续'**
  String pairingIdentityChangedDescription(String device);

  /// No description provided for @pairingLegacyTrustTitle.
  ///
  /// In zh, this message translates to:
  /// **'重新确认可信设备'**
  String get pairingLegacyTrustTitle;

  /// No description provided for @pairingLegacyTrustDescription.
  ///
  /// In zh, this message translates to:
  /// **'{device} 来自旧版信任记录，需要重新配对以绑定设备身份'**
  String pairingLegacyTrustDescription(String device);

  /// No description provided for @pairingCompareCode.
  ///
  /// In zh, this message translates to:
  /// **'请确认两台设备显示相同的 6 位数字'**
  String get pairingCompareCode;

  /// No description provided for @pairingNotificationBody.
  ///
  /// In zh, this message translates to:
  /// **'配对码 {code} · 请与 {device} 核对'**
  String pairingNotificationBody(String device, String code);

  /// No description provided for @pairingInitiatorNotificationBody.
  ///
  /// In zh, this message translates to:
  /// **'配对码 {code} · 等待 {device} 确认'**
  String pairingInitiatorNotificationBody(String device, String code);

  /// No description provided for @pairingIdentityChangedNotificationBody.
  ///
  /// In zh, this message translates to:
  /// **'配对码 {code} · {device} 的身份已变化，请打开 App 查看'**
  String pairingIdentityChangedNotificationBody(String device, String code);

  /// No description provided for @pairingCodeSemantics.
  ///
  /// In zh, this message translates to:
  /// **'配对码 {code}'**
  String pairingCodeSemantics(String code);

  /// No description provided for @pairingReject.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get pairingReject;

  /// No description provided for @pairingApprove.
  ///
  /// In zh, this message translates to:
  /// **'数字一致'**
  String get pairingApprove;

  /// No description provided for @pairingViewDetails.
  ///
  /// In zh, this message translates to:
  /// **'查看详情'**
  String get pairingViewDetails;

  /// No description provided for @pairingUpgradeRequired.
  ///
  /// In zh, this message translates to:
  /// **'对方设备版本过低，请升级对方设备上的 Whisper 后重试'**
  String get pairingUpgradeRequired;

  /// No description provided for @localUpgradeRequired.
  ///
  /// In zh, this message translates to:
  /// **'本机 Whisper 版本过低，请升级本机后重试'**
  String get localUpgradeRequired;

  /// No description provided for @pairingExpired.
  ///
  /// In zh, this message translates to:
  /// **'配对请求已过期'**
  String get pairingExpired;

  /// No description provided for @pairingRejectedByPeer.
  ///
  /// In zh, this message translates to:
  /// **'对方拒绝了连接请求'**
  String get pairingRejectedByPeer;

  /// No description provided for @pairingEncryptionNotice.
  ///
  /// In zh, this message translates to:
  /// **'配对后，文本、文件、剪贴板和控制数据均端到端加密'**
  String get pairingEncryptionNotice;

  /// No description provided for @e2eeTrustedConnection.
  ///
  /// In zh, this message translates to:
  /// **'端到端加密 · 可信设备'**
  String get e2eeTrustedConnection;

  /// No description provided for @e2eeEncryptedConnection.
  ///
  /// In zh, this message translates to:
  /// **'端到端加密连接'**
  String get e2eeEncryptedConnection;

  /// No description provided for @transferAssistantTitle.
  ///
  /// In zh, this message translates to:
  /// **'搜索聊天记录'**
  String get transferAssistantTitle;

  /// No description provided for @transferAssistantSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索文本消息'**
  String get transferAssistantSearchHint;

  /// No description provided for @transferAssistantClearSearch.
  ///
  /// In zh, this message translates to:
  /// **'清除搜索'**
  String get transferAssistantClearSearch;

  /// No description provided for @transferAssistantSearchResults.
  ///
  /// In zh, this message translates to:
  /// **'搜索结果'**
  String get transferAssistantSearchResults;

  /// No description provided for @transferAssistantFavorites.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get transferAssistantFavorites;

  /// No description provided for @transferAssistantRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近消息'**
  String get transferAssistantRecent;

  /// No description provided for @transferAssistantAllMessages.
  ///
  /// In zh, this message translates to:
  /// **'全部消息'**
  String get transferAssistantAllMessages;

  /// No description provided for @transferAssistantExpandMessage.
  ///
  /// In zh, this message translates to:
  /// **'展开全文'**
  String get transferAssistantExpandMessage;

  /// No description provided for @transferAssistantCollapseMessage.
  ///
  /// In zh, this message translates to:
  /// **'收起全文'**
  String get transferAssistantCollapseMessage;

  /// No description provided for @transferAssistantNoResults.
  ///
  /// In zh, this message translates to:
  /// **'没有找到匹配的文本'**
  String get transferAssistantNoResults;

  /// No description provided for @transferAssistantNoFavorites.
  ///
  /// In zh, this message translates to:
  /// **'还没有收藏文本'**
  String get transferAssistantNoFavorites;

  /// No description provided for @transferAssistantNoRecent.
  ///
  /// In zh, this message translates to:
  /// **'还没有文本消息'**
  String get transferAssistantNoRecent;

  /// No description provided for @transferAssistantIncoming.
  ///
  /// In zh, this message translates to:
  /// **'收到'**
  String get transferAssistantIncoming;

  /// No description provided for @transferAssistantOutgoing.
  ///
  /// In zh, this message translates to:
  /// **'发出'**
  String get transferAssistantOutgoing;

  /// No description provided for @transferAssistantCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制文本'**
  String get transferAssistantCopy;

  /// No description provided for @transferAssistantFavorite.
  ///
  /// In zh, this message translates to:
  /// **'收藏文本'**
  String get transferAssistantFavorite;

  /// No description provided for @transferAssistantUnfavorite.
  ///
  /// In zh, this message translates to:
  /// **'取消收藏'**
  String get transferAssistantUnfavorite;

  /// No description provided for @transferAssistantLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法加载文本消息'**
  String get transferAssistantLoadFailed;

  /// No description provided for @transferAssistantCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制文本'**
  String get transferAssistantCopied;

  /// No description provided for @transferAssistantCopyFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法复制文本'**
  String get transferAssistantCopyFailed;

  /// No description provided for @transferAssistantFavoriteFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法更新收藏，请重试'**
  String get transferAssistantFavoriteFailed;

  /// No description provided for @qrMyCode.
  ///
  /// In zh, this message translates to:
  /// **'我的二维码'**
  String get qrMyCode;

  /// No description provided for @qrWifiUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'未检测到可用的局域网地址，请先连接 Wi-Fi 再刷新二维码'**
  String get qrWifiUnavailable;

  /// No description provided for @qrCameraUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法使用相机，请在系统设置中允许 Whisper 访问相机'**
  String get qrCameraUnavailable;

  /// No description provided for @qrToggleTorch.
  ///
  /// In zh, this message translates to:
  /// **'开关手电筒'**
  String get qrToggleTorch;

  /// No description provided for @qrSwitchCamera.
  ///
  /// In zh, this message translates to:
  /// **'切换相机'**
  String get qrSwitchCamera;

  /// No description provided for @qrCannotPairSelf.
  ///
  /// In zh, this message translates to:
  /// **'不能连接当前设备，请扫描另一台设备的二维码'**
  String get qrCannotPairSelf;

  /// No description provided for @qrInvalidCode.
  ///
  /// In zh, this message translates to:
  /// **'这不是有效的 Whisper 二维码，请让对方重新出示'**
  String get qrInvalidCode;

  /// No description provided for @connectionDiagnosticTitle.
  ///
  /// In zh, this message translates to:
  /// **'连接诊断'**
  String get connectionDiagnosticTitle;

  /// No description provided for @connectionDiagnosticWifi.
  ///
  /// In zh, this message translates to:
  /// **'无法到达该设备。请确认两台设备连接同一 Wi-Fi，并关闭访客网络或 AP 隔离后重试。'**
  String get connectionDiagnosticWifi;

  /// No description provided for @connectionDiagnosticAddress.
  ///
  /// In zh, this message translates to:
  /// **'二维码中的局域网地址无效或已经变化。请让对方重新打开二维码后再扫描。'**
  String get connectionDiagnosticAddress;

  /// No description provided for @connectionDiagnosticService.
  ///
  /// In zh, this message translates to:
  /// **'地址已找到，但 Whisper 服务没有响应。请在对方设备打开 Whisper，并确认局域网服务正在运行。'**
  String get connectionDiagnosticService;

  /// No description provided for @connectionDiagnosticFirewall.
  ///
  /// In zh, this message translates to:
  /// **'连接超时。请在两台设备的系统防火墙中允许 Whisper 访问局域网后重试。'**
  String get connectionDiagnosticFirewall;

  /// No description provided for @connectionDiagnosticIdentity.
  ///
  /// In zh, this message translates to:
  /// **'设备身份与二维码不一致，Whisper 已停止连接。请在对方设备重新出示二维码，切勿绕过此检查。'**
  String get connectionDiagnosticIdentity;

  /// No description provided for @connectionDiagnosticVersion.
  ///
  /// In zh, this message translates to:
  /// **'两台设备的协议版本不兼容，请将 Whisper 更新到相同的新版本后重试。'**
  String get connectionDiagnosticVersion;

  /// No description provided for @connectionDiagnosticPairing.
  ///
  /// In zh, this message translates to:
  /// **'配对未完成。请保持两台设备上的 Whisper 打开，并重新核对配对码。'**
  String get connectionDiagnosticPairing;

  /// No description provided for @quickSendTitle.
  ///
  /// In zh, this message translates to:
  /// **'快捷发送'**
  String get quickSendTitle;

  /// No description provided for @quickSendTargets.
  ///
  /// In zh, this message translates to:
  /// **'发送到'**
  String get quickSendTargets;

  /// No description provided for @quickSendNoConnectedDevices.
  ///
  /// In zh, this message translates to:
  /// **'还没有已连接的设备，连接后即可发送'**
  String get quickSendNoConnectedDevices;

  /// No description provided for @quickSendMoreFiles.
  ///
  /// In zh, this message translates to:
  /// **'另有 {count} 个文件'**
  String quickSendMoreFiles(int count);

  /// No description provided for @quickSendLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get quickSendLater;

  /// No description provided for @androidSystemShareWaitingForDevice.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {device}，连接后将自动发送'**
  String androidSystemShareWaitingForDevice(String device);

  /// No description provided for @androidSystemShareSendingTo.
  ///
  /// In zh, this message translates to:
  /// **'正在发送给 {device}'**
  String androidSystemShareSendingTo(String device);

  /// No description provided for @androidSystemShareSentTo.
  ///
  /// In zh, this message translates to:
  /// **'已发送给 {device}'**
  String androidSystemShareSentTo(String device);

  /// No description provided for @androidSystemShareFailedRetained.
  ///
  /// In zh, this message translates to:
  /// **'发送失败，分享内容已保留'**
  String get androidSystemShareFailedRetained;

  /// No description provided for @androidSystemShareStillPending.
  ///
  /// In zh, this message translates to:
  /// **'分享内容仍在等待选择设备'**
  String get androidSystemShareStillPending;

  /// No description provided for @androidSystemShareQueueFull.
  ///
  /// In zh, this message translates to:
  /// **'队列已满，新内容未加入，请先处理已有分享'**
  String get androidSystemShareQueueFull;

  /// No description provided for @androidSystemShareRejected.
  ///
  /// In zh, this message translates to:
  /// **'分享内容超过限制或无法完整读取，未加入队列'**
  String get androidSystemShareRejected;

  /// No description provided for @androidSystemShareTargetNeedsReselection.
  ///
  /// In zh, this message translates to:
  /// **'目标设备身份已变化或不再可信，请重新选择'**
  String get androidSystemShareTargetNeedsReselection;

  /// No description provided for @androidSystemShareChooseAction.
  ///
  /// In zh, this message translates to:
  /// **'选择设备'**
  String get androidSystemShareChooseAction;

  /// No description provided for @desktopQuickSendSent.
  ///
  /// In zh, this message translates to:
  /// **'已加入加密传输队列'**
  String get desktopQuickSendSent;

  /// No description provided for @desktopQuickSendFailedRetained.
  ///
  /// In zh, this message translates to:
  /// **'发送未完成，内容已保留'**
  String get desktopQuickSendFailedRetained;

  /// No description provided for @desktopQuickSendShortcutUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'全局发送快捷键被其他应用占用'**
  String get desktopQuickSendShortcutUnavailable;

  /// No description provided for @desktopQuickSendDraftLimit.
  ///
  /// In zh, this message translates to:
  /// **'快捷发送已满，新内容未加入，请先处理已有内容'**
  String get desktopQuickSendDraftLimit;

  /// No description provided for @desktopQuickSendFileLimit.
  ///
  /// In zh, this message translates to:
  /// **'一次选择的文件过多，新内容未加入'**
  String get desktopQuickSendFileLimit;

  /// No description provided for @desktopQuickSendTextLimit.
  ///
  /// In zh, this message translates to:
  /// **'文本过长，新内容未加入'**
  String get desktopQuickSendTextLimit;

  /// No description provided for @desktopQuickSendInvalidPath.
  ///
  /// In zh, this message translates to:
  /// **'文件路径无效或过长，新内容未加入'**
  String get desktopQuickSendInvalidPath;

  /// No description provided for @desktopQuickSendClipboardSnapshotUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'无法立即读取剪贴板，未加入可能已变化的内容'**
  String get desktopQuickSendClipboardSnapshotUnavailable;

  /// No description provided for @desktopQuickSendTargetConflict.
  ///
  /// In zh, this message translates to:
  /// **'部分内容已发送到另一台设备，请选择原设备继续'**
  String get desktopQuickSendTargetConflict;

  /// No description provided for @desktopQuickSendTargetNeedsReselection.
  ///
  /// In zh, this message translates to:
  /// **'目标设备身份已变化或不再可信，内容已保留，请重新选择'**
  String get desktopQuickSendTargetNeedsReselection;

  /// No description provided for @chatTimestampYesterday.
  ///
  /// In zh, this message translates to:
  /// **'昨天 {time}'**
  String chatTimestampYesterday(String time);

  /// No description provided for @messageLinkOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开此链接'**
  String get messageLinkOpenFailed;

  /// No description provided for @deviceOffline.
  ///
  /// In zh, this message translates to:
  /// **'离线设备'**
  String get deviceOffline;

  /// No description provided for @serverPortInUse.
  ///
  /// In zh, this message translates to:
  /// **'端口 {port} 正被占用。请关闭其他 Whisper 实例，或在设置中更换端口后重试。'**
  String serverPortInUse(int port);

  /// No description provided for @serverPermissionDenied.
  ///
  /// In zh, this message translates to:
  /// **'系统拒绝了网络监听。请允许 Whisper 访问本地网络，并检查防火墙设置后重试。'**
  String get serverPermissionDenied;

  /// No description provided for @serverUnavailableHelp.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法接收连接。请确认网络已连接，并检查本地网络权限及防火墙后重试。'**
  String get serverUnavailableHelp;

  /// No description provided for @updatePackageSaved.
  ///
  /// In zh, this message translates to:
  /// **'安装包已保存在：\n{path}\n你可以稍后重新安装。'**
  String updatePackageSaved(String path);

  /// No description provided for @updateInstalledRestart.
  ///
  /// In zh, this message translates to:
  /// **'更新已安装，重新打开 Whisper 后生效。'**
  String get updateInstalledRestart;

  /// No description provided for @castReceiverTitle.
  ///
  /// In zh, this message translates to:
  /// **'电视投屏'**
  String get castReceiverTitle;

  /// No description provided for @castReceiverHint.
  ///
  /// In zh, this message translates to:
  /// **'开启后，在同一局域网的视频 App 中选择本机设备名称即可投屏。'**
  String get castReceiverHint;

  /// No description provided for @castReceiverStarting.
  ///
  /// In zh, this message translates to:
  /// **'正在启动…'**
  String get castReceiverStarting;

  /// No description provided for @castReceiverNoLan.
  ///
  /// In zh, this message translates to:
  /// **'没有可用的局域网地址，请连接网络后重新开启。'**
  String get castReceiverNoLan;

  /// No description provided for @castReceiverStartupFailed.
  ///
  /// In zh, this message translates to:
  /// **'投屏服务未能启动，请关闭后重新开启。'**
  String get castReceiverStartupFailed;

  /// No description provided for @castPlay.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get castPlay;

  /// No description provided for @castPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get castPause;

  /// No description provided for @castMute.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get castMute;

  /// No description provided for @castUnmute.
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get castUnmute;

  /// No description provided for @castFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'全屏'**
  String get castFullscreen;

  /// No description provided for @videoPlaybackFailed.
  ///
  /// In zh, this message translates to:
  /// **'视频播放失败，请重试或使用其他应用打开。'**
  String get videoPlaybackFailed;

  /// No description provided for @castPlaybackFailed.
  ///
  /// In zh, this message translates to:
  /// **'视频播放失败，请重试或在手机上重新投屏。'**
  String get castPlaybackFailed;

  /// No description provided for @castControlFailed.
  ///
  /// In zh, this message translates to:
  /// **'操作未完成，请重试。'**
  String get castControlFailed;

  /// No description provided for @castRequestTitle.
  ///
  /// In zh, this message translates to:
  /// **'允许该设备投屏吗？'**
  String get castRequestTitle;

  /// No description provided for @castRequestMessage.
  ///
  /// In zh, this message translates to:
  /// **'来自 {address} 的设备希望在本机播放视频。'**
  String castRequestMessage(String address);

  /// No description provided for @castRequestDeny.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get castRequestDeny;

  /// No description provided for @castRequestAllow.
  ///
  /// In zh, this message translates to:
  /// **'允许投屏'**
  String get castRequestAllow;

  /// No description provided for @castExitFullscreen.
  ///
  /// In zh, this message translates to:
  /// **'退出全屏'**
  String get castExitFullscreen;

  /// No description provided for @castSeek.
  ///
  /// In zh, this message translates to:
  /// **'播放进度'**
  String get castSeek;

  /// No description provided for @castVolume.
  ///
  /// In zh, this message translates to:
  /// **'音量'**
  String get castVolume;

  /// No description provided for @mobileControlPointer.
  ///
  /// In zh, this message translates to:
  /// **'鼠标'**
  String get mobileControlPointer;

  /// No description provided for @mobileControlKeysTab.
  ///
  /// In zh, this message translates to:
  /// **'键盘'**
  String get mobileControlKeysTab;

  /// No description provided for @mobileControlSettings.
  ///
  /// In zh, this message translates to:
  /// **'指针设置'**
  String get mobileControlSettings;

  /// No description provided for @mobileControlCalibrationRetry.
  ///
  /// In zh, this message translates to:
  /// **'请保持手机静止，再试一次校准。'**
  String get mobileControlCalibrationRetry;

  /// No description provided for @mobileControlMotionStart.
  ///
  /// In zh, this message translates to:
  /// **'开启体感'**
  String get mobileControlMotionStart;

  /// No description provided for @mobileControlMotionPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停体感'**
  String get mobileControlMotionPause;

  /// No description provided for @mobileControlMotionOnHint.
  ///
  /// In zh, this message translates to:
  /// **'转腕即可移动，点此暂停。'**
  String get mobileControlMotionOnHint;

  /// No description provided for @mobileControlMotionOffHint.
  ///
  /// In zh, this message translates to:
  /// **'点一下开启，无需一直按住屏幕。'**
  String get mobileControlMotionOffHint;

  /// No description provided for @mobileControlTarget.
  ///
  /// In zh, this message translates to:
  /// **'控制目标'**
  String get mobileControlTarget;

  /// No description provided for @mobileControlPointerSpeed.
  ///
  /// In zh, this message translates to:
  /// **'触控板移动速度'**
  String get mobileControlPointerSpeed;

  /// No description provided for @mobileControlScrollSpeed.
  ///
  /// In zh, this message translates to:
  /// **'滚轮滑动速度'**
  String get mobileControlScrollSpeed;

  /// No description provided for @mobileControlPermissionDesktop.
  ///
  /// In zh, this message translates to:
  /// **'请在电脑上允许远程控制后重试。Linux 需要接受系统的远程控制授权。'**
  String get mobileControlPermissionDesktop;

  /// No description provided for @mobileControlLinuxTextHint.
  ///
  /// In zh, this message translates to:
  /// **'Linux 只能发送电脑当前键盘布局支持的字符。中文和 emoji 请通过虚拟键盘配合电脑输入法输入。不支持的文字会保留在草稿中。'**
  String get mobileControlLinuxTextHint;

  /// No description provided for @manualConnectAddressInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的局域网 IP 或 .local 地址'**
  String get manualConnectAddressInvalid;

  /// No description provided for @manualConnectPortInvalid.
  ///
  /// In zh, this message translates to:
  /// **'端口范围为 1–65535'**
  String get manualConnectPortInvalid;

  /// No description provided for @transferStorageHelp.
  ///
  /// In zh, this message translates to:
  /// **'无法保存，请检查接收端空间和目录权限'**
  String get transferStorageHelp;

  /// No description provided for @transferSourceHelp.
  ///
  /// In zh, this message translates to:
  /// **'源文件无法读取，请重新选择文件'**
  String get transferSourceHelp;

  /// No description provided for @transferIntegrityHelp.
  ///
  /// In zh, this message translates to:
  /// **'文件校验未通过，请重试传输'**
  String get transferIntegrityHelp;

  /// No description provided for @transferQueueHelp.
  ///
  /// In zh, this message translates to:
  /// **'接收端任务较多，请稍后重试'**
  String get transferQueueHelp;

  /// No description provided for @transferTrustHelp.
  ///
  /// In zh, this message translates to:
  /// **'请重新确认设备信任后再发送'**
  String get transferTrustHelp;

  /// No description provided for @transferRetryHelp.
  ///
  /// In zh, this message translates to:
  /// **'传输未完成，请确认设备已连接后重试'**
  String get transferRetryHelp;

  /// No description provided for @mobileControlTransportHelp.
  ///
  /// In zh, this message translates to:
  /// **'控制连接已中断，请确认电脑上的 Whisper 正在运行，再重新开始。'**
  String get mobileControlTransportHelp;

  /// No description provided for @mobileControlInjectionHelp.
  ///
  /// In zh, this message translates to:
  /// **'电脑未能执行输入，请检查系统控制权限后重新开始。'**
  String get mobileControlInjectionHelp;

  /// No description provided for @historyLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'历史记录未能加载，点按重试'**
  String get historyLoadFailed;

  /// No description provided for @deleteReceivedFilesDesc.
  ///
  /// In zh, this message translates to:
  /// **'同时删除接收的本地文件，发送的源文件会保留。'**
  String get deleteReceivedFilesDesc;

  /// No description provided for @keepReceivedFiles.
  ///
  /// In zh, this message translates to:
  /// **'保留接收的文件'**
  String get keepReceivedFiles;

  /// No description provided for @messageDeleteFailed.
  ///
  /// In zh, this message translates to:
  /// **'删除未完成，请重试。'**
  String get messageDeleteFailed;

  /// No description provided for @connectionQrTab.
  ///
  /// In zh, this message translates to:
  /// **'二维码'**
  String get connectionQrTab;

  /// No description provided for @connectionScanTab.
  ///
  /// In zh, this message translates to:
  /// **'扫一扫'**
  String get connectionScanTab;

  /// No description provided for @connectionAddressTab.
  ///
  /// In zh, this message translates to:
  /// **'IP / 端口'**
  String get connectionAddressTab;

  /// No description provided for @attachFile.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get attachFile;

  /// No description provided for @attachFolder.
  ///
  /// In zh, this message translates to:
  /// **'文件夹'**
  String get attachFolder;

  /// No description provided for @folderFileCount.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{空文件夹} other{{count} 个文件}}'**
  String folderFileCount(int count);

  /// No description provided for @folderSkippedCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项未传'**
  String folderSkippedCount(int count);

  /// No description provided for @folderSkippedTitle.
  ///
  /// In zh, this message translates to:
  /// **'未传输的项目'**
  String get folderSkippedTitle;

  /// No description provided for @folderSkippedMore.
  ///
  /// In zh, this message translates to:
  /// **'另有 {count} 项的详情需要在对方设备上查看'**
  String folderSkippedMore(int count);

  /// No description provided for @folderSkipSymlink.
  ///
  /// In zh, this message translates to:
  /// **'链接不会被发送'**
  String get folderSkipSymlink;

  /// No description provided for @folderSkipSpecial.
  ///
  /// In zh, this message translates to:
  /// **'不是普通文件'**
  String get folderSkipSpecial;

  /// No description provided for @folderSkipInvalidName.
  ///
  /// In zh, this message translates to:
  /// **'名称在其他系统上不可用'**
  String get folderSkipInvalidName;

  /// No description provided for @folderSkipPathTooLong.
  ///
  /// In zh, this message translates to:
  /// **'路径过长或层级过深'**
  String get folderSkipPathTooLong;

  /// No description provided for @folderSkipTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'文件过大'**
  String get folderSkipTooLarge;

  /// No description provided for @folderSkipUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取'**
  String get folderSkipUnreadable;

  /// No description provided for @folderSkipSourceUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'发送时已被移动、修改或无法读取'**
  String get folderSkipSourceUnavailable;

  /// No description provided for @folderSkipWriteFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法保存到本机'**
  String get folderSkipWriteFailed;

  /// No description provided for @folderSkipNameCollision.
  ///
  /// In zh, this message translates to:
  /// **'与同目录的另一项只有大小写不同'**
  String get folderSkipNameCollision;

  /// No description provided for @folderSkipIntegrity.
  ///
  /// In zh, this message translates to:
  /// **'校验未通过'**
  String get folderSkipIntegrity;

  /// No description provided for @folderSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法发送这个文件夹'**
  String get folderSendFailed;

  /// No description provided for @folderSendUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'对方的 Whisper 版本不支持接收文件夹，请先升级对方'**
  String get folderSendUnsupported;

  /// No description provided for @folderSendInvalidName.
  ///
  /// In zh, this message translates to:
  /// **'文件夹名称在其他系统上不可用，请改名后再发'**
  String get folderSendInvalidName;

  /// No description provided for @folderSendUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'无法读取这个文件夹'**
  String get folderSendUnreadable;

  /// No description provided for @folderSendTooManyEntries.
  ///
  /// In zh, this message translates to:
  /// **'文件夹内超过 {limit} 项，请分批发送'**
  String folderSendTooManyEntries(int limit);

  /// No description provided for @folderSendTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'文件夹超过 1 TB，无法发送'**
  String get folderSendTooLarge;

  /// No description provided for @folderFileProgress.
  ///
  /// In zh, this message translates to:
  /// **'{done}/{total} 个文件'**
  String folderFileProgress(int done, int total);

  /// No description provided for @windowStreamConnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在连接…'**
  String get windowStreamConnecting;

  /// No description provided for @windowStreamPaused.
  ///
  /// In zh, this message translates to:
  /// **'已暂停，点按继续'**
  String get windowStreamPaused;

  /// No description provided for @windowStreamReconnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在重新连接…'**
  String get windowStreamReconnecting;

  /// No description provided for @windowStreamDisplaced.
  ///
  /// In zh, this message translates to:
  /// **'已回到手机上，点按收回'**
  String get windowStreamDisplaced;

  /// No description provided for @windowStreamSecureBlocked.
  ///
  /// In zh, this message translates to:
  /// **'此应用不允许投屏'**
  String get windowStreamSecureBlocked;

  /// No description provided for @windowStreamAppExited.
  ///
  /// In zh, this message translates to:
  /// **'应用已退出'**
  String get windowStreamAppExited;

  /// No description provided for @windowStreamDisconnected.
  ///
  /// In zh, this message translates to:
  /// **'连接已断开'**
  String get windowStreamDisconnected;

  /// No description provided for @windowStreamUnauthorized.
  ///
  /// In zh, this message translates to:
  /// **'请在手机上允许本机调试'**
  String get windowStreamUnauthorized;

  /// No description provided for @windowStreamDeviceOffline.
  ///
  /// In zh, this message translates to:
  /// **'无法连接手机，请重新插拔数据线或重新打开无线调试'**
  String get windowStreamDeviceOffline;

  /// No description provided for @windowStreamAdbMissing.
  ///
  /// In zh, this message translates to:
  /// **'这台电脑没有 adb，也可以不装：在手机 Whisper 里打开“设置 → 窗口流转服务”，再连接本机'**
  String get windowStreamAdbMissing;

  /// No description provided for @windowStreamAdbFailed.
  ///
  /// In zh, this message translates to:
  /// **'adb 服务启动失败'**
  String get windowStreamAdbFailed;

  /// No description provided for @windowStreamUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'本机暂不支持打开手机应用窗口'**
  String get windowStreamUnsupported;

  /// No description provided for @windowStreamSearchApps.
  ///
  /// In zh, this message translates to:
  /// **'搜索应用'**
  String get windowStreamSearchApps;

  /// No description provided for @windowStreamShowSystemApps.
  ///
  /// In zh, this message translates to:
  /// **'显示系统应用'**
  String get windowStreamShowSystemApps;

  /// No description provided for @windowStreamRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get windowStreamRetry;

  /// No description provided for @windowStreamInjectDenied.
  ///
  /// In zh, this message translates to:
  /// **'小米手机还要在开发者选项里打开“USB 调试（安全设置）”，然后重启手机'**
  String get windowStreamInjectDenied;

  /// No description provided for @windowStreamAndroidTooOld.
  ///
  /// In zh, this message translates to:
  /// **'需要 Android 10 或更新的系统'**
  String get windowStreamAndroidTooOld;

  /// No description provided for @windowStreamOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开此应用'**
  String get windowStreamOpenFailed;

  /// No description provided for @windowStreamNoApps.
  ///
  /// In zh, this message translates to:
  /// **'未读取到应用'**
  String get windowStreamNoApps;

  /// No description provided for @windowStreamSpaceTitle.
  ///
  /// In zh, this message translates to:
  /// **'流转'**
  String get windowStreamSpaceTitle;

  /// No description provided for @windowStreamPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get windowStreamPause;

  /// No description provided for @windowStreamResume.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get windowStreamResume;

  /// No description provided for @windowStreamClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get windowStreamClose;

  /// No description provided for @windowStreamNoDevices.
  ///
  /// In zh, this message translates to:
  /// **'没有可用设备'**
  String get windowStreamNoDevices;

  /// No description provided for @windowStreamNoDevicesHintDesktop.
  ///
  /// In zh, this message translates to:
  /// **'在手机 Whisper 里打开“设置 → 窗口流转服务”，再连接本机；也可以用数据线连接手机。'**
  String get windowStreamNoDevicesHintDesktop;

  /// No description provided for @windowStreamNoDevicesHintMobile.
  ///
  /// In zh, this message translates to:
  /// **'在 Mac 上打开 Whisper 并完成配对后，Mac 的窗口会显示在这里。'**
  String get windowStreamNoDevicesHintMobile;

  /// No description provided for @windowStreamLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法读取该设备的应用'**
  String get windowStreamLoadFailed;

  /// No description provided for @windowStreamBackToSpace.
  ///
  /// In zh, this message translates to:
  /// **'返回流转'**
  String get windowStreamBackToSpace;

  /// No description provided for @windowStreamKeyboard.
  ///
  /// In zh, this message translates to:
  /// **'键盘'**
  String get windowStreamKeyboard;

  /// No description provided for @windowStreamSourceLocked.
  ///
  /// In zh, this message translates to:
  /// **'该电脑已锁屏，解锁后才能流转窗口'**
  String get windowStreamSourceLocked;

  /// No description provided for @windowStreamCapturePermission.
  ///
  /// In zh, this message translates to:
  /// **'该电脑未允许 Whisper 录屏，请在“系统设置 › 隐私与安全性 › 录屏”中开启'**
  String get windowStreamCapturePermission;

  /// No description provided for @windowStreamUntrusted.
  ///
  /// In zh, this message translates to:
  /// **'该手机的 Whisper 尚未与本机配对，请在手机上连接本机并确认配对'**
  String get windowStreamUntrusted;

  /// No description provided for @windowStreamWhisperMissing.
  ///
  /// In zh, this message translates to:
  /// **'该手机上没有可用的 Whisper，请安装最新版并与本机配对'**
  String get windowStreamWhisperMissing;

  /// No description provided for @windowStreamNotPaired.
  ///
  /// In zh, this message translates to:
  /// **'未配对'**
  String get windowStreamNotPaired;

  /// No description provided for @windowStreamSendTo.
  ///
  /// In zh, this message translates to:
  /// **'发送到 {device}'**
  String windowStreamSendTo(String device);

  /// No description provided for @windowStreamSent.
  ///
  /// In zh, this message translates to:
  /// **'已发送到 {device}'**
  String windowStreamSent(String device);

  /// No description provided for @windowStreamSendFailed.
  ///
  /// In zh, this message translates to:
  /// **'发送失败，请确认该设备已连接本机'**
  String get windowStreamSendFailed;

  /// No description provided for @windowStreamSendUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'{device} 上的 Whisper 需要连接本机并更新到最新版，才能接收窗口'**
  String windowStreamSendUnavailable(String device);

  /// No description provided for @windowStreamNoLocalWindows.
  ///
  /// In zh, this message translates to:
  /// **'本机没有可以送出去的窗口'**
  String get windowStreamNoLocalWindows;

  /// No description provided for @windowStreamOfferTitle.
  ///
  /// In zh, this message translates to:
  /// **'{device} 发来一个窗口'**
  String windowStreamOfferTitle(String device);

  /// No description provided for @windowStreamOfferView.
  ///
  /// In zh, this message translates to:
  /// **'查看'**
  String get windowStreamOfferView;

  /// No description provided for @windowStreamOfferFrom.
  ///
  /// In zh, this message translates to:
  /// **'来自 {device}'**
  String windowStreamOfferFrom(String device);

  /// No description provided for @remoteFilesTitle.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get remoteFilesTitle;

  /// No description provided for @remoteFilesThisDevice.
  ///
  /// In zh, this message translates to:
  /// **'本机'**
  String get remoteFilesThisDevice;

  /// No description provided for @remoteFilesOffline.
  ///
  /// In zh, this message translates to:
  /// **'{device} 未连接本机'**
  String remoteFilesOffline(String device);

  /// No description provided for @remoteFilesUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'{device} 上的 Whisper 需要更新到最新版，才能浏览它共享的目录'**
  String remoteFilesUnsupported(String device);

  /// No description provided for @remoteFilesEmptyFolder.
  ///
  /// In zh, this message translates to:
  /// **'空文件夹'**
  String get remoteFilesEmptyFolder;

  /// No description provided for @remoteFilesNewFolder.
  ///
  /// In zh, this message translates to:
  /// **'新建文件夹'**
  String get remoteFilesNewFolder;

  /// No description provided for @remoteFilesFolderName.
  ///
  /// In zh, this message translates to:
  /// **'文件夹名称'**
  String get remoteFilesFolderName;

  /// No description provided for @remoteFilesRename.
  ///
  /// In zh, this message translates to:
  /// **'重命名'**
  String get remoteFilesRename;

  /// No description provided for @remoteFilesMoveToTrash.
  ///
  /// In zh, this message translates to:
  /// **'移到废纸篓'**
  String get remoteFilesMoveToTrash;

  /// No description provided for @remoteFilesDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get remoteFilesDelete;

  /// No description provided for @remoteFilesDeleteForever.
  ///
  /// In zh, this message translates to:
  /// **'要永久删除这 {count} 项吗？该设备没有废纸篓，删除后无法恢复。'**
  String remoteFilesDeleteForever(int count);

  /// No description provided for @remoteFilesFailed.
  ///
  /// In zh, this message translates to:
  /// **'操作失败'**
  String get remoteFilesFailed;

  /// No description provided for @remoteFilesNameExists.
  ///
  /// In zh, this message translates to:
  /// **'已存在同名项目'**
  String get remoteFilesNameExists;

  /// No description provided for @remoteFilesShowHidden.
  ///
  /// In zh, this message translates to:
  /// **'显示隐藏文件'**
  String get remoteFilesShowHidden;

  /// No description provided for @remoteFilesSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选 {count} 项'**
  String remoteFilesSelected(int count);

  /// No description provided for @remoteFilesCreate.
  ///
  /// In zh, this message translates to:
  /// **'新建'**
  String get remoteFilesCreate;

  /// No description provided for @remoteFilesDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get remoteFilesDone;

  /// No description provided for @remoteFilesPlaceRoot.
  ///
  /// In zh, this message translates to:
  /// **'主目录'**
  String get remoteFilesPlaceRoot;

  /// No description provided for @remoteFilesPlaceStorage.
  ///
  /// In zh, this message translates to:
  /// **'内部存储'**
  String get remoteFilesPlaceStorage;

  /// No description provided for @remoteFilesPlaceDesktop.
  ///
  /// In zh, this message translates to:
  /// **'桌面'**
  String get remoteFilesPlaceDesktop;

  /// No description provided for @remoteFilesPlaceDocuments.
  ///
  /// In zh, this message translates to:
  /// **'文稿'**
  String get remoteFilesPlaceDocuments;

  /// No description provided for @remoteFilesPlaceDownloads.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get remoteFilesPlaceDownloads;

  /// No description provided for @remoteFilesPlacePictures.
  ///
  /// In zh, this message translates to:
  /// **'图片'**
  String get remoteFilesPlacePictures;

  /// No description provided for @remoteFilesPlaceCamera.
  ///
  /// In zh, this message translates to:
  /// **'相机'**
  String get remoteFilesPlaceCamera;

  /// No description provided for @remoteFilesPlaceMovies.
  ///
  /// In zh, this message translates to:
  /// **'影片'**
  String get remoteFilesPlaceMovies;

  /// No description provided for @remoteFilesPlaceMusic.
  ///
  /// In zh, this message translates to:
  /// **'音乐'**
  String get remoteFilesPlaceMusic;

  /// No description provided for @remoteFilesPromptTitle.
  ///
  /// In zh, this message translates to:
  /// **'{device} 想浏览你共享的目录'**
  String remoteFilesPromptTitle(String device);

  /// No description provided for @remoteFilesDeny.
  ///
  /// In zh, this message translates to:
  /// **'拒绝'**
  String get remoteFilesDeny;

  /// No description provided for @remoteFilesAllowOnce.
  ///
  /// In zh, this message translates to:
  /// **'允许'**
  String get remoteFilesAllowOnce;

  /// No description provided for @windowStreamTouchBlockedTitle.
  ///
  /// In zh, this message translates to:
  /// **'{device} 无法操作'**
  String windowStreamTouchBlockedTitle(String device);

  /// No description provided for @windowStreamTouchBlockedBody.
  ///
  /// In zh, this message translates to:
  /// **'{app} 留在后台的页面挡住了手机屏幕，手机收不到触摸。关闭该页面即可恢复，不会卸载 {app}，账号和记录不受影响。'**
  String windowStreamTouchBlockedBody(String app);

  /// No description provided for @windowStreamTouchBlockedFix.
  ///
  /// In zh, this message translates to:
  /// **'关闭该页面'**
  String get windowStreamTouchBlockedFix;

  /// No description provided for @windowStreamTouchBlockedLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get windowStreamTouchBlockedLater;

  /// No description provided for @windowStreamTouchBlockedFixed.
  ///
  /// In zh, this message translates to:
  /// **'手机已恢复操作'**
  String get windowStreamTouchBlockedFixed;

  /// No description provided for @remoteFilesWaitingDetail.
  ///
  /// In zh, this message translates to:
  /// **'正在等待对方允许'**
  String get remoteFilesWaitingDetail;

  /// No description provided for @remoteFilesAskAgain.
  ///
  /// In zh, this message translates to:
  /// **'再问一次'**
  String get remoteFilesAskAgain;

  /// No description provided for @remoteFilesColumnName.
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get remoteFilesColumnName;

  /// No description provided for @remoteFilesColumnModified.
  ///
  /// In zh, this message translates to:
  /// **'修改日期'**
  String get remoteFilesColumnModified;

  /// No description provided for @remoteFilesColumnSize.
  ///
  /// In zh, this message translates to:
  /// **'大小'**
  String get remoteFilesColumnSize;

  /// No description provided for @remoteFilesColumnKind.
  ///
  /// In zh, this message translates to:
  /// **'种类'**
  String get remoteFilesColumnKind;

  /// No description provided for @remoteFilesKindFolder.
  ///
  /// In zh, this message translates to:
  /// **'文件夹'**
  String get remoteFilesKindFolder;

  /// No description provided for @remoteFilesKindImage.
  ///
  /// In zh, this message translates to:
  /// **'图像'**
  String get remoteFilesKindImage;

  /// No description provided for @remoteFilesKindVideo.
  ///
  /// In zh, this message translates to:
  /// **'影片'**
  String get remoteFilesKindVideo;

  /// No description provided for @remoteFilesKindAudio.
  ///
  /// In zh, this message translates to:
  /// **'音频'**
  String get remoteFilesKindAudio;

  /// No description provided for @remoteFilesKindDocument.
  ///
  /// In zh, this message translates to:
  /// **'文稿'**
  String get remoteFilesKindDocument;

  /// No description provided for @remoteFilesKindArchive.
  ///
  /// In zh, this message translates to:
  /// **'归档'**
  String get remoteFilesKindArchive;

  /// No description provided for @remoteFilesKindCode.
  ///
  /// In zh, this message translates to:
  /// **'源代码'**
  String get remoteFilesKindCode;

  /// No description provided for @remoteFilesKindApp.
  ///
  /// In zh, this message translates to:
  /// **'应用程序'**
  String get remoteFilesKindApp;

  /// No description provided for @remoteFilesKindOther.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get remoteFilesKindOther;

  /// No description provided for @remoteFilesKindNamed.
  ///
  /// In zh, this message translates to:
  /// **'{ext} {kind}'**
  String remoteFilesKindNamed(String ext, String kind);

  /// No description provided for @remoteFilesViewList.
  ///
  /// In zh, this message translates to:
  /// **'列表'**
  String get remoteFilesViewList;

  /// No description provided for @remoteFilesViewIcons.
  ///
  /// In zh, this message translates to:
  /// **'图标'**
  String get remoteFilesViewIcons;

  /// No description provided for @remoteFilesSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get remoteFilesSearch;

  /// No description provided for @remoteFilesNoResults.
  ///
  /// In zh, this message translates to:
  /// **'没有找到“{query}”'**
  String remoteFilesNoResults(String query);

  /// No description provided for @remoteFilesOpen.
  ///
  /// In zh, this message translates to:
  /// **'打开'**
  String get remoteFilesOpen;

  /// No description provided for @remoteFilesCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get remoteFilesCopy;

  /// No description provided for @remoteFilesPaste.
  ///
  /// In zh, this message translates to:
  /// **'粘贴 {count} 项'**
  String remoteFilesPaste(int count);

  /// No description provided for @remoteFilesRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get remoteFilesRefresh;

  /// No description provided for @remoteFilesSameDevice.
  ///
  /// In zh, this message translates to:
  /// **'已在该设备上'**
  String get remoteFilesSameDevice;

  /// No description provided for @remoteFilesBetweenOthers.
  ///
  /// In zh, this message translates to:
  /// **'只能在本机和另一台设备之间复制'**
  String get remoteFilesBetweenOthers;

  /// No description provided for @remoteFilesOpenFirst.
  ///
  /// In zh, this message translates to:
  /// **'先打开 {device} 共享的目录'**
  String remoteFilesOpenFirst(String device);

  /// No description provided for @remoteFilesUntitledFolder.
  ///
  /// In zh, this message translates to:
  /// **'未命名文件夹'**
  String get remoteFilesUntitledFolder;

  /// No description provided for @remoteFilesSelect.
  ///
  /// In zh, this message translates to:
  /// **'选择'**
  String get remoteFilesSelect;

  /// No description provided for @remoteFilesSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get remoteFilesSelectAll;

  /// No description provided for @remoteFilesCopyToMenu.
  ///
  /// In zh, this message translates to:
  /// **'复制到…'**
  String get remoteFilesCopyToMenu;

  /// No description provided for @remoteFilesCopyHere.
  ///
  /// In zh, this message translates to:
  /// **'复制到这里'**
  String get remoteFilesCopyHere;

  /// No description provided for @remoteFilesChooseDestination.
  ///
  /// In zh, this message translates to:
  /// **'选择位置后点“复制到这里”'**
  String get remoteFilesChooseDestination;

  /// No description provided for @remoteFilesToday.
  ///
  /// In zh, this message translates to:
  /// **'今天 {time}'**
  String remoteFilesToday(String time);

  /// No description provided for @remoteFilesYesterday.
  ///
  /// In zh, this message translates to:
  /// **'昨天 {time}'**
  String remoteFilesYesterday(String time);

  /// No description provided for @remoteFilesCopyToSubmenu.
  ///
  /// In zh, this message translates to:
  /// **'复制到'**
  String get remoteFilesCopyToSubmenu;

  /// No description provided for @remoteFilesPasteInto.
  ///
  /// In zh, this message translates to:
  /// **'粘贴到“{name}”'**
  String remoteFilesPasteInto(String name);

  /// No description provided for @remoteFilesPastePlain.
  ///
  /// In zh, this message translates to:
  /// **'粘贴'**
  String get remoteFilesPastePlain;

  /// No description provided for @remoteFilesSortBy.
  ///
  /// In zh, this message translates to:
  /// **'排序方式'**
  String get remoteFilesSortBy;

  /// No description provided for @remoteFilesMore.
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get remoteFilesMore;

  /// No description provided for @windowStreamTextSize.
  ///
  /// In zh, this message translates to:
  /// **'文字大小'**
  String get windowStreamTextSize;

  /// No description provided for @macPermissionAccessibility.
  ///
  /// In zh, this message translates to:
  /// **'辅助功能'**
  String get macPermissionAccessibility;

  /// No description provided for @macPermissionScreenRecording.
  ///
  /// In zh, this message translates to:
  /// **'屏幕与系统录音'**
  String get macPermissionScreenRecording;

  /// No description provided for @macPermissionAudioCapture.
  ///
  /// In zh, this message translates to:
  /// **'仅系统录音'**
  String get macPermissionAudioCapture;

  /// No description provided for @macPermissionGranted.
  ///
  /// In zh, this message translates to:
  /// **'已允许'**
  String get macPermissionGranted;

  /// No description provided for @macPermissionDenied.
  ///
  /// In zh, this message translates to:
  /// **'未允许'**
  String get macPermissionDenied;

  /// No description provided for @windowStreamQuality.
  ///
  /// In zh, this message translates to:
  /// **'画质'**
  String get windowStreamQuality;

  /// No description provided for @windowStreamQualitySmooth.
  ///
  /// In zh, this message translates to:
  /// **'流畅'**
  String get windowStreamQualitySmooth;

  /// No description provided for @windowStreamQualityStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get windowStreamQualityStandard;

  /// No description provided for @windowStreamQualityHigh.
  ///
  /// In zh, this message translates to:
  /// **'高清'**
  String get windowStreamQualityHigh;

  /// No description provided for @windowStreamQualityBest.
  ///
  /// In zh, this message translates to:
  /// **'超清'**
  String get windowStreamQualityBest;

  /// No description provided for @windowStreamQualityHint.
  ///
  /// In zh, this message translates to:
  /// **'越高越清晰，也越占网络'**
  String get windowStreamQualityHint;

  /// No description provided for @windowStreamStreaming.
  ///
  /// In zh, this message translates to:
  /// **'流转中'**
  String get windowStreamStreaming;

  /// No description provided for @windowStreamCloseWindow.
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口'**
  String get windowStreamCloseWindow;

  /// No description provided for @windowStreamCloseFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法关闭此窗口'**
  String get windowStreamCloseFailed;

  /// No description provided for @windowStreamOfferIgnore.
  ///
  /// In zh, this message translates to:
  /// **'忽略'**
  String get windowStreamOfferIgnore;

  /// No description provided for @deviceDetailsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设备详情'**
  String get deviceDetailsTitle;

  /// No description provided for @deviceFeaturesSection.
  ///
  /// In zh, this message translates to:
  /// **'功能'**
  String get deviceFeaturesSection;

  /// No description provided for @deviceFeatureNeedsConnection.
  ///
  /// In zh, this message translates to:
  /// **'连接后可用'**
  String get deviceFeatureNeedsConnection;

  /// No description provided for @windowStreamSwitcherRotate.
  ///
  /// In zh, this message translates to:
  /// **'旋转'**
  String get windowStreamSwitcherRotate;

  /// No description provided for @remoteFilesCopyStarting.
  ///
  /// In zh, this message translates to:
  /// **'正在准备…'**
  String get remoteFilesCopyStarting;

  /// No description provided for @remoteFilesCopyItems.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个项目'**
  String remoteFilesCopyItems(int count);

  /// No description provided for @remoteFilesCopyToDevice.
  ///
  /// In zh, this message translates to:
  /// **'复制到 {device} 的“{folder}”'**
  String remoteFilesCopyToDevice(String device, String folder);

  /// No description provided for @remoteFilesFinder.
  ///
  /// In zh, this message translates to:
  /// **'访达'**
  String get remoteFilesFinder;

  /// No description provided for @remoteFilesExplorer.
  ///
  /// In zh, this message translates to:
  /// **'文件资源管理器'**
  String get remoteFilesExplorer;

  /// No description provided for @remoteFilesFileManager.
  ///
  /// In zh, this message translates to:
  /// **'文件管理器'**
  String get remoteFilesFileManager;

  /// No description provided for @remoteFilesMountTooOld.
  ///
  /// In zh, this message translates to:
  /// **'{device} 上的 Whisper 需要更新，才能挂载它共享的目录'**
  String remoteFilesMountTooOld(String device);

  /// No description provided for @remoteFilesMountDenied.
  ///
  /// In zh, this message translates to:
  /// **'{device} 未允许挂载它共享的目录'**
  String remoteFilesMountDenied(String device);

  /// No description provided for @remoteFilesMountFailed.
  ///
  /// In zh, this message translates to:
  /// **'{app}没能挂载 {device} 共享的目录'**
  String remoteFilesMountFailed(String app, String device);

  /// No description provided for @remoteFilesMountNeedsFuse.
  ///
  /// In zh, this message translates to:
  /// **'要挂载其他设备共享的目录，需要先安装 fuse3'**
  String get remoteFilesMountNeedsFuse;

  /// No description provided for @remoteFilesCopyFromDevice.
  ///
  /// In zh, this message translates to:
  /// **'从 {device} 复制到“{folder}”'**
  String remoteFilesCopyFromDevice(String device, String folder);

  /// No description provided for @remoteFilesCopyLeft.
  ///
  /// In zh, this message translates to:
  /// **'剩余 {time}'**
  String remoteFilesCopyLeft(String time);

  /// No description provided for @remoteFilesSeconds.
  ///
  /// In zh, this message translates to:
  /// **'{count} 秒'**
  String remoteFilesSeconds(int count);

  /// No description provided for @remoteFilesMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{count} 分钟'**
  String remoteFilesMinutes(int count);

  /// No description provided for @remoteFilesHours.
  ///
  /// In zh, this message translates to:
  /// **'{count} 小时'**
  String remoteFilesHours(int count);

  /// No description provided for @remoteFilesCopyItemsDone.
  ///
  /// In zh, this message translates to:
  /// **'{done}/{total} 项'**
  String remoteFilesCopyItemsDone(int done, int total);

  /// No description provided for @remoteFilesCopyFilesMoved.
  ///
  /// In zh, this message translates to:
  /// **'已传 {count} 个文件'**
  String remoteFilesCopyFilesMoved(int count);

  /// No description provided for @remoteFilesCopyWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待 {device} 重新连接…'**
  String remoteFilesCopyWaiting(String device);

  /// No description provided for @remoteFilesCopyPaused.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get remoteFilesCopyPaused;

  /// No description provided for @remoteFilesCopyFailedShort.
  ///
  /// In zh, this message translates to:
  /// **'复制失败'**
  String get remoteFilesCopyFailedShort;

  /// No description provided for @remoteFilesCopyCanceledShort.
  ///
  /// In zh, this message translates to:
  /// **'已停止'**
  String get remoteFilesCopyCanceledShort;

  /// No description provided for @remoteFilesCopyDoneShort.
  ///
  /// In zh, this message translates to:
  /// **'已复制'**
  String get remoteFilesCopyDoneShort;

  /// No description provided for @remoteFilesCopyResume.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get remoteFilesCopyResume;

  /// No description provided for @remoteFilesCopyRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get remoteFilesCopyRetry;

  /// No description provided for @remoteFilesCopyStop.
  ///
  /// In zh, this message translates to:
  /// **'停止复制'**
  String get remoteFilesCopyStop;

  /// No description provided for @remoteFilesCopyShowAll.
  ///
  /// In zh, this message translates to:
  /// **'查看全部传输'**
  String get remoteFilesCopyShowAll;

  /// No description provided for @remoteFilesCopyAlready.
  ///
  /// In zh, this message translates to:
  /// **'这些项目正在复制到这里'**
  String get remoteFilesCopyAlready;

  /// No description provided for @remoteFilesTransfers.
  ///
  /// In zh, this message translates to:
  /// **'传输'**
  String get remoteFilesTransfers;

  /// No description provided for @remoteFilesTransfersEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有传输记录'**
  String get remoteFilesTransfersEmpty;

  /// No description provided for @remoteFilesTransfersClear.
  ///
  /// In zh, this message translates to:
  /// **'清除已结束'**
  String get remoteFilesTransfersClear;

  /// No description provided for @remoteFilesTransfersActive.
  ///
  /// In zh, this message translates to:
  /// **'进行中'**
  String get remoteFilesTransfersActive;

  /// No description provided for @remoteFilesTransfersRecent.
  ///
  /// In zh, this message translates to:
  /// **'已结束'**
  String get remoteFilesTransfersRecent;

  /// No description provided for @remoteFilesCopyRemove.
  ///
  /// In zh, this message translates to:
  /// **'从列表中移除'**
  String get remoteFilesCopyRemove;

  /// No description provided for @remoteFilesCopyReveal.
  ///
  /// In zh, this message translates to:
  /// **'在文件中显示'**
  String get remoteFilesCopyReveal;

  /// No description provided for @remoteFilesDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'永久删除 {count} 个项目？'**
  String remoteFilesDeleteTitle(int count);

  /// No description provided for @remoteFilesDeleteDetail.
  ///
  /// In zh, this message translates to:
  /// **'{device} 没有废纸篓，删除后无法恢复。'**
  String remoteFilesDeleteDetail(String device);

  /// No description provided for @remoteFilesAndMore.
  ///
  /// In zh, this message translates to:
  /// **'还有 {count} 项'**
  String remoteFilesAndMore(int count);

  /// Toast when the same files are pasted into the same folder again right after a copy finished
  ///
  /// In zh, this message translates to:
  /// **'刚刚已复制'**
  String get remoteFilesCopyJustDone;

  /// Window stream: the source desktop is locked; shown on the viewing device.
  ///
  /// In zh, this message translates to:
  /// **'{device} 已锁屏，解锁后才能流转窗口'**
  String windowStreamHostLocked(String device);

  /// Window stream: a Mac source lacks the Screen Recording permission; tells the viewer what to do on the Mac.
  ///
  /// In zh, this message translates to:
  /// **'{device} 未允许 Whisper 录屏，请在该 Mac 的“系统设置 › 隐私与安全性 › 录屏与系统录音”中开启'**
  String windowStreamHostPermissionMac(String device);

  /// Window stream: a Windows or Linux source refused screen capture (privacy setting).
  ///
  /// In zh, this message translates to:
  /// **'{device} 不允许 Whisper 录制窗口，请在隐私设置中允许后重试'**
  String windowStreamHostPermission(String device);

  /// Window stream: a Linux (GNOME) source's Whisper Shell helper is not active yet; it becomes active after logging out and in once.
  ///
  /// In zh, this message translates to:
  /// **'请在 {device} 上注销并重新登录，之后才能流转窗口'**
  String windowStreamHostHelper(String device);

  /// Window stream: a Linux source runs a desktop other than GNOME or KDE Plasma on Wayland (X11, others), or KWin refused Whisper its screencast protocols.
  ///
  /// In zh, this message translates to:
  /// **'{device} 的桌面不支持流转窗口，需要 GNOME 或 KDE Plasma（Wayland）'**
  String windowStreamHostDesktopUnsupported(String device);

  /// Window stream: a Windows source's window belongs to an elevated (administrator) process.
  ///
  /// In zh, this message translates to:
  /// **'此窗口以管理员身份运行，无法流转。请在 {device} 上以普通身份重新打开'**
  String windowStreamHostElevated(String device);

  /// Window stream: the window excludes itself from screen capture (DRM, password managers).
  ///
  /// In zh, this message translates to:
  /// **'这个窗口不允许录屏，无法在这里显示'**
  String get windowStreamHostProtected;

  /// Window stream: the source could not open a video encoder.
  ///
  /// In zh, this message translates to:
  /// **'{device} 画面编码失败，请稍后重试'**
  String windowStreamHostEncoder(String device);

  /// Window stream: a Linux source's FFmpeg has no usable H.264 encoder (or FFmpeg is missing).
  ///
  /// In zh, this message translates to:
  /// **'{device} 缺少 H.264 编码器，请安装 FFmpeg 以及 x264 或 openh264'**
  String windowStreamHostEncoderLinux(String device);

  /// Window stream: the source has no usable capture backend (generic).
  ///
  /// In zh, this message translates to:
  /// **'{device} 暂不支持流转窗口，请更新 Whisper'**
  String windowStreamHostUnsupported(String device);

  /// Window stream: a Windows source lacks Windows Graphics Capture.
  ///
  /// In zh, this message translates to:
  /// **'{device} 需要 Windows 10（1903）或更新的系统才能流转窗口'**
  String windowStreamHostUnsupportedWindows(String device);

  /// Window stream: a Mac source is older than macOS 12.3 (no ScreenCaptureKit).
  ///
  /// In zh, this message translates to:
  /// **'{device} 需要 macOS 12.3 或更新的系统才能流转窗口'**
  String windowStreamHostUnsupportedMac(String device);

  /// Window stream: stands in for {device} when the source's name is unknown (lower case; the sentence start is capitalised in code).
  ///
  /// In zh, this message translates to:
  /// **'该设备'**
  String get windowStreamThatDevice;

  /// File browser: a Windows drive with a volume label, e.g. "Data (D:)".
  ///
  /// In zh, this message translates to:
  /// **'{name} ({drive}:)'**
  String remoteFilesPlaceDrive(String name, String drive);

  /// File browser: a Windows drive without a volume label, as Explorer names it.
  ///
  /// In zh, this message translates to:
  /// **'本地磁盘 ({drive}:)'**
  String remoteFilesPlaceLocalDisk(String drive);

  /// File browser: a removable Windows drive without a volume label.
  ///
  /// In zh, this message translates to:
  /// **'U 盘 ({drive}:)'**
  String remoteFilesPlaceRemovableDisk(String drive);

  /// File browser: an iPhone's or iPad's root, the app's own Documents folder (Files › On My iPhone › Whisper).
  ///
  /// In zh, this message translates to:
  /// **'Whisper 文件夹'**
  String get remoteFilesPlaceAppFolder;

  /// Island: this phone, acting as a speaker for another device, is paused
  ///
  /// In zh, this message translates to:
  /// **'已暂停播放'**
  String get islandAudioPaused;

  /// Island: speaker playback is starting or resuming
  ///
  /// In zh, this message translates to:
  /// **'正在连接…'**
  String get islandAudioStarting;

  /// Island: speaker playback ended (shown for a moment)
  ///
  /// In zh, this message translates to:
  /// **'已断开'**
  String get islandAudioEnded;

  /// Island: this phone's apps are shown on another device
  ///
  /// In zh, this message translates to:
  /// **'正在流转到 {device}'**
  String islandStreamedTitle(String device);

  /// Island: under 'Streaming to {device}'
  ///
  /// In zh, this message translates to:
  /// **'{count} 个窗口正在该设备上显示'**
  String islandStreamedWindows(int count);

  /// Island button: stop streaming this phone's apps (same as the notification's button)
  ///
  /// In zh, this message translates to:
  /// **'停止流转'**
  String get islandStreamedStop;

  /// Island: waiting for the streamed windows to go back
  ///
  /// In zh, this message translates to:
  /// **'正在停止…'**
  String get islandStreamedStopping;

  /// Island: streaming of this phone stopped (shown for a moment)
  ///
  /// In zh, this message translates to:
  /// **'流转已结束'**
  String get islandStreamedEnded;

  /// Island: stands in for the viewer's name when it is not known
  ///
  /// In zh, this message translates to:
  /// **'另一台设备'**
  String get islandStreamedOtherDevice;

  /// Island card: more activities than are listed
  ///
  /// In zh, this message translates to:
  /// **'还有 {count} 项'**
  String islandMore(int count);

  /// Screen-reader hint on the small island
  ///
  /// In zh, this message translates to:
  /// **'轻点展开，向上轻扫收起'**
  String get islandHint;

  /// File manager menu item / toolbar tooltip that opens the share-link sheet for the selected local items
  ///
  /// In zh, this message translates to:
  /// **'创建共享链接…'**
  String get shareLinkMenuCreate;

  /// Name of a share link made of several files and folders (shown on the web page and used for the zip)
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, other{{count} 个项目}}'**
  String shareLinkDefaultName(int count);

  /// Label of the field for the path part of the link, e.g. the 'k7qm' in http://host:port/k7qm
  ///
  /// In zh, this message translates to:
  /// **'链接后缀'**
  String get shareLinkRoute;

  /// Label of the optional password field; also the placeholder of the password box on the web page
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get shareLinkPassword;

  /// Error under the route field
  ///
  /// In zh, this message translates to:
  /// **'此后缀已被其他链接使用'**
  String get shareLinkRouteTaken;

  /// Error under the route field
  ///
  /// In zh, this message translates to:
  /// **'后缀需 2–32 个字符，只能使用小写字母、数字、- 和 _'**
  String get shareLinkRouteInvalid;

  /// Error under the route field when the user typed a reserved word such as zip
  ///
  /// In zh, this message translates to:
  /// **'此后缀不可用，请更换'**
  String get shareLinkRouteReserved;

  /// Error when the selected files were moved or deleted before the link was created
  ///
  /// In zh, this message translates to:
  /// **'要共享的文件已经不在了'**
  String get shareLinkItemsMissing;

  /// Generic error when creating a share link fails
  ///
  /// In zh, this message translates to:
  /// **'创建链接失败'**
  String get shareLinkCreateFailed;

  /// Button / tooltip that copies the link address
  ///
  /// In zh, this message translates to:
  /// **'复制链接'**
  String get shareLinkCopy;

  /// Badge / tooltip for a link that needs a password
  ///
  /// In zh, this message translates to:
  /// **'有密码'**
  String get shareLinkPasswordProtected;

  /// Sidebar row and title of the page that manages share links
  ///
  /// In zh, this message translates to:
  /// **'共享链接'**
  String get shareLinksTitle;

  /// Name of the switch that turns the HTTP file server for share links on or off
  ///
  /// In zh, this message translates to:
  /// **'文件服务'**
  String get shareLinksService;

  /// File server status
  ///
  /// In zh, this message translates to:
  /// **'正在运行，端口 {port}'**
  String shareLinksServiceRunning(String port);

  /// File server status when it is switched on but no link is enabled
  ///
  /// In zh, this message translates to:
  /// **'没有开启的链接'**
  String get shareLinksServiceIdle;

  /// File server status when switched off
  ///
  /// In zh, this message translates to:
  /// **'已关闭，链接暂时无法打开'**
  String get shareLinksServiceOff;

  /// File server status
  ///
  /// In zh, this message translates to:
  /// **'正在启动…'**
  String get shareLinksServiceStarting;

  /// File server status when no port could be opened
  ///
  /// In zh, this message translates to:
  /// **'端口 {from}–{to} 都被占用了'**
  String shareLinksServicePortsBusy(String from, String to);

  /// File server status when it failed to start for another reason
  ///
  /// In zh, this message translates to:
  /// **'启动失败'**
  String get shareLinksServiceFailed;

  /// Status of a share link
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get shareLinkStatusOn;

  /// Status of a share link
  ///
  /// In zh, this message translates to:
  /// **'已关闭'**
  String get shareLinkStatusOff;

  /// Status of a share link whose files were all moved or deleted
  ///
  /// In zh, this message translates to:
  /// **'文件已移动或删除'**
  String get shareLinkStatusMissing;

  /// Status of a share link when some of its files were moved or deleted
  ///
  /// In zh, this message translates to:
  /// **'部分文件已移动或删除'**
  String get shareLinkStatusPartlyMissing;

  /// How many times the link's pages were opened
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, other{{count} 次访问}}'**
  String shareLinkVisits(int count);

  /// Button / tooltip that shows the link's QR code
  ///
  /// In zh, this message translates to:
  /// **'二维码'**
  String get shareLinkQr;

  /// Tooltip / semantics of a link's switch
  ///
  /// In zh, this message translates to:
  /// **'开启链接'**
  String get shareLinkTurnOn;

  /// Tooltip / semantics of a link's switch
  ///
  /// In zh, this message translates to:
  /// **'关闭链接'**
  String get shareLinkTurnOff;

  /// Tooltip of a link's delete button
  ///
  /// In zh, this message translates to:
  /// **'删除链接'**
  String get shareLinkDelete;

  /// Delete confirmation title
  ///
  /// In zh, this message translates to:
  /// **'删除这个共享链接？'**
  String get shareLinkDeleteTitle;

  /// Delete confirmation body
  ///
  /// In zh, this message translates to:
  /// **'这个地址会马上失效，本机上的文件不受影响。'**
  String get shareLinkDeleteDetail;

  /// Empty state title
  ///
  /// In zh, this message translates to:
  /// **'没有共享链接'**
  String get shareLinksEmpty;

  /// Empty state detail on desktop
  ///
  /// In zh, this message translates to:
  /// **'在本机的文件或文件夹上右键，选“创建共享链接…”。也可以先选好多个再右键。'**
  String get shareLinksEmptyDetailDesktop;

  /// Empty state detail on phones
  ///
  /// In zh, this message translates to:
  /// **'在本机的文件或文件夹上长按，选“创建共享链接…”。也可以多选后从底部选。'**
  String get shareLinksEmptyDetailPhone;

  /// Web page: main button of a shared file
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get shareWebDownload;

  /// Web page: opens a previewable file (picture, movie, PDF…) in the browser
  ///
  /// In zh, this message translates to:
  /// **'在浏览器中打开'**
  String get shareWebOpen;

  /// Web page: downloads everything shown as one zip
  ///
  /// In zh, this message translates to:
  /// **'全部下载（.zip）'**
  String get shareWebDownloadAll;

  /// Web page: how many items a folder holds
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, other{{count} 项}}'**
  String shareWebItemCount(int count);

  /// Web page
  ///
  /// In zh, this message translates to:
  /// **'空文件夹'**
  String get shareWebEmptyFolder;

  /// Web page for an unknown or switched-off link
  ///
  /// In zh, this message translates to:
  /// **'无法打开此链接'**
  String get shareWebNotFoundTitle;

  /// Web page for an unknown or switched-off link
  ///
  /// In zh, this message translates to:
  /// **'链接可能已关闭或地址有误，请联系分享者确认。'**
  String get shareWebNotFoundDetail;

  /// Web page when a shared file was moved or deleted
  ///
  /// In zh, this message translates to:
  /// **'文件已移动或删除'**
  String get shareWebMissingTitle;

  /// Web page when a shared file was moved or deleted
  ///
  /// In zh, this message translates to:
  /// **'请联系分享者确认。'**
  String get shareWebMissingDetail;

  /// Web page: link from an error page to the link's first page
  ///
  /// In zh, this message translates to:
  /// **'回到共享内容'**
  String get shareWebBack;

  /// Web page title for a password-protected link
  ///
  /// In zh, this message translates to:
  /// **'需要密码'**
  String get shareWebPasswordTitle;

  /// Web page for a password-protected link
  ///
  /// In zh, this message translates to:
  /// **'这个共享链接设置了密码。'**
  String get shareWebPasswordDetail;

  /// Web page: submit button of the password form
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get shareWebContinue;

  /// Web page: error after a wrong password
  ///
  /// In zh, this message translates to:
  /// **'密码错误，请重试'**
  String get shareWebPasswordWrong;

  /// Web page when a client is rate-limited
  ///
  /// In zh, this message translates to:
  /// **'尝试次数太多'**
  String get shareWebTooManyTitle;

  /// Web page when a client is rate-limited
  ///
  /// In zh, this message translates to:
  /// **'请 1 分钟后重试。'**
  String get shareWebTooManyDetail;

  /// Web page for an unexpected server error
  ///
  /// In zh, this message translates to:
  /// **'加载失败'**
  String get shareWebErrorTitle;

  /// Web page for an unexpected server error
  ///
  /// In zh, this message translates to:
  /// **'请稍后重试。'**
  String get shareWebErrorDetail;

  /// Overlay message for a streamed window on Linux when no H.264 decoder can be loaded (native WSN_WINDOW_DECODE_ERROR with a = 1). Dart should set it with wsn_surface_set_visual(WSN_VISUAL_ERROR, message).
  ///
  /// In zh, this message translates to:
  /// **'无法显示画面：本机缺少 FFmpeg 视频解码库'**
  String get windowStreamDecoderMissing;

  /// Tooltip and accessibility label of the volume button in a streamed window (desktop).
  ///
  /// In zh, this message translates to:
  /// **'音量'**
  String get windowStreamVolume;

  /// Mute toggle in a streamed window's volume control.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get windowStreamMute;

  /// Unmute toggle in a streamed window's volume control.
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get windowStreamUnmute;

  /// Overlay in a streamed window when the same window was opened on another device (a window is shown in one place at a time); the window then closes.
  ///
  /// In zh, this message translates to:
  /// **'这个窗口已在另一台设备上打开'**
  String get windowStreamMovedAway;

  /// Under a window card in Flow: the window is shown on another device right now; opening it here moves it here.
  ///
  /// In zh, this message translates to:
  /// **'正在 {device} 上显示'**
  String flowTaskOpenOn(String device);

  /// Linux (GNOME) settings row title: the GNOME Shell extension that lets other devices show this computer's windows.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转组件'**
  String get gnomeHelperTitle;

  /// Linux settings row subtitle: why the helper exists and that the first install needs one logout/login.
  ///
  /// In zh, this message translates to:
  /// **'其他设备流转本机窗口需要一个 GNOME 小组件，首次安装后要注销并重新登录一次'**
  String get gnomeHelperHint;

  /// Linux settings row subtitle while the helper is being installed.
  ///
  /// In zh, this message translates to:
  /// **'正在安装…'**
  String get gnomeHelperWorking;

  /// Status label (with a green dot): the helper is running.
  ///
  /// In zh, this message translates to:
  /// **'已就绪'**
  String get gnomeHelperReady;

  /// Status label: the helper has never been installed.
  ///
  /// In zh, this message translates to:
  /// **'未安装'**
  String get gnomeHelperNotInstalled;

  /// Status label: installed, takes effect after logging out and back in.
  ///
  /// In zh, this message translates to:
  /// **'需重新登录'**
  String get gnomeHelperNeedsRelogin;

  /// Status label: an older helper is installed; this Whisper brings a newer one.
  ///
  /// In zh, this message translates to:
  /// **'需要更新'**
  String get gnomeHelperOutdated;

  /// Status label: the helper was switched off in GNOME's Extensions app.
  ///
  /// In zh, this message translates to:
  /// **'已停用'**
  String get gnomeHelperDisabled;

  /// Status label: all GNOME user extensions are switched off.
  ///
  /// In zh, this message translates to:
  /// **'扩展已关闭'**
  String get gnomeHelperExtensionsOff;

  /// Confirmation dialog before installing the helper.
  ///
  /// In zh, this message translates to:
  /// **'将安装一个 GNOME 扩展，用于在后台运行被流转的窗口。安装后需要注销并重新登录。'**
  String get gnomeHelperInstallDesc;

  /// Confirmation dialog before updating the helper.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转组件有新版本，更新后需要注销并重新登录。'**
  String get gnomeHelperUpdateDesc;

  /// Dialog when the helper waits for a new login; the confirm button logs out (GNOME asks again).
  ///
  /// In zh, this message translates to:
  /// **'组件已安装，重新登录后生效。注销前请保存其他应用的内容。'**
  String get gnomeHelperReloginDesc;

  /// Dialog when the helper was switched off in GNOME Extensions.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转组件已在 GNOME 扩展中关闭，打开后其他设备才能流转本机窗口。'**
  String get gnomeHelperDisabledDesc;

  /// Dialog when all GNOME extensions are off; confirming turns user extensions back on.
  ///
  /// In zh, this message translates to:
  /// **'GNOME 扩展已全部关闭，打开后窗口流转组件才能运行，其他扩展也会一起打开。'**
  String get gnomeHelperExtensionsOffDesc;

  /// Dialog when the helper is running (information only).
  ///
  /// In zh, this message translates to:
  /// **'窗口流转组件正在运行。'**
  String get gnomeHelperReadyDesc;

  /// Button: install the helper.
  ///
  /// In zh, this message translates to:
  /// **'安装'**
  String get gnomeHelperInstall;

  /// Button: update the helper.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get gnomeHelperUpdate;

  /// Button: log out of the desktop session now (GNOME shows its own confirmation).
  ///
  /// In zh, this message translates to:
  /// **'注销…'**
  String get gnomeHelperLogOut;

  /// Button: dismiss the dialog without doing anything.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get gnomeHelperLater;

  /// Button: turn the helper back on.
  ///
  /// In zh, this message translates to:
  /// **'打开'**
  String get gnomeHelperTurnOn;

  /// Button: turn GNOME user extensions back on.
  ///
  /// In zh, this message translates to:
  /// **'打开扩展'**
  String get gnomeHelperTurnOnExtensions;

  /// Button: close an information dialog.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get gnomeHelperDone;

  /// Toast after installing: log out and back in to finish.
  ///
  /// In zh, this message translates to:
  /// **'已安装。注销并重新登录后即可使用'**
  String get gnomeHelperInstalled;

  /// Toast when installing or enabling the helper failed.
  ///
  /// In zh, this message translates to:
  /// **'无法安装窗口流转组件'**
  String get gnomeHelperFailed;

  /// Settings switch: whether trusted devices may open and control this computer's windows (window flow source)
  ///
  /// In zh, this message translates to:
  /// **'允许查看和操作本机窗口'**
  String get windowStreamShareSetting;

  /// Device page switch: this device may browse my files without asking each time. Turning it off takes back an earlier "Always allow".
  ///
  /// In zh, this message translates to:
  /// **'始终允许浏览我共享的目录'**
  String get deviceFilesAlwaysAllowed;

  /// No description provided for @deviceMountHere.
  ///
  /// In zh, this message translates to:
  /// **'挂载 {device} 共享的目录'**
  String deviceMountHere(String device);

  /// Toast after closing a window from the recents: the window stayed open on its device (for example a save prompt).
  ///
  /// In zh, this message translates to:
  /// **'“{app}”还没有关闭，可能在问你是否保存'**
  String windowStreamCloseStillOpen(String app);

  /// Toast action: open the window that did not close, to answer its prompt.
  ///
  /// In zh, this message translates to:
  /// **'打开窗口'**
  String get windowStreamCloseShow;

  /// Accessibility label of a recents card whose window is being closed.
  ///
  /// In zh, this message translates to:
  /// **'正在关闭'**
  String get windowStreamClosing;

  /// Web page header: which device shares the files
  ///
  /// In zh, this message translates to:
  /// **'来自 {device}'**
  String shareWebFrom(String device);

  /// Under a text preview that was cut short; size is like 32 KB
  ///
  /// In zh, this message translates to:
  /// **'只显示了前 {size}，下载后可查看全部内容。'**
  String shareWebPreviewTruncated(String size);

  /// Web page: link to the previous file in the folder
  ///
  /// In zh, this message translates to:
  /// **'上一个'**
  String get shareWebPrevious;

  /// Web page: link to the next file in the folder
  ///
  /// In zh, this message translates to:
  /// **'下一个'**
  String get shareWebNext;

  /// Row label for this device's network address in the share link details
  ///
  /// In zh, this message translates to:
  /// **'地址'**
  String get shareLinkAddress;

  /// Android page title: the on-phone service that lets other devices view and control this phone's apps.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转服务'**
  String get androidWindowServiceTitle;

  /// Android window flow service status: the agent is running and reachable.
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get androidWindowServiceRunning;

  /// Android window flow service subtitle when running: what it enables.
  ///
  /// In zh, this message translates to:
  /// **'你配对过的设备现在可以查看和操作本机应用'**
  String get androidWindowServiceRunningHint;

  /// Android window flow service status: set up before, but the agent is not running now (e.g. after a reboot).
  ///
  /// In zh, this message translates to:
  /// **'未运行'**
  String get androidWindowServiceStopped;

  /// Android window flow service subtitle when stopped but already set up once.
  ///
  /// In zh, this message translates to:
  /// **'打开无线调试后，点下面的开启，不需要电脑'**
  String get androidWindowServiceStoppedHint;

  /// Android window flow service status: never set up on this phone.
  ///
  /// In zh, this message translates to:
  /// **'未设置'**
  String get androidWindowServiceNeedsSetup;

  /// Android window flow service subtitle when not set up: what the feature does.
  ///
  /// In zh, this message translates to:
  /// **'开启后，配对过的设备可以查看和操作本机应用，不需要电脑'**
  String get androidWindowServiceNeedsSetupHint;

  /// Android window flow service primary button: start the service.
  ///
  /// In zh, this message translates to:
  /// **'开启服务'**
  String get androidWindowServiceStart;

  /// Android window flow service button: stop the running service.
  ///
  /// In zh, this message translates to:
  /// **'停止服务'**
  String get androidWindowServiceStop;

  /// Android window flow setup section header: the steps only needed once.
  ///
  /// In zh, this message translates to:
  /// **'一次性设置'**
  String get androidWindowServiceHowTitle;

  /// Android setup step 1 title.
  ///
  /// In zh, this message translates to:
  /// **'打开开发者选项'**
  String get androidWindowServiceStep1;

  /// Android setup step 1 subtitle.
  ///
  /// In zh, this message translates to:
  /// **'在“关于手机”里连续点击“版本号”7 次'**
  String get androidWindowServiceStep1Hint;

  /// Android setup step 1 button: deep link to device info settings.
  ///
  /// In zh, this message translates to:
  /// **'打开“关于手机”'**
  String get androidWindowServiceStep1Action;

  /// Android setup step 2 title.
  ///
  /// In zh, this message translates to:
  /// **'打开无线调试'**
  String get androidWindowServiceStep2;

  /// Android setup step 2 subtitle.
  ///
  /// In zh, this message translates to:
  /// **'点这里进入“开发者选项”，打开“无线调试”，再点“使用配对码配对设备”。别离开配对码页面：下拉通知栏，展开 Whisper 的通知，在里面填配对码'**
  String get androidWindowServiceStep2Hint;

  /// Android setup step 2 button: deep link to development settings.
  ///
  /// In zh, this message translates to:
  /// **'打开“开发者选项”'**
  String get androidWindowServiceStep2Action;

  /// Android setup step 3 title: the 6-digit Wireless debugging pairing code.
  ///
  /// In zh, this message translates to:
  /// **'输入配对码'**
  String get androidWindowServiceStep3;

  /// Android setup step 3 subtitle.
  ///
  /// In zh, this message translates to:
  /// **'也可以分屏后填在这里'**
  String get androidWindowServiceStep3Hint;

  /// Android setup pairing-code text field label.
  ///
  /// In zh, this message translates to:
  /// **'配对码'**
  String get androidWindowServicePairingCode;

  /// Android setup button: submit the pairing code, pair, and start the service.
  ///
  /// In zh, this message translates to:
  /// **'配对并开启'**
  String get androidWindowServicePair;

  /// Android setup status while pairing with the phone's own adb.
  ///
  /// In zh, this message translates to:
  /// **'正在配对…'**
  String get androidWindowServicePairing;

  /// Android window flow service status while the agent starts.
  ///
  /// In zh, this message translates to:
  /// **'正在开启…'**
  String get androidWindowServiceStarting;

  /// Android window flow service toggle: let Whisper restart the service by itself after the phone reboots.
  ///
  /// In zh, this message translates to:
  /// **'打开 Whisper 时自动开启'**
  String get androidWindowServiceAutoStart;

  /// Android window flow service auto-start toggle subtitle, stating the security trade-off.
  ///
  /// In zh, this message translates to:
  /// **'手机重启后服务会停止。打开这项后，Whisper 启动或有设备来查看时会自己打开无线调试、开启服务，再把无线调试关上。这需要授予 Whisper 一项系统权限，随时可以在这里关闭'**
  String get androidWindowServiceAutoStartHint;

  /// Toast after the service starts.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转服务已开启'**
  String get androidWindowServiceStarted;

  /// Toast after the service stops.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转服务已停止'**
  String get androidWindowServiceStopped2;

  /// Toast when the self-start fails.
  ///
  /// In zh, this message translates to:
  /// **'服务没有开启，请再试一次'**
  String get androidWindowServiceStartFailed;

  /// Toast when pairing with the pairing code fails.
  ///
  /// In zh, this message translates to:
  /// **'配对失败，请核对配对码后重试'**
  String get androidWindowServicePairFailed;

  /// Settings row title linking to the Android window flow service page.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转服务'**
  String get androidWindowServiceEntryTitle;

  /// Android window flow service hint shown when the phone cannot start the agent by itself (no bundled pairing): use a computer once.
  ///
  /// In zh, this message translates to:
  /// **'这台手机的系统低于 Android 12，不能自己开启。把它连接一次装有 adb 和 Whisper 的电脑即可'**
  String get androidWindowServiceComputerHint;

  /// Shown above an Android phone's (empty) window list on another device when the phone's window-flow service is not running.
  ///
  /// In zh, this message translates to:
  /// **'在 {device} 上打开 Whisper，到“设置 → 窗口流转服务”里开启服务'**
  String windowStreamPhoneServiceOff(String device);

  /// File browser: the other device was asked to allow browsing, but nobody answered there within a minute.
  ///
  /// In zh, this message translates to:
  /// **'{device} 没有回应'**
  String remoteFilesNoAnswer(String device);

  /// File browser: under remoteFilesNoAnswer.
  ///
  /// In zh, this message translates to:
  /// **'请求已过期，请确认对方在设备旁后重试。'**
  String get remoteFilesNoAnswerDetail;

  /// File browser: another device whose files have not been allowed in this window yet (not asked, or the user stopped waiting); a button asks.
  ///
  /// In zh, this message translates to:
  /// **'浏览 {device} 共享的目录需要对方允许'**
  String remoteFilesNotAsked(String device);

  /// Device page switch under 'Always allow browsing my files'. Off, this device may open and copy my files but not create, rename, delete or change them, in its file browser or where it mounts them.
  ///
  /// In zh, this message translates to:
  /// **'允许修改我共享的目录'**
  String get deviceFilesAllowChanges;

  /// Toast when trying to change files on a device whose user allows reading only.
  ///
  /// In zh, this message translates to:
  /// **'{device} 不允许修改它共享的目录'**
  String remoteFilesReadOnlyHost(String device);

  /// Android settings row: the island drawn over other apps while Whisper is in the background
  ///
  /// In zh, this message translates to:
  /// **'后台悬浮提示'**
  String get islandOverlay;

  /// Status of the background island: the permission is given
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get islandOverlayOn;

  /// Status of the background island: the permission is not given
  ///
  /// In zh, this message translates to:
  /// **'未开启'**
  String get islandOverlayOff;

  /// Button on the card of the island over other apps: stops the transfers under way
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get islandOverlayStop;

  /// Button on the card of the island over other apps: brings Whisper to the front
  ///
  /// In zh, this message translates to:
  /// **'打开 Whisper'**
  String get islandOverlayOpen;

  /// Card of the island over other apps: files coming from this device
  ///
  /// In zh, this message translates to:
  /// **'来自 {device}'**
  String islandOverlayFrom(String device);

  /// Card of the island over other apps: files going to this device
  ///
  /// In zh, this message translates to:
  /// **'发送到 {device}'**
  String islandOverlayTo(String device);

  /// No description provided for @shellRowConnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在连接…'**
  String get shellRowConnecting;

  /// No description provided for @shellRowNearbyUnpaired.
  ///
  /// In zh, this message translates to:
  /// **'在附近 · 可以配对'**
  String get shellRowNearbyUnpaired;

  /// No description provided for @shellRowNearby.
  ///
  /// In zh, this message translates to:
  /// **'在附近'**
  String get shellRowNearby;

  /// No description provided for @shellRowOffline.
  ///
  /// In zh, this message translates to:
  /// **'离线'**
  String get shellRowOffline;

  /// No description provided for @shellRowOfflineSince.
  ///
  /// In zh, this message translates to:
  /// **'离线 · {time}'**
  String shellRowOfflineSince(String time);

  /// No description provided for @shellRowSoundHere.
  ///
  /// In zh, this message translates to:
  /// **'正在本机播放'**
  String get shellRowSoundHere;

  /// No description provided for @shellRowControllingThis.
  ///
  /// In zh, this message translates to:
  /// **'正在控制本机'**
  String get shellRowControllingThis;

  /// No description provided for @shellRowPointerThere.
  ///
  /// In zh, this message translates to:
  /// **'正在控制该设备'**
  String get shellRowPointerThere;

  /// No description provided for @shellRowPlayingOurs.
  ///
  /// In zh, this message translates to:
  /// **'正在播放本机声音'**
  String get shellRowPlayingOurs;

  /// No description provided for @shellRowWindows.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个窗口'**
  String shellRowWindows(int count);

  /// No description provided for @shellTabChat.
  ///
  /// In zh, this message translates to:
  /// **'对话'**
  String get shellTabChat;

  /// No description provided for @shellTabFiles.
  ///
  /// In zh, this message translates to:
  /// **'文件'**
  String get shellTabFiles;

  /// No description provided for @shellTabApps.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get shellTabApps;

  /// No description provided for @shellDeviceInfo.
  ///
  /// In zh, this message translates to:
  /// **'设备信息'**
  String get shellDeviceInfo;

  /// No description provided for @shellSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get shellSearch;

  /// No description provided for @shellAddDevice.
  ///
  /// In zh, this message translates to:
  /// **'连接新设备'**
  String get shellAddDevice;

  /// No description provided for @shellSound.
  ///
  /// In zh, this message translates to:
  /// **'声音'**
  String get shellSound;

  /// No description provided for @shellInput.
  ///
  /// In zh, this message translates to:
  /// **'键鼠'**
  String get shellInput;

  /// No description provided for @shellShareLinks.
  ///
  /// In zh, this message translates to:
  /// **'共享链接'**
  String get shellShareLinks;

  /// No description provided for @shellSettings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get shellSettings;

  /// No description provided for @shellFirstDevice.
  ///
  /// In zh, this message translates to:
  /// **'附近还没有设备'**
  String get shellFirstDevice;

  /// No description provided for @shellConnectDevice.
  ///
  /// In zh, this message translates to:
  /// **'连接设备'**
  String get shellConnectDevice;

  /// No description provided for @shellNotConnected.
  ///
  /// In zh, this message translates to:
  /// **'{device} 没有连接'**
  String shellNotConnected(String device);

  /// No description provided for @shellConnect.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get shellConnect;

  /// No description provided for @shellConnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在连接…'**
  String get shellConnecting;

  /// No description provided for @shellNearbyTitle.
  ///
  /// In zh, this message translates to:
  /// **'{device} 在附近'**
  String shellNearbyTitle(String device);

  /// No description provided for @shellComposerOffline.
  ///
  /// In zh, this message translates to:
  /// **'连接 {device} 后可以发送'**
  String shellComposerOffline(String device);

  /// No description provided for @shellSelfNoLan.
  ///
  /// In zh, this message translates to:
  /// **'本机未连接局域网，其他设备无法发现'**
  String get shellSelfNoLan;

  /// No description provided for @shellSelfAddress.
  ///
  /// In zh, this message translates to:
  /// **'地址'**
  String get shellSelfAddress;

  /// No description provided for @shellSelfFingerprint.
  ///
  /// In zh, this message translates to:
  /// **'身份指纹'**
  String get shellSelfFingerprint;

  /// No description provided for @shellEnterAddress.
  ///
  /// In zh, this message translates to:
  /// **'输入地址…'**
  String get shellEnterAddress;

  /// No description provided for @shellDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get shellDone;

  /// No description provided for @shellWindowMinimize.
  ///
  /// In zh, this message translates to:
  /// **'最小化'**
  String get shellWindowMinimize;

  /// No description provided for @shellWindowMaximize.
  ///
  /// In zh, this message translates to:
  /// **'最大化'**
  String get shellWindowMaximize;

  /// No description provided for @shellWindowRestore.
  ///
  /// In zh, this message translates to:
  /// **'还原'**
  String get shellWindowRestore;

  /// No description provided for @shellWindowClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get shellWindowClose;

  /// No description provided for @shellCardMenu.
  ///
  /// In zh, this message translates to:
  /// **'设备卡片'**
  String get shellCardMenu;

  /// No description provided for @shellCardConnected.
  ///
  /// In zh, this message translates to:
  /// **'已连接'**
  String get shellCardConnected;

  /// No description provided for @shellCardCan.
  ///
  /// In zh, this message translates to:
  /// **'{device} 可以'**
  String shellCardCan(String device);

  /// No description provided for @shellCardTrust.
  ///
  /// In zh, this message translates to:
  /// **'自动接受连接'**
  String get shellCardTrust;

  /// No description provided for @shellCardBrowse.
  ///
  /// In zh, this message translates to:
  /// **'浏览我共享的目录'**
  String get shellCardBrowse;

  /// No description provided for @shellCardChange.
  ///
  /// In zh, this message translates to:
  /// **'修改我共享的目录'**
  String get shellCardChange;

  /// No description provided for @shellCardDiagnostics.
  ///
  /// In zh, this message translates to:
  /// **'连接诊断'**
  String get shellCardDiagnostics;

  /// No description provided for @shellCardWake.
  ///
  /// In zh, this message translates to:
  /// **'唤醒'**
  String get shellCardWake;

  /// No description provided for @shellCardAlias.
  ///
  /// In zh, this message translates to:
  /// **'备注名'**
  String get shellCardAlias;

  /// No description provided for @shellCardAliasNote.
  ///
  /// In zh, this message translates to:
  /// **'只在这台设备上这样叫它，{name} 自己和别的设备看到的还是原来的名字。清空就恢复原名。'**
  String shellCardAliasNote(String name);

  /// No description provided for @shellCardVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get shellCardVersion;

  /// No description provided for @shellCardAddress.
  ///
  /// In zh, this message translates to:
  /// **'地址'**
  String get shellCardAddress;

  /// No description provided for @shellCardCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制 {value}'**
  String shellCardCopied(String value);

  /// No description provided for @shellCardNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络'**
  String get shellCardNetwork;

  /// No description provided for @networkTitle.
  ///
  /// In zh, this message translates to:
  /// **'网络状况'**
  String get networkTitle;

  /// No description provided for @networkGrade.
  ///
  /// In zh, this message translates to:
  /// **'质量'**
  String get networkGrade;

  /// No description provided for @networkLatency.
  ///
  /// In zh, this message translates to:
  /// **'延迟'**
  String get networkLatency;

  /// No description provided for @networkJitter.
  ///
  /// In zh, this message translates to:
  /// **'波动'**
  String get networkJitter;

  /// No description provided for @networkLoss.
  ///
  /// In zh, this message translates to:
  /// **'丢失'**
  String get networkLoss;

  /// No description provided for @networkGradeMeasuring.
  ///
  /// In zh, this message translates to:
  /// **'测量中…'**
  String get networkGradeMeasuring;

  /// No description provided for @networkGradeGood.
  ///
  /// In zh, this message translates to:
  /// **'良好'**
  String get networkGradeGood;

  /// No description provided for @networkGradeFair.
  ///
  /// In zh, this message translates to:
  /// **'一般'**
  String get networkGradeFair;

  /// No description provided for @networkGradePoor.
  ///
  /// In zh, this message translates to:
  /// **'较差'**
  String get networkGradePoor;

  /// No description provided for @networkGradeUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上端口'**
  String get networkGradeUnreachable;

  /// No description provided for @networkVerdictMeasuring.
  ///
  /// In zh, this message translates to:
  /// **'正在测量，每两秒连一次对方的端口。'**
  String get networkVerdictMeasuring;

  /// No description provided for @networkVerdictGood.
  ///
  /// In zh, this message translates to:
  /// **'延迟低又稳定：键鼠跟手，传文件能跑满网速。'**
  String get networkVerdictGood;

  /// No description provided for @networkVerdictFair.
  ///
  /// In zh, this message translates to:
  /// **'能用，但键鼠会有点拖，传文件比平时慢。'**
  String get networkVerdictFair;

  /// No description provided for @networkVerdictPoor.
  ///
  /// In zh, this message translates to:
  /// **'延迟高或经常丢包：键鼠会卡，传文件很慢。换到 5 GHz 的 Wi-Fi、靠近路由器或插网线会好很多。'**
  String get networkVerdictPoor;

  /// No description provided for @networkVerdictUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上对方的端口：现在的连接是对方发起的，测不了延迟。'**
  String get networkVerdictUnreachable;

  /// No description provided for @wakeSent.
  ///
  /// In zh, this message translates to:
  /// **'已向 {device} 发送唤醒信号，醒来后会自动连上'**
  String wakeSent(String device);

  /// No description provided for @shellCardDisconnect.
  ///
  /// In zh, this message translates to:
  /// **'断开连接'**
  String get shellCardDisconnect;

  /// No description provided for @shellCardRemove.
  ///
  /// In zh, this message translates to:
  /// **'删除设备'**
  String get shellCardRemove;

  /// No description provided for @shellCardSound.
  ///
  /// In zh, this message translates to:
  /// **'声音'**
  String get shellCardSound;

  /// No description provided for @shellCardInput.
  ///
  /// In zh, this message translates to:
  /// **'键鼠'**
  String get shellCardInput;

  /// No description provided for @shellCardClipboard.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板'**
  String get shellCardClipboard;

  /// No description provided for @shellCardMount.
  ///
  /// In zh, this message translates to:
  /// **'挂载'**
  String get shellCardMount;

  /// No description provided for @shellPhoneDevices.
  ///
  /// In zh, this message translates to:
  /// **'设备'**
  String get shellPhoneDevices;

  /// No description provided for @shellPhoneControl.
  ///
  /// In zh, this message translates to:
  /// **'控制'**
  String get shellPhoneControl;

  /// No description provided for @shellPhoneSyncClipboard.
  ///
  /// In zh, this message translates to:
  /// **'把剪贴板同步给 {device}'**
  String shellPhoneSyncClipboard(String device);

  /// No description provided for @shellPhoneSearchHistory.
  ///
  /// In zh, this message translates to:
  /// **'搜索聊天记录'**
  String get shellPhoneSearchHistory;

  /// No description provided for @shellLanDown.
  ///
  /// In zh, this message translates to:
  /// **'局域网断开了'**
  String get shellLanDown;

  /// No description provided for @shellComposerHint.
  ///
  /// In zh, this message translates to:
  /// **'发送给 {device}'**
  String shellComposerHint(String device);

  /// No description provided for @shellPaletteDevice.
  ///
  /// In zh, this message translates to:
  /// **'设备'**
  String get shellPaletteDevice;

  /// No description provided for @shellPaletteAction.
  ///
  /// In zh, this message translates to:
  /// **'动作'**
  String get shellPaletteAction;

  /// No description provided for @shellPalettePage.
  ///
  /// In zh, this message translates to:
  /// **'页面'**
  String get shellPalettePage;

  /// No description provided for @shellPaletteMessage.
  ///
  /// In zh, this message translates to:
  /// **'消息'**
  String get shellPaletteMessage;

  /// No description provided for @shellPalettePlayOn.
  ///
  /// In zh, this message translates to:
  /// **'把本机声音播放到 {device}'**
  String shellPalettePlayOn(String device);

  /// No description provided for @shellPaletteControl.
  ///
  /// In zh, this message translates to:
  /// **'用本机键鼠控制 {device}'**
  String shellPaletteControl(String device);

  /// No description provided for @shellSettingsGeneral.
  ///
  /// In zh, this message translates to:
  /// **'通用'**
  String get shellSettingsGeneral;

  /// No description provided for @shellSettingsConnection.
  ///
  /// In zh, this message translates to:
  /// **'连接'**
  String get shellSettingsConnection;

  /// No description provided for @shellSettingsSystem.
  ///
  /// In zh, this message translates to:
  /// **'系统'**
  String get shellSettingsSystem;

  /// No description provided for @shellSettingsSharing.
  ///
  /// In zh, this message translates to:
  /// **'共享与权限'**
  String get shellSettingsSharing;

  /// No description provided for @shellSettingsNotifications.
  ///
  /// In zh, this message translates to:
  /// **'通知'**
  String get shellSettingsNotifications;

  /// No description provided for @shellSettingsAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get shellSettingsAbout;

  /// No description provided for @shellSettingsClipboardNotifications.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板和通知'**
  String get shellSettingsClipboardNotifications;

  /// No description provided for @shellSettingsAppearance.
  ///
  /// In zh, this message translates to:
  /// **'外观'**
  String get shellSettingsAppearance;

  /// No description provided for @shellSettingsAppearanceAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get shellSettingsAppearanceAuto;

  /// No description provided for @shellSettingsAppearanceLight.
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get shellSettingsAppearanceLight;

  /// No description provided for @shellSettingsAppearanceDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get shellSettingsAppearanceDark;

  /// No description provided for @shellSettingsLanguage.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get shellSettingsLanguage;

  /// No description provided for @shellSettingsSaveTo.
  ///
  /// In zh, this message translates to:
  /// **'文件保存到'**
  String get shellSettingsSaveTo;

  /// No description provided for @shellSettingsChange.
  ///
  /// In zh, this message translates to:
  /// **'更改…'**
  String get shellSettingsChange;

  /// No description provided for @shellSettingsCast.
  ///
  /// In zh, this message translates to:
  /// **'接收电视投屏'**
  String get shellSettingsCast;

  /// No description provided for @shellSettingsKeepAlive.
  ///
  /// In zh, this message translates to:
  /// **'后台保持连接'**
  String get shellSettingsKeepAlive;

  /// No description provided for @shellSettingsScreenshotEnabled.
  ///
  /// In zh, this message translates to:
  /// **'启用截图快捷键'**
  String get shellSettingsScreenshotEnabled;

  /// No description provided for @shellSettingsPressShortcut.
  ///
  /// In zh, this message translates to:
  /// **'按下快捷键…'**
  String get shellSettingsPressShortcut;

  /// No description provided for @shellSettingsClipboardSync.
  ///
  /// In zh, this message translates to:
  /// **'同步剪贴板'**
  String get shellSettingsClipboardSync;

  /// No description provided for @shellSettingsPlaybackGain.
  ///
  /// In zh, this message translates to:
  /// **'播放音量'**
  String get shellSettingsPlaybackGain;

  /// No description provided for @shellSettingsCopyCode.
  ///
  /// In zh, this message translates to:
  /// **'验证码写入剪贴板'**
  String get shellSettingsCopyCode;

  /// No description provided for @shellSettingsVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get shellSettingsVersion;

  /// No description provided for @shellSettingsVersionChecking.
  ///
  /// In zh, this message translates to:
  /// **'正在检查…'**
  String get shellSettingsVersionChecking;

  /// No description provided for @shellSettingsQrAndAddress.
  ///
  /// In zh, this message translates to:
  /// **'二维码和地址'**
  String get shellSettingsQrAndAddress;

  /// No description provided for @shellSettingsMultiplier.
  ///
  /// In zh, this message translates to:
  /// **'{value}x'**
  String shellSettingsMultiplier(String value);

  /// No description provided for @shellSettingsVersionLatest.
  ///
  /// In zh, this message translates to:
  /// **'{version} · 已是最新'**
  String shellSettingsVersionLatest(String version);

  /// No description provided for @shellSettingsVersionAvailable.
  ///
  /// In zh, this message translates to:
  /// **'有新版本 {version}'**
  String shellSettingsVersionAvailable(String version);

  /// No description provided for @shellSettingsVersionDownloading.
  ///
  /// In zh, this message translates to:
  /// **'下载中 {progress}%'**
  String shellSettingsVersionDownloading(int progress);

  /// No description provided for @shellSettingsAboutVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本 {version}'**
  String shellSettingsAboutVersion(String version);

  /// No description provided for @shellSettingsLinksOn.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, other{{count} 个开启中}}'**
  String shellSettingsLinksOn(int count);

  /// No description provided for @soundSelfIdle.
  ///
  /// In zh, this message translates to:
  /// **'未播放'**
  String get soundSelfIdle;

  /// No description provided for @soundSelfSilent.
  ///
  /// In zh, this message translates to:
  /// **'这台没有声音在放'**
  String get soundSelfSilent;

  /// No description provided for @soundSelfPlaying.
  ///
  /// In zh, this message translates to:
  /// **'正在播放到 {count} 台设备'**
  String soundSelfPlaying(int count);

  /// No description provided for @soundShareThisDevice.
  ///
  /// In zh, this message translates to:
  /// **'共享本机声音'**
  String get soundShareThisDevice;

  /// No description provided for @soundMemberStopped.
  ///
  /// In zh, this message translates to:
  /// **'已停止'**
  String get soundMemberStopped;

  /// No description provided for @soundMemberFailed.
  ///
  /// In zh, this message translates to:
  /// **'播放失败 · {reason}'**
  String soundMemberFailed(String reason);

  /// No description provided for @soundMemberBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在播放其他来源'**
  String get soundMemberBusy;

  /// No description provided for @soundPermissionNeeded.
  ///
  /// In zh, this message translates to:
  /// **'需要允许屏幕与系统录音'**
  String get soundPermissionNeeded;

  /// No description provided for @soundCheckLabel.
  ///
  /// In zh, this message translates to:
  /// **'把声音播放到 {device}'**
  String soundCheckLabel(String device);

  /// No description provided for @soundChannelLabel.
  ///
  /// In zh, this message translates to:
  /// **'{device} 的声道：{channel}'**
  String soundChannelLabel(String device, String channel);

  /// No description provided for @soundNoDevices.
  ///
  /// In zh, this message translates to:
  /// **'没有已连接的设备'**
  String get soundNoDevices;

  /// No description provided for @soundSinkPaused.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get soundSinkPaused;

  /// No description provided for @soundSinkWaiting.
  ///
  /// In zh, this message translates to:
  /// **'没有收到声音'**
  String get soundSinkWaiting;

  /// No description provided for @soundSinkResuming.
  ///
  /// In zh, this message translates to:
  /// **'正在恢复…'**
  String get soundSinkResuming;

  /// No description provided for @soundGain.
  ///
  /// In zh, this message translates to:
  /// **'增益'**
  String get soundGain;

  /// No description provided for @soundGainValue.
  ///
  /// In zh, this message translates to:
  /// **'{value}x'**
  String soundGainValue(String value);

  /// No description provided for @soundResume.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get soundResume;

  /// No description provided for @shareOpenSettings.
  ///
  /// In zh, this message translates to:
  /// **'去开启'**
  String get shareOpenSettings;

  /// No description provided for @inputHintExit.
  ///
  /// In zh, this message translates to:
  /// **'按 {shortcut} 收回键鼠'**
  String inputHintExit(String shortcut);

  /// No description provided for @inputHintLocked.
  ///
  /// In zh, this message translates to:
  /// **'已锁定在这台，按 {shortcut} 解锁'**
  String inputHintLocked(String shortcut);

  /// No description provided for @inputHintLockedNoKey.
  ///
  /// In zh, this message translates to:
  /// **'已锁定在这台，指针不会移到其他设备'**
  String get inputHintLockedNoKey;

  /// No description provided for @inputLock.
  ///
  /// In zh, this message translates to:
  /// **'锁定在这台'**
  String get inputLock;

  /// No description provided for @inputUnlock.
  ///
  /// In zh, this message translates to:
  /// **'解锁'**
  String get inputUnlock;

  /// No description provided for @inputStatusWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待确认'**
  String get inputStatusWaiting;

  /// No description provided for @inputStatusNotConnected.
  ///
  /// In zh, this message translates to:
  /// **'无法控制'**
  String get inputStatusNotConnected;

  /// No description provided for @inputSideRight.
  ///
  /// In zh, this message translates to:
  /// **'右侧'**
  String get inputSideRight;

  /// No description provided for @inputSideLeft.
  ///
  /// In zh, this message translates to:
  /// **'左侧'**
  String get inputSideLeft;

  /// No description provided for @inputSideAbove.
  ///
  /// In zh, this message translates to:
  /// **'上方'**
  String get inputSideAbove;

  /// No description provided for @inputSideBelow.
  ///
  /// In zh, this message translates to:
  /// **'下方'**
  String get inputSideBelow;

  /// No description provided for @inputSideElsewhere.
  ///
  /// In zh, this message translates to:
  /// **'接在其他屏幕旁'**
  String get inputSideElsewhere;

  /// No description provided for @inputScreenCount.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =2{两块屏幕} other{{count} 块屏幕}}'**
  String inputScreenCount(int count);

  /// No description provided for @inputResolution.
  ///
  /// In zh, this message translates to:
  /// **'{width}×{height}'**
  String inputResolution(int width, int height);

  /// No description provided for @inputDetail.
  ///
  /// In zh, this message translates to:
  /// **'{resolution} · {place}'**
  String inputDetail(String resolution, String place);

  /// No description provided for @inputRemove.
  ///
  /// In zh, this message translates to:
  /// **'移出'**
  String get inputRemove;

  /// No description provided for @inputReasonPeerNotTrusting.
  ///
  /// In zh, this message translates to:
  /// **'对方未信任本机'**
  String get inputReasonPeerNotTrusting;

  /// No description provided for @inputReasonNotTrusted.
  ///
  /// In zh, this message translates to:
  /// **'本机未信任对方'**
  String get inputReasonNotTrusted;

  /// No description provided for @inputReasonUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'对方版本不支持'**
  String get inputReasonUnsupported;

  /// No description provided for @inputReasonPeerPermission.
  ///
  /// In zh, this message translates to:
  /// **'对方未允许被控制'**
  String get inputReasonPeerPermission;

  /// No description provided for @inputReasonBusy.
  ///
  /// In zh, this message translates to:
  /// **'对方暂时无法被控制'**
  String get inputReasonBusy;

  /// No description provided for @inputReasonBlocked.
  ///
  /// In zh, this message translates to:
  /// **'中间的屏幕未连接'**
  String get inputReasonBlocked;

  /// No description provided for @inputCandidateUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'不支持'**
  String get inputCandidateUnsupported;

  /// No description provided for @inputPermissionNeeded.
  ///
  /// In zh, this message translates to:
  /// **'需要允许辅助功能'**
  String get inputPermissionNeeded;

  /// No description provided for @inputControlledTitle.
  ///
  /// In zh, this message translates to:
  /// **'{device} 正在控制本机'**
  String inputControlledTitle(String device);

  /// No description provided for @inputSwitchLabel.
  ///
  /// In zh, this message translates to:
  /// **'键鼠共享'**
  String get inputSwitchLabel;

  /// No description provided for @inputScreenLabel.
  ///
  /// In zh, this message translates to:
  /// **'{device} 的屏幕，{detail}'**
  String inputScreenLabel(String device, String detail);

  /// No description provided for @inputAddLabel.
  ///
  /// In zh, this message translates to:
  /// **'把 {device} 加入键鼠共享'**
  String inputAddLabel(String device);

  /// No description provided for @shellIslandFinished.
  ///
  /// In zh, this message translates to:
  /// **'已完成'**
  String get shellIslandFinished;

  /// No description provided for @shellPaletteEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有找到'**
  String get shellPaletteEmpty;

  /// No description provided for @shellLinksServiceOff.
  ///
  /// In zh, this message translates to:
  /// **'文件服务已关闭'**
  String get shellLinksServiceOff;

  /// No description provided for @shellLinksServiceIdle.
  ///
  /// In zh, this message translates to:
  /// **'没有开启的链接'**
  String get shellLinksServiceIdle;

  /// No description provided for @shellLinksEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'没有链接'**
  String get shellLinksEmptyTitle;

  /// No description provided for @shellLinksEmptyBody.
  ///
  /// In zh, this message translates to:
  /// **'选择文件或文件夹生成链接，对方用浏览器打开即可下载。'**
  String get shellLinksEmptyBody;

  /// No description provided for @shellLinksChoose.
  ///
  /// In zh, this message translates to:
  /// **'选择文件'**
  String get shellLinksChoose;

  /// No description provided for @shellLinksNew.
  ///
  /// In zh, this message translates to:
  /// **'新建'**
  String get shellLinksNew;

  /// No description provided for @shellLinkOff.
  ///
  /// In zh, this message translates to:
  /// **'已关闭'**
  String get shellLinkOff;

  /// No description provided for @shellLinkMissing.
  ///
  /// In zh, this message translates to:
  /// **'部分文件已移动或删除'**
  String get shellLinkMissing;

  /// No description provided for @shellLinkVisits.
  ///
  /// In zh, this message translates to:
  /// **'{count} 次访问'**
  String shellLinkVisits(int count);

  /// No description provided for @shellLinkDownloads.
  ///
  /// In zh, this message translates to:
  /// **'{count} 次下载'**
  String shellLinkDownloads(int count);

  /// No description provided for @shellLinkVisitsCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 次'**
  String shellLinkVisitsCount(int count);

  /// No description provided for @shellLinkEnabled.
  ///
  /// In zh, this message translates to:
  /// **'开启'**
  String get shellLinkEnabled;

  /// No description provided for @shellLinkPassword.
  ///
  /// In zh, this message translates to:
  /// **'密码'**
  String get shellLinkPassword;

  /// No description provided for @shellLinkPasswordSet.
  ///
  /// In zh, this message translates to:
  /// **'已设置'**
  String get shellLinkPasswordSet;

  /// No description provided for @shellLinkPasswordNone.
  ///
  /// In zh, this message translates to:
  /// **'没有'**
  String get shellLinkPasswordNone;

  /// No description provided for @shellLinkVisitsLabel.
  ///
  /// In zh, this message translates to:
  /// **'访问'**
  String get shellLinkVisitsLabel;

  /// No description provided for @shellLinkDownloadsLabel.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get shellLinkDownloadsLabel;

  /// No description provided for @shellLinkDeleted.
  ///
  /// In zh, this message translates to:
  /// **'链接已删除'**
  String get shellLinkDeleted;

  /// No description provided for @shellMore.
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get shellMore;

  /// No description provided for @shellFilesCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项'**
  String shellFilesCount(int count);

  /// No description provided for @shellFilesSendTo.
  ///
  /// In zh, this message translates to:
  /// **'发送到…'**
  String get shellFilesSendTo;

  /// No description provided for @shellFilesCopyHere.
  ///
  /// In zh, this message translates to:
  /// **'复制到本机'**
  String get shellFilesCopyHere;

  /// No description provided for @shellFilesAskOnDevice.
  ///
  /// In zh, this message translates to:
  /// **'请在 {device} 上允许'**
  String shellFilesAskOnDevice(String device);

  /// No description provided for @shellFilesDenied.
  ///
  /// In zh, this message translates to:
  /// **'{device} 拒绝了'**
  String shellFilesDenied(String device);

  /// No description provided for @shellAppsMoving.
  ///
  /// In zh, this message translates to:
  /// **'正在流转'**
  String get shellAppsMoving;

  /// No description provided for @shellAppsRunsOn.
  ///
  /// In zh, this message translates to:
  /// **'运行于 {device}，显示于本机'**
  String shellAppsRunsOn(String device);

  /// No description provided for @shellAppsEnd.
  ///
  /// In zh, this message translates to:
  /// **'结束'**
  String get shellAppsEnd;

  /// No description provided for @shellAppsOn.
  ///
  /// In zh, this message translates to:
  /// **'{device} 上的应用'**
  String shellAppsOn(String device);

  /// No description provided for @shellSettingsAppsSelected.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{尚未选择} other{已选择 {count} 个}}'**
  String shellSettingsAppsSelected(int count);

  /// No description provided for @shellTrayClipboard.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板'**
  String get shellTrayClipboard;

  /// No description provided for @shellTrayClipboardEmpty.
  ///
  /// In zh, this message translates to:
  /// **'剪贴板是空的'**
  String get shellTrayClipboardEmpty;

  /// No description provided for @shellTrayScreenshot.
  ///
  /// In zh, this message translates to:
  /// **'截图'**
  String get shellTrayScreenshot;

  /// No description provided for @shellTrayRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近的剪贴板'**
  String get shellTrayRecent;

  /// No description provided for @shellTrayOpen.
  ///
  /// In zh, this message translates to:
  /// **'打开 Whisper'**
  String get shellTrayOpen;

  /// No description provided for @shellTrayNoDevice.
  ///
  /// In zh, this message translates to:
  /// **'没有已连接的设备'**
  String get shellTrayNoDevice;

  /// No description provided for @shellTraySoundOff.
  ///
  /// In zh, this message translates to:
  /// **'关'**
  String get shellTraySoundOff;

  /// No description provided for @shellTrayFrom.
  ///
  /// In zh, this message translates to:
  /// **'{device} · {when}'**
  String shellTrayFrom(String device, String when);

  /// No description provided for @shellTrayThisDevice.
  ///
  /// In zh, this message translates to:
  /// **'本机'**
  String get shellTrayThisDevice;

  /// No description provided for @shellTrayPlaying.
  ///
  /// In zh, this message translates to:
  /// **'正在播放 {device} 的声音'**
  String shellTrayPlaying(String device);

  /// No description provided for @shellTrayControlled.
  ///
  /// In zh, this message translates to:
  /// **'{device} 正在控制本机'**
  String shellTrayControlled(String device);

  /// No description provided for @shellIslandInputLocked.
  ///
  /// In zh, this message translates to:
  /// **'键鼠锁定在这台'**
  String get shellIslandInputLocked;

  /// No description provided for @shellTrayInputLocked.
  ///
  /// In zh, this message translates to:
  /// **'已锁定在这台'**
  String get shellTrayInputLocked;

  /// No description provided for @shellTrayInputOn.
  ///
  /// In zh, this message translates to:
  /// **'已开启'**
  String get shellTrayInputOn;

  /// No description provided for @shellIslandPlayingOn.
  ///
  /// In zh, this message translates to:
  /// **'正在播放到 {devices}'**
  String shellIslandPlayingOn(String devices);

  /// No description provided for @shellIslandControlling.
  ///
  /// In zh, this message translates to:
  /// **'正在控制 {device}'**
  String shellIslandControlling(String device);

  /// No description provided for @shellToday.
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get shellToday;

  /// No description provided for @shellYesterday.
  ///
  /// In zh, this message translates to:
  /// **'昨天'**
  String get shellYesterday;

  /// No description provided for @shellTraySendClipboardTo.
  ///
  /// In zh, this message translates to:
  /// **'发送剪贴板到'**
  String get shellTraySendClipboardTo;

  /// No description provided for @shellTraySendFileTo.
  ///
  /// In zh, this message translates to:
  /// **'发送文件到'**
  String get shellTraySendFileTo;

  /// No description provided for @shellTrayPlayOn.
  ///
  /// In zh, this message translates to:
  /// **'播放到'**
  String get shellTrayPlayOn;

  /// No description provided for @phoneConnectCopyLink.
  ///
  /// In zh, this message translates to:
  /// **'复制连接链接'**
  String get phoneConnectCopyLink;

  /// No description provided for @phoneConnectCopied.
  ///
  /// In zh, this message translates to:
  /// **'连接链接已复制'**
  String get phoneConnectCopied;

  /// No description provided for @phoneConnectCopyFailed.
  ///
  /// In zh, this message translates to:
  /// **'复制失败，请重试'**
  String get phoneConnectCopyFailed;

  /// No description provided for @phoneConnectOpenSettings.
  ///
  /// In zh, this message translates to:
  /// **'去开启'**
  String get phoneConnectOpenSettings;

  /// No description provided for @phonePairApprove.
  ///
  /// In zh, this message translates to:
  /// **'数字一致'**
  String get phonePairApprove;

  /// No description provided for @pickerNoDevices.
  ///
  /// In zh, this message translates to:
  /// **'没有其他已连接的设备'**
  String get pickerNoDevices;

  /// No description provided for @pickerSendFile.
  ///
  /// In zh, this message translates to:
  /// **'把「{name}」发送到'**
  String pickerSendFile(String name);

  /// No description provided for @pickerSendItems.
  ///
  /// In zh, this message translates to:
  /// **'把 {count} 项发送到'**
  String pickerSendItems(int count);

  /// No description provided for @pickerSendText.
  ///
  /// In zh, this message translates to:
  /// **'把这段文字发送到'**
  String get pickerSendText;

  /// No description provided for @phoneFilesCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制 {count} 项'**
  String phoneFilesCopied(int count);

  /// No description provided for @phoneConnectPort.
  ///
  /// In zh, this message translates to:
  /// **'端口'**
  String get phoneConnectPort;

  /// No description provided for @shellLinkPasswordOptional.
  ///
  /// In zh, this message translates to:
  /// **'密码（可不填）'**
  String get shellLinkPasswordOptional;

  /// No description provided for @shellAppsShownOn.
  ///
  /// In zh, this message translates to:
  /// **'运行于本机，显示于 {device}'**
  String shellAppsShownOn(String device);

  /// No description provided for @shellAppsBringBack.
  ///
  /// In zh, this message translates to:
  /// **'收回'**
  String get shellAppsBringBack;

  /// No description provided for @shellManualConnectTitle.
  ///
  /// In zh, this message translates to:
  /// **'输入地址连接'**
  String get shellManualConnectTitle;

  /// No description provided for @shellManualConnectField.
  ///
  /// In zh, this message translates to:
  /// **'地址和端口'**
  String get shellManualConnectField;

  /// No description provided for @shellLinksChooseFolder.
  ///
  /// In zh, this message translates to:
  /// **'选择文件夹'**
  String get shellLinksChooseFolder;

  /// No description provided for @soundMemberStoppedThere.
  ///
  /// In zh, this message translates to:
  /// **'对方已停止播放'**
  String get soundMemberStoppedThere;

  /// No description provided for @soundMemberUnheard.
  ///
  /// In zh, this message translates to:
  /// **'收不到声音'**
  String get soundMemberUnheard;

  /// No description provided for @soundMemberStoppedNotice.
  ///
  /// In zh, this message translates to:
  /// **'{device} 停止了播放'**
  String soundMemberStoppedNotice(String device);

  /// No description provided for @connectionCheckNetwork.
  ///
  /// In zh, this message translates to:
  /// **'本机网络'**
  String get connectionCheckNetwork;

  /// No description provided for @connectionCheckAddress.
  ///
  /// In zh, this message translates to:
  /// **'对方的地址'**
  String get connectionCheckAddress;

  /// No description provided for @connectionCheckService.
  ///
  /// In zh, this message translates to:
  /// **'对方的 Whisper'**
  String get connectionCheckService;

  /// No description provided for @connectionCheckSession.
  ///
  /// In zh, this message translates to:
  /// **'加密连接'**
  String get connectionCheckSession;

  /// No description provided for @connectionCheckNotConnected.
  ///
  /// In zh, this message translates to:
  /// **'未连接'**
  String get connectionCheckNotConnected;

  /// No description provided for @connectionCheckConnected.
  ///
  /// In zh, this message translates to:
  /// **'连接正常。'**
  String get connectionCheckConnected;

  /// No description provided for @connectionCheckOneWay.
  ///
  /// In zh, this message translates to:
  /// **'连接正常。本机无法连接对方端口，当前连接由对方发起，断开后需从对方重新连接。'**
  String get connectionCheckOneWay;

  /// No description provided for @connectionCheckReady.
  ///
  /// In zh, this message translates to:
  /// **'网络和对方的 Whisper 都正常，可以连接。'**
  String get connectionCheckReady;

  /// No description provided for @connectionCheckAgain.
  ///
  /// In zh, this message translates to:
  /// **'重新检查'**
  String get connectionCheckAgain;

  /// No description provided for @soundSyncNumbers.
  ///
  /// In zh, this message translates to:
  /// **'网络 {network}ms · 抖动 {jitter}ms · 缓冲 {buffer}ms · 晚包 {late}'**
  String soundSyncNumbers(
    String network,
    String jitter,
    String buffer,
    int late,
  );

  /// No description provided for @soundSyncNumbersPending.
  ///
  /// In zh, this message translates to:
  /// **'网络 — · 抖动 — · 缓冲 — · 晚包 —'**
  String get soundSyncNumbersPending;

  /// No description provided for @shellLinkCreateTitle.
  ///
  /// In zh, this message translates to:
  /// **'共享「{name}」'**
  String shellLinkCreateTitle(String name);

  /// Switch that makes the generated route 4 characters long
  ///
  /// In zh, this message translates to:
  /// **'简短后缀'**
  String get shareLinkShortRoute;

  /// Primary button of the share-link sheet
  ///
  /// In zh, this message translates to:
  /// **'创建链接'**
  String get shareLinkCreate;

  /// Tooltip of the eye button in the password field
  ///
  /// In zh, this message translates to:
  /// **'显示密码'**
  String get shareLinkShowPassword;

  /// Tooltip of the eye button in the password field while the password is visible
  ///
  /// In zh, this message translates to:
  /// **'隐藏密码'**
  String get shareLinkHidePassword;

  /// Row label in share link details: how much data the link served
  ///
  /// In zh, this message translates to:
  /// **'已发送'**
  String get shareLinkSentLabel;

  /// No description provided for @shellLinksChooseAny.
  ///
  /// In zh, this message translates to:
  /// **'选择'**
  String get shellLinksChooseAny;

  /// No description provided for @shellSelfCopy.
  ///
  /// In zh, this message translates to:
  /// **'拷贝连接信息'**
  String get shellSelfCopy;

  /// No description provided for @shellSelfNotes.
  ///
  /// In zh, this message translates to:
  /// **'本机'**
  String get shellSelfNotes;

  /// No description provided for @shellSelfNotesHint.
  ///
  /// In zh, this message translates to:
  /// **'只保存在这台设备上'**
  String get shellSelfNotesHint;

  /// Under the nickname field on a phone.
  ///
  /// In zh, this message translates to:
  /// **'其他设备会看到这个名字'**
  String get shellSettingsNicknameHint;

  /// Under the server port field on a phone. The service restarts on the new port when settings close.
  ///
  /// In zh, this message translates to:
  /// **'其他设备用这个端口连接这台。退出设置后生效'**
  String get shellSettingsPortHint;

  /// No description provided for @shellSelfCopied.
  ///
  /// In zh, this message translates to:
  /// **'已拷贝'**
  String get shellSelfCopied;

  /// Shown instead of an address when this device has no LAN address
  ///
  /// In zh, this message translates to:
  /// **'没有连上局域网，其他设备暂时打不开'**
  String get shareLinkNoNetwork;

  /// No description provided for @screenshotShortcutReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认快捷键'**
  String get screenshotShortcutReset;

  /// No description provided for @shellDropSendTitle.
  ///
  /// In zh, this message translates to:
  /// **'发送给 {name}'**
  String shellDropSendTitle(String name);

  /// No description provided for @shellDropSendMore.
  ///
  /// In zh, this message translates to:
  /// **'还有 {count} 个'**
  String shellDropSendMore(int count);

  /// No description provided for @shellDropSendConfirm.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get shellDropSendConfirm;

  /// Android window flow service: NotifyTitle.
  ///
  /// In zh, this message translates to:
  /// **'窗口流转配对'**
  String get androidWindowServiceNotifyTitle;

  /// Android window flow service: NotifyEnterCode.
  ///
  /// In zh, this message translates to:
  /// **'填入系统显示的 6 位数字'**
  String get androidWindowServiceNotifyEnterCode;

  /// Android window flow service: NoPairingService.
  ///
  /// In zh, this message translates to:
  /// **'没有找到配对请求，请先在无线调试里点“使用配对码配对设备”'**
  String get androidWindowServiceNoPairingService;

  /// Android window flow service: WirelessOff.
  ///
  /// In zh, this message translates to:
  /// **'无线调试没有打开，请连接 Wi-Fi 后打开它'**
  String get androidWindowServiceWirelessOff;

  /// Android window flow service: NotPaired.
  ///
  /// In zh, this message translates to:
  /// **'配对已失效，请重新配对'**
  String get androidWindowServiceNotPaired;

  /// Android window flow service: NeedsWifi.
  ///
  /// In zh, this message translates to:
  /// **'无线调试需要手机连接 Wi-Fi'**
  String get androidWindowServiceNeedsWifi;

  /// Android window flow service: AutoStartFailed.
  ///
  /// In zh, this message translates to:
  /// **'没能打开：请先打开无线调试；小米手机还要打开“USB 调试（安全设置）”'**
  String get androidWindowServiceAutoStartFailed;

  /// Android window flow service: the status notification while the reply notification waits for the code.
  ///
  /// In zh, this message translates to:
  /// **'正在等配对码'**
  String get androidWindowServiceNotifyWaitingCode;

  /// Android window flow service: hint in the notification reply field for the pairing code.
  ///
  /// In zh, this message translates to:
  /// **'6 位配对码'**
  String get androidWindowServiceNotifyCodeHint;

  /// Android window flow service: notification button that opens the pairing code reply field.
  ///
  /// In zh, this message translates to:
  /// **'填写'**
  String get androidWindowServiceNotifyReply;

  /// Empty device list: one line under the title saying how another device turns up on its own, and that it has to be on the same network.
  ///
  /// In zh, this message translates to:
  /// **'在另一台设备上打开 Whisper，连上同一个网络，它就会出现在这里'**
  String get shellFirstDeviceHint;

  /// Floating paste island title when several files are pasted at once.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个文件'**
  String pasteIslandFiles(int count);

  /// Floating paste island detail: which device the pasted files come from.
  ///
  /// In zh, this message translates to:
  /// **'从 {device} 粘贴'**
  String pasteIslandFrom(String device);

  /// Floating paste island detail: time left while files arrive, under a minute.
  ///
  /// In zh, this message translates to:
  /// **'还剩 {seconds} 秒'**
  String pasteIslandSecondsLeft(int seconds);

  /// Floating paste island detail: time left while files arrive, a minute or more.
  ///
  /// In zh, this message translates to:
  /// **'还剩 {minutes} 分钟'**
  String pasteIslandMinutesLeft(int minutes);

  /// Floating paste island: the files arrived and were pasted where the shortcut was pressed.
  ///
  /// In zh, this message translates to:
  /// **'已粘贴'**
  String get pasteIslandPasted;

  /// Floating paste island: the files arrived but another window is in front now, so the user pastes with the shortcut (⌘V or Ctrl+V).
  ///
  /// In zh, this message translates to:
  /// **'已就绪，按 {shortcut} 粘贴'**
  String pasteIslandReady(String shortcut);

  /// Floating paste island: the files did not arrive.
  ///
  /// In zh, this message translates to:
  /// **'没能粘贴'**
  String get pasteIslandFailed;

  /// Floating paste island: the paste was canceled, or the copied files changed.
  ///
  /// In zh, this message translates to:
  /// **'已取消'**
  String get pasteIslandCanceled;

  /// Floating paste island: the paste was pressed in a folder (or on the desktop), and its files, once here, were put straight into it; {folder} is its name as the system shows it.
  ///
  /// In zh, this message translates to:
  /// **'已放到「{folder}」'**
  String pasteIslandPlaced(String folder);

  /// Floating paste island: this paste was pressed while an earlier paste's files were still coming; its files come once those are done.
  ///
  /// In zh, this message translates to:
  /// **'等前一个传完'**
  String get pasteIslandQueued;

  /// Under the title of the sheet asking before sending files dropped on a device: how many files and their total size.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个文件，共 {size}'**
  String shellDropSendFiles(int count, String size);

  /// Under the title of the sheet asking before sending what was dropped on a device, when folders are among it: how many items.
  ///
  /// In zh, this message translates to:
  /// **'{count} 项'**
  String shellDropSendItems(int count);

  /// Windows, sharing keyboard and mouse from this computer: shown beside the pointer at the edge leading to another device when an administrator's window (Task Manager, say) is in front and the pointer cannot go across by moving alone. A click there lets it.
  ///
  /// In zh, this message translates to:
  /// **'前面是管理员窗口：单击一下，再移过去'**
  String get inputElevatedHint;

  /// File browser: the button under a device that has not allowed browsing yet in this window; only it sends the request, so opening the window or picking a device never asks the other device by itself.
  ///
  /// In zh, this message translates to:
  /// **'请求访问'**
  String get remoteFilesAsk;

  /// Conversation: pictures sent together are shown as one pile; this small button beside it shows all of them.
  ///
  /// In zh, this message translates to:
  /// **'展开 {count}'**
  String mediaPileExpand(int count);

  /// Conversation: gathers pictures sent together back into one pile.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get mediaPileCollapse;

  /// No description provided for @webTransferEntry.
  ///
  /// In zh, this message translates to:
  /// **'对方没有 Whisper？用网页传输'**
  String get webTransferEntry;

  /// No description provided for @webTransferTitle.
  ///
  /// In zh, this message translates to:
  /// **'网页传输'**
  String get webTransferTitle;

  /// No description provided for @webTransferHint.
  ///
  /// In zh, this message translates to:
  /// **'同一网络里的手机或电脑，用相机扫码，或者在浏览器里打开：'**
  String get webTransferHint;

  /// No description provided for @webTransferPlain.
  ///
  /// In zh, this message translates to:
  /// **'网页和这台之间不加密，别在公共网络里传私密文件'**
  String get webTransferPlain;

  /// No description provided for @webTransferStarting.
  ///
  /// In zh, this message translates to:
  /// **'正在打开…'**
  String get webTransferStarting;

  /// No description provided for @webTransferUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'现在打不开网页传输，稍后会自动重试'**
  String get webTransferUnavailable;

  /// No description provided for @webTransferCopyAddress.
  ///
  /// In zh, this message translates to:
  /// **'拷贝地址'**
  String get webTransferCopyAddress;

  /// No description provided for @webTransferAsk.
  ///
  /// In zh, this message translates to:
  /// **'{name} 想用网页传输连接'**
  String webTransferAsk(String name);

  /// No description provided for @webTransferAskAgain.
  ///
  /// In zh, this message translates to:
  /// **'{name} 想再次连接'**
  String webTransferAskAgain(String name);

  /// No description provided for @webTransferCompare.
  ///
  /// In zh, this message translates to:
  /// **'核对它显示的数字'**
  String get webTransferCompare;

  /// No description provided for @webTransferAllow.
  ///
  /// In zh, this message translates to:
  /// **'允许'**
  String get webTransferAllow;

  /// No description provided for @webTransferConnected.
  ///
  /// In zh, this message translates to:
  /// **'通过网页连接'**
  String get webTransferConnected;

  /// No description provided for @webTransferVia.
  ///
  /// In zh, this message translates to:
  /// **'通过网页连接 · {browser}'**
  String webTransferVia(String browser);

  /// No description provided for @webTransferEnded.
  ///
  /// In zh, this message translates to:
  /// **'{device} 的网页已断开'**
  String webTransferEnded(String device);

  /// No description provided for @webTransferAwaitingDownload.
  ///
  /// In zh, this message translates to:
  /// **'等对方下载'**
  String get webTransferAwaitingDownload;

  /// No description provided for @webTransferNoFolders.
  ///
  /// In zh, this message translates to:
  /// **'网页不能接收文件夹，可以先压缩成一个文件'**
  String get webTransferNoFolders;

  /// No description provided for @sharedFolders.
  ///
  /// In zh, this message translates to:
  /// **'共享的目录'**
  String get sharedFolders;

  /// No description provided for @sharedFoldersCount.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{无} other{{count} 个磁盘}}'**
  String sharedFoldersCount(int count);

  /// No description provided for @sharedFoldersDisks.
  ///
  /// In zh, this message translates to:
  /// **'磁盘和分区'**
  String get sharedFoldersDisks;

  /// No description provided for @sharedFoldersSystemDisk.
  ///
  /// In zh, this message translates to:
  /// **'系统盘'**
  String get sharedFoldersSystemDisk;

  /// No description provided for @sharedFoldersSystemDiskNote.
  ///
  /// In zh, this message translates to:
  /// **'系统盘，只共享主目录'**
  String get sharedFoldersSystemDiskNote;

  /// No description provided for @sharedFoldersExcluded.
  ///
  /// In zh, this message translates to:
  /// **'不共享的目录'**
  String get sharedFoldersExcluded;

  /// No description provided for @sharedFoldersExclude.
  ///
  /// In zh, this message translates to:
  /// **'添加不共享的目录…'**
  String get sharedFoldersExclude;

  /// No description provided for @sharedFoldersReveal.
  ///
  /// In zh, this message translates to:
  /// **'在{app}中显示'**
  String sharedFoldersReveal(String app);

  /// No description provided for @sharedFoldersInclude.
  ///
  /// In zh, this message translates to:
  /// **'恢复共享'**
  String get sharedFoldersInclude;

  /// No description provided for @sharedFoldersMissing.
  ///
  /// In zh, this message translates to:
  /// **'找不到'**
  String get sharedFoldersMissing;

  /// No description provided for @sharedFoldersAlready.
  ///
  /// In zh, this message translates to:
  /// **'这个目录已经不共享了'**
  String get sharedFoldersAlready;

  /// No description provided for @sharedFoldersFooter.
  ///
  /// In zh, this message translates to:
  /// **'其他设备只能浏览这里共享的目录，系统目录、应用数据和密钥始终不共享。'**
  String get sharedFoldersFooter;

  /// No description provided for @shellPhoneUseAsMicrophone.
  ///
  /// In zh, this message translates to:
  /// **'用作 {device} 的麦克风'**
  String shellPhoneUseAsMicrophone(String device);

  /// No description provided for @microphoneShareNotification.
  ///
  /// In zh, this message translates to:
  /// **'正在当 {device} 的麦克风'**
  String microphoneShareNotification(String device);

  /// No description provided for @microphoneSharePermission.
  ///
  /// In zh, this message translates to:
  /// **'需要麦克风权限'**
  String get microphoneSharePermission;

  /// No description provided for @microphoneShareBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在放声音，不能同时当麦克风'**
  String get microphoneShareBusy;

  /// No description provided for @microphoneShareUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'{device} 没有装 Whisper 麦克风'**
  String microphoneShareUnavailable(String device);

  /// No description provided for @microphoneShareBusyThere.
  ///
  /// In zh, this message translates to:
  /// **'{device} 正在放声音或在用另一台手机，接不上'**
  String microphoneShareBusyThere(String device);

  /// No description provided for @microphoneOtherPhone.
  ///
  /// In zh, this message translates to:
  /// **'{device} 设置了用另一台手机当麦克风，可以在它的设置里改'**
  String microphoneOtherPhone(String device);

  /// No description provided for @microphoneShareStopped.
  ///
  /// In zh, this message translates to:
  /// **'没能当 {device} 的麦克风'**
  String microphoneShareStopped(String device);

  /// No description provided for @microphoneTitle.
  ///
  /// In zh, this message translates to:
  /// **'麦克风'**
  String get microphoneTitle;

  /// No description provided for @microphoneHoldHint.
  ///
  /// In zh, this message translates to:
  /// **'按住说话，点一下常开'**
  String get microphoneHoldHint;

  /// No description provided for @microphoneConnecting.
  ///
  /// In zh, this message translates to:
  /// **'连接中'**
  String get microphoneConnecting;

  /// No description provided for @microphoneListening.
  ///
  /// In zh, this message translates to:
  /// **'收音中'**
  String get microphoneListening;

  /// No description provided for @microphoneInUse.
  ///
  /// In zh, this message translates to:
  /// **'使用中'**
  String get microphoneInUse;

  /// No description provided for @microphoneNotInUse.
  ///
  /// In zh, this message translates to:
  /// **'没有应用在用'**
  String get microphoneNotInUse;

  /// No description provided for @islandMicrophoneLive.
  ///
  /// In zh, this message translates to:
  /// **'正在当麦克风'**
  String get islandMicrophoneLive;

  /// No description provided for @microphoneUsedBy.
  ///
  /// In zh, this message translates to:
  /// **'{device} 上有应用在用'**
  String microphoneUsedBy(String device);

  /// No description provided for @microphoneNotUsed.
  ///
  /// In zh, this message translates to:
  /// **'还没有应用在用。在会议软件里选 Whisper Microphone'**
  String get microphoneNotUsed;

  /// No description provided for @microphoneMuted.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get microphoneMuted;

  /// No description provided for @microphoneMute.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get microphoneMute;

  /// No description provided for @microphoneUnmute.
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get microphoneUnmute;

  /// No description provided for @microphoneTapToMute.
  ///
  /// In zh, this message translates to:
  /// **'点一下静音'**
  String get microphoneTapToMute;

  /// No description provided for @microphoneReleaseToMute.
  ///
  /// In zh, this message translates to:
  /// **'松手静音'**
  String get microphoneReleaseToMute;

  /// No description provided for @microphoneAuto.
  ///
  /// In zh, this message translates to:
  /// **'自动'**
  String get microphoneAuto;

  /// No description provided for @microphoneAutoWaiting.
  ///
  /// In zh, this message translates to:
  /// **'{device} 上有应用录音时自动打开'**
  String microphoneAutoWaiting(String device);

  /// No description provided for @microphoneAutoWaitingShort.
  ///
  /// In zh, this message translates to:
  /// **'有应用录音时自动打开'**
  String get microphoneAutoWaitingShort;

  /// No description provided for @microphoneTurnOnFirst.
  ///
  /// In zh, this message translates to:
  /// **'在 {device} 的设置里打开 Whisper 麦克风'**
  String microphoneTurnOnFirst(String device);

  /// No description provided for @virtualMicrophoneSetting.
  ///
  /// In zh, this message translates to:
  /// **'Whisper 麦克风'**
  String get virtualMicrophoneSetting;

  /// No description provided for @virtualMicrophoneSettingHint.
  ///
  /// In zh, this message translates to:
  /// **'让手机当这台电脑的麦克风'**
  String get virtualMicrophoneSettingHint;

  /// No description provided for @virtualMicrophonePhone.
  ///
  /// In zh, this message translates to:
  /// **'用哪台手机'**
  String get virtualMicrophonePhone;

  /// No description provided for @virtualMicrophonePhoneHint.
  ///
  /// In zh, this message translates to:
  /// **'几台手机都连着时，只用这一台'**
  String get virtualMicrophonePhoneHint;

  /// No description provided for @virtualMicrophoneAnyPhone.
  ///
  /// In zh, this message translates to:
  /// **'任意一台'**
  String get virtualMicrophoneAnyPhone;

  /// No description provided for @virtualMicrophoneInstalled.
  ///
  /// In zh, this message translates to:
  /// **'已安装'**
  String get virtualMicrophoneInstalled;

  /// No description provided for @virtualMicrophoneNotInstalled.
  ///
  /// In zh, this message translates to:
  /// **'未安装'**
  String get virtualMicrophoneNotInstalled;

  /// No description provided for @virtualMicrophoneInstall.
  ///
  /// In zh, this message translates to:
  /// **'安装'**
  String get virtualMicrophoneInstall;

  /// No description provided for @virtualMicrophoneUninstall.
  ///
  /// In zh, this message translates to:
  /// **'卸载'**
  String get virtualMicrophoneUninstall;

  /// No description provided for @virtualMicrophoneWorking.
  ///
  /// In zh, this message translates to:
  /// **'正在处理，声音会停一两秒'**
  String get virtualMicrophoneWorking;

  /// No description provided for @virtualMicrophonePrompt.
  ///
  /// In zh, this message translates to:
  /// **'Whisper 要安装 Whisper 麦克风，让手机能当这台 Mac 的麦克风。'**
  String get virtualMicrophonePrompt;

  /// No description provided for @virtualMicrophonePromptRemove.
  ///
  /// In zh, this message translates to:
  /// **'Whisper 要卸载 Whisper 麦克风。'**
  String get virtualMicrophonePromptRemove;

  /// No description provided for @virtualMicrophoneFailed.
  ///
  /// In zh, this message translates to:
  /// **'没能完成，请再试一次'**
  String get virtualMicrophoneFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
