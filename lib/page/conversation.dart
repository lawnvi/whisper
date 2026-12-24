import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';
import 'package:whisper/audio/audio_group_coordinator.dart';
import 'package:whisper/helper/android_background.dart';
import 'package:whisper/helper/desktop_window_attention.dart';
import 'package:whisper/helper/file.dart';
import 'package:whisper/helper/helper.dart';
import 'package:whisper/helper/local.dart';
import 'package:whisper/helper/notification.dart';
import 'package:whisper/helper/privacy_log.dart';
import 'package:whisper/helper/toast.dart';
import 'package:whisper/helper/transfer_failure_message.dart';
import 'package:whisper/l10n/app_localizations.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/model/file_transfer.dart';
import 'package:whisper/model/message.dart';
import 'package:whisper/new_ui/capture/capture_flow.dart';
import 'package:whisper/new_ui/shell/shell_connect.dart';
import 'package:whisper/new_ui/shell/shell_device_drop.dart';
import 'package:whisper/new_ui/shell/shell_drop_frame.dart';
import 'package:whisper/new_ui/shell/shell_phone_device.dart';
import 'package:whisper/page/conversation_drafts.dart';
import 'package:whisper/page/conversation_files.dart';
import 'package:whisper/page/conversation_log.dart';
import 'package:whisper/page/conversation_messages.dart';
import 'package:whisper/page/conversation_outbox.dart';
import 'package:whisper/page/conversation_peer.dart';
import 'package:whisper/page/conversation_phone.dart';
import 'package:whisper/page/transfer_assistant.dart';
import 'package:whisper/remote_files/fs_placement.dart';
import 'package:whisper/remote_input/mobile_control_route.dart';
import 'package:whisper/remote_input/remote_input_coordinator.dart';
import 'package:whisper/socket/svrmanager.dart';
import 'package:whisper/state/conversation_history_pager.dart';
import 'package:whisper/state/message_deletion.dart';
import 'package:whisper/state/pairing_request.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/web_transfer/web_transfer_coordinator.dart';
import 'package:whisper/web_transfer/web_transfer_visitor.dart';
import 'package:whisper/widget/chat_composer.dart';
import 'package:whisper/widget/chat_message_list.dart';
import 'package:whisper/widget/island/island_home.dart';
import 'package:whisper/widget/measure_size.dart';
import 'package:whisper/widget/pairing_dialog.dart';
import 'package:whisper/widget/socket_error_dialog.dart';

class SendMessageScreen extends StatefulWidget {
  final DeviceData device;

  /// In the shell, whose toolbar is this page's header.
  final bool embedded;
  final VoidCallback? onBack;
  final Future<void> Function(String uid)? onDeviceDeleted;

  /// Messages were deleted here: the list's last line may be gone with them.
  final VoidCallback? onMessagesChanged;

  const SendMessageScreen({
    super.key,
    required this.device,
    this.embedded = false,
    this.onBack,
    this.onDeviceDeleted,
    this.onMessagesChanged,
  });

  @override
  _SendMessageScreen createState() => _SendMessageScreen(device);
}

class _SendMessageScreen extends State<SendMessageScreen>
    with WidgetsBindingObserver
    implements ISocketEvent {
  final db = LocalDatabase();
  final socketManager = WsSvrManager();
  final AudioGroupCoordinator _audioGroupCoordinator =
      AudioGroupCoordinator.shared;
  final RemoteInputCoordinator _remoteInputCoordinator =
      RemoteInputCoordinator.shared;
  late final ConversationOutbox _outbox;
  final _files = ConversationFiles();
  DeviceData device;
  DeviceData? self;
  List<MessageData> messageList = [];
  late final _history = ConversationHistoryPager(
    (beforeId, limit) => db.fetchMessageList(
      _isLocalhost ? '' : device.uid,
      beforeId: beforeId,
      limit: limit,
    ),
  );
  bool _historyReady = false;
  bool _isConnecting = false;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _textController = TextEditingController();
  final FocusNode _composerFocusNode = FocusNode();
  bool isInputEmpty = true;
  final Map<String, bool> keyPressedMap = <String, bool>{};
  final key = GlobalKey<SliverAnimatedListState>();
  bool get _isLocalhost => _outbox.toSelf;
  final _web = WebTransferCoordinator.shared;

  /// A browser (web transfer): texts and files, nothing else.
  bool get _isWeb => isWebVisitorUid(device.uid);
  bool get embedded => widget.embedded;

  /// How many things are dragged over the conversation; null when none.
  int? _dropItems;
  bool _resumeReconnectPending = false;

  /// The floating composer, measured: a long draft pushes the messages up.
  final _composerHeight = ValueNotifier<double?>(null);
  bool _messageSelectionActive = false;

  bool get _isCurrentRoute {
    final route = ModalRoute.of(context);
    return route?.isCurrent ?? mounted;
  }

  AppLocalizations get l10n => AppLocalizations.of(context)!;

  Future<void> _syncAndroidKeepAliveService() async {
    if (!Platform.isAndroid || !mounted) {
      return;
    }
    final enabled = await LocalSetting().androidBackgroundKeepAlive();
    final coordinator = AndroidBackgroundKeepAliveCoordinator.shared;
    await coordinator.setEnabled(enabled);
    if (!mounted) {
      return;
    }
    final notification = _buildAndroidKeepAliveNotification();
    await coordinator.setReason(
      AndroidKeepAliveReason.activeSession,
      enabled && _isConnectedSession,
      notification: notification,
    );
  }

  AndroidKeepAliveNotification _buildAndroidKeepAliveNotification() {
    return AndroidKeepAliveNotification(
      title: l10n.androidBackgroundKeepAliveActiveTitle,
      description: l10n.androidBackgroundKeepAliveActiveDesc,
    );
  }

  _SendMessageScreen(this.device);

  @override
  void initState() {
    WidgetsBinding.instance.addObserver(this);
    socketManager.registerEvent(this);
    _audioGroupCoordinator.addListener(_handleAudioGroupChanged);
    _remoteInputCoordinator.addListener(_handleRemoteInputChanged);
    _web.addListener(_historyChanged);
    // Before the listener: the first build has not happened yet.
    final draft = ComposerDrafts.shared.of(device.uid);
    if (draft != null) {
      _textController.text = draft.text;
      isInputEmpty = draft.text.isEmpty;
    }
    _outbox = ConversationOutbox(
      peerId: device.uid,
      restoreConnection: _restoreConnectionIfNeeded,
      onNote: _noteAdded,
      say: _say,
      draft: draft,
    )..addListener(_outboxChanged);
    _textController.addListener(() {
      setState(() {
        isInputEmpty = _textController.text.isEmpty;
      });
    });
    _history.addListener(_historyChanged);
    _scrollController.addListener(_scrollListener);
    _loadMessages();
    super.initState();
  }

  @override
  void dispose() {
    ComposerDrafts.shared.keep(
      device.uid,
      ComposerDraft(
        text: _textController.text,
        files: _outbox.files,
        images: _outbox.images,
      ),
    );
    _outbox.dispose();
    WidgetsBinding.instance.removeObserver(this);
    socketManager.unregisterEvent(this);
    _audioGroupCoordinator.removeListener(_handleAudioGroupChanged);
    _remoteInputCoordinator.removeListener(_handleRemoteInputChanged);
    _web.removeListener(_historyChanged);
    _history.removeListener(_historyChanged);
    _history.dispose();
    _scrollController.removeListener(_scrollListener);
    _scrollController.dispose();
    _composerFocusNode.dispose();
    _textController.dispose();
    _composerHeight.dispose();
    super.dispose();
  }

  void _outboxChanged() {
    if (mounted) setState(() {});
  }

  void _say(
    String Function(AppLocalizations l10n) words, {
    AppToastTone tone = AppToastTone.info,
  }) {
    if (mounted) showAppToast(words(l10n), tone: tone);
  }

  void _handleAudioGroupChanged() {
    unawaited(_syncAndroidKeepAliveService());
    if (mounted) {
      setState(() {});
    }
  }

  void _handleRemoteInputChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _files.forgetDisk();
    if (!Platform.isAndroid) {
      return;
    }

    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _resumeReconnectPending = _isConnectedSession;
        socketManager.refreshConnectionLiveness(device.uid);
        break;
      case AppLifecycleState.resumed:
        final shouldReconnect =
            _resumeReconnectPending || _outbox.pickingWhileConnected;
        _resumeReconnectPending = false;
        if (shouldReconnect && !_isConnectedSession && _canToggleConnection) {
          _restoreConnectionIfNeeded();
          return;
        }
        if (_isConnectedSession) {
          socketManager.refreshConnectionLiveness(device.uid);
        }
        break;
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _loadTransferSnapshotsForMessages(
    Iterable<MessageData> messages,
  ) async {
    final transferIds = messages
        .where((item) => item.type == MessageEnum.File)
        .map((item) => item.uuid)
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (transferIds.isEmpty) {
      return;
    }
    final transfers = await db.fetchFileTransfersByIds(transferIds);
    if (!mounted) {
      return;
    }
    setState(() {
      for (final entry in transfers.entries) {
        final snapshot = db.snapshotForTransfer(entry.value);
        if (_files.restore(snapshot)) _keepFinalPath(snapshot);
      }
    });
  }

  /// A received file's message points at where the file ended up.
  void _keepFinalPath(TransferSnapshot snapshot) {
    if (snapshot.state != FileTransferState.completed ||
        snapshot.finalPath.isEmpty) {
      return;
    }
    final index = messageList.indexWhere(
      (message) => message.uuid == snapshot.messageUuid,
    );
    if (index >= 0 && messageList[index].path != snapshot.finalPath) {
      messageList[index] = messageList[index].copyWith(
        path: snapshot.finalPath,
      );
    }
  }

  void _loadMessages() async {
    final me = await LocalSetting().instance();
    final storedDevice = me.uid == device.uid
        ? null
        : await db.fetchDevice(device.uid);
    final currentDevice = resolveConversationDeviceSnapshot(
      localDevice: me,
      selectedDevice: device,
      storedDevice: storedDevice,
    );
    final isLocal = me.uid == currentDevice.uid;
    if (!mounted) return;
    setState(() {
      self = me;
      device = currentDevice;
      _outbox.toSelf = isLocal;
      _historyReady = true;
    });
    await _loadMoreMessages();
    if (!mounted) return;

    // 开启通知监听
    if (Platform.isAndroid &&
        !isLocal &&
        socketManager.isConnectedTo(currentDevice.uid) &&
        (await LocalSetting().isListenAndroid())) {
      unawaited(startAndroidListening());
    }
    await _syncAndroidKeepAliveService();
  }

  Future<void> _refreshCurrentDeviceState() async {
    final me = await LocalSetting().instance();
    final isLocal = me.uid == device.uid;
    final latestDevice = isLocal
        ? me
        : await LocalDatabase().fetchDevice(device.uid);
    if (!mounted || latestDevice == null) {
      return;
    }
    setState(() {
      self = me;
      device = latestDevice;
      _outbox.toSelf = isLocal;
    });
    await _syncAndroidKeepAliveService();
  }

  void _historyChanged() {
    if (mounted) setState(() {});
  }

  void _scrollListener() {
    if (_historyReady &&
        !_history.failed &&
        _scrollController.position.extentAfter < 120) {
      unawaited(_loadMoreMessages());
    }
  }

  Future<void> _loadMoreMessages() async {
    if (!_historyReady) return;
    final generation = _history.generation;
    final page = await _history.load(
      beforeId: messageList.isEmpty ? 0 : messageList.last.id,
    );
    if (!mounted || generation != _history.generation || page.isEmpty) return;
    _insertItems(messageList.length, page);
    await _loadTransferSnapshotsForMessages(page);
  }

  void _insertItem(int index, MessageData item) {
    final existingIndex = item.uuid.isEmpty
        ? -1
        : messageList.indexWhere((message) => message.uuid == item.uuid);
    if (existingIndex >= 0) {
      setState(() {
        messageList[existingIndex] = item;
      });
      return;
    }
    messageList.insert(index, item);
    key.currentState?.insertItem(
      index,
      duration: const Duration(milliseconds: 500),
    );
  }

  void _insertItems(int index, List<MessageData> page) {
    final items = unseenHistoryMessages(messageList, page)
        .where((message) => !TransferPlacements.shared.isQuiet(message.uuid))
        .toList();
    if (items.isEmpty) return;
    messageList.insertAll(index, items);
    // What was already there just shows. Animating a whole page of history means
    // laying all of it out again on every frame, right as the page opens.
    key.currentState?.insertAllItems(
      index,
      items.length,
      duration: Duration.zero,
    );
  }

  Future<void> _retryTransfer(String transferId) async {
    if (_isWeb) return;
    await socketManager.retryTransfer(transferId);
  }

  Future<void> _cancelTransfer(String transferId) async {
    if (_isWeb) return _web.cancel(transferId);
    await socketManager.cancelTransfer(transferId);
  }

  Future<void> _deleteMessages(
    List<MessageData> messages, {
    bool deleteFiles = false,
  }) async {
    if (deleteFiles) {
      for (final message in messages) {
        if (!canDeleteReceivedMessageFile(message, self?.uid)) continue;
        final transfer = _files.transferOf(message);
        if (transfer != null && !isTerminalFileTransferState(transfer.state)) {
          await _cancelTransfer(transfer.transferId);
        }
        try {
          await deleteReceivedMessageFile(
            message,
            selfUid: self?.uid,
            path: _files.pathOf(message),
          );
          unawaited(
            notifyFileRemovedFromAndroidPickers(_files.pathOf(message)),
          );
        } on FileSystemException catch (error) {
          logConversationFailure(ConversationOperationKind.deleteFile, error);
          rethrow;
        }
      }
    }
    _files.forgetDisk();
    await _deleteItems(messages.map((message) => message.id));
  }

  Future<void> _deleteItems(Iterable<int> messageIds) async {
    final ids = messageIds.toSet();
    if (ids.isEmpty) {
      return;
    }

    await db.deleteMessages(ids);
    widget.onMessagesChanged?.call();
    if (!mounted) {
      return;
    }

    final indexes = <int>[
      for (var i = 0; i < messageList.length; i++)
        if (ids.contains(messageList[i].id)) i,
    ]..sort((a, b) => b.compareTo(a));
    if (indexes.isEmpty) {
      return;
    }

    setState(() {
      for (final index in indexes) {
        messageList.removeAt(index);
        key.currentState?.removeItem(
          index,
          (context, animation) => SizeTransition(
            sizeFactor: animation,
            child: const SizedBox.shrink(),
          ),
          duration: const Duration(milliseconds: 220),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        if (_history.loading)
          const SizedBox(
            height: 28,
            child: Center(
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        if (_history.failed)
          TextButton.icon(
            onPressed: _loadMoreMessages,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(l10n.historyLoadFailed),
          ),
        Expanded(
          child: ValueListenableBuilder<double?>(
            valueListenable: _composerHeight,
            builder: (context, composerHeight, _) => ChatMessageList(
              composerHeight: composerHeight,
              hasComposer: _outbox.canSend,
              // A card in the list says how far it is: no need for the island.
              buildFileMessage: (message, isOpponent) => IslandHome(
                home: IslandHomes.message(message.uuid),
                child: ConversationFileMessage(
                  message: message,
                  mine: !isOpponent,
                  peer: device,
                  connected: _isConnectedSession,
                  files: _files,
                  onRetry: _retryTransfer,
                  onCancel: _cancelTransfer,
                ),
              ),
              buildTextMessage: (message, isOpponent, _) =>
                  ConversationTextMessage(
                    message: message,
                    mine: !isOpponent,
                    selecting: _messageSelectionActive,
                  ),
              controller: _scrollController,
              listKey: key,
              messages: messageList,
              onOpenContainingFolder: (path) => openDir(path, parent: true),
              onOpenFile: (message) => openConversationFile(
                context,
                message: message,
                messages: messageList,
                files: _files,
              ),
              onCopyText: copyToClipboard,
              onCopyFile: (message) =>
                  copyConversationFile(l10n, message: message, files: _files),
              onDeleteMessage: (message, {deleteFile = false}) =>
                  _deleteMessages([message], deleteFiles: deleteFile),
              onDeleteMessages: _deleteMessages,
              onSelectionModeChanged: (active) {
                if (_messageSelectionActive != active) {
                  setState(() => _messageSelectionActive = active);
                }
              },
              selfUid: self?.uid,
              transferStateOf: (message) => _files.transferOf(message)?.state,
              mediaPathOf: _files.pathOf,
            ),
          ),
        ),
      ],
    );

    final body = LayoutBuilder(
      builder: (context, box) {
        // A phone's width, not a phone: beside a sidebar it floats in the
        // middle, as on a desktop.
        final touch = WhisperLayout.of(context).compact && !isDesktop();
        return Stack(
          children: [
            Positioned.fill(child: content),
            // Nothing to write to: not a box that says so.
            if (!_messageSelectionActive && _outbox.canSend)
              Positioned(
                left: 0,
                right: 0,
                bottom: touch ? 24 : 16,
                child: MeasureSize(
                  onChange: (size) => _composerHeight.value = size.height,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: SizedBox(
                        width: touch
                            ? box.maxWidth - 36
                            : math.min(860, box.maxWidth - 48),
                        child: _buildComposer(),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    Widget base = embedded
        ? Material(color: Colors.transparent, child: body)
        : Scaffold(
            backgroundColor: context.wc.content,
            appBar: ConversationPhoneBar(
              name: device.label,
              onBack: _goBack,
              onOpenDevice: () => unawaited(_openDevicePage()),
              onControl: _isConnectedSession && _isControllable
                  ? () => unawaited(_openMobileControl())
                  : null,
            ),
            body: body,
          );

    if (isMobile()) {
      return base;
    }

    return DropRegion(
      formats: const [Formats.fileUri],
      hitTestBehavior: HitTestBehavior.opaque,
      onDropEnter: (event) {
        setState(
          () => _dropItems = isChatMessageDrag(event.session)
              ? null
              : event.session.items.length,
        );
      },
      onDropLeave: (_) {
        setState(() => _dropItems = null);
      },
      onDropOver: (event) {
        // A message dragged and let go in the conversation is a change of mind.
        if (isChatMessageDrag(event.session)) return DropOperation.none;
        final canCopy = event.session.allowedOperations.contains(
          DropOperation.copy,
        );
        final hasOnlyFiles =
            event.session.items.isNotEmpty &&
            event.session.items.every(
              (item) => item.canProvide(Formats.fileUri),
            );
        return _outbox.canSend && canCopy && hasOnlyFiles
            ? DropOperation.copy
            : DropOperation.none;
      },
      onPerformDrop: (event) async {
        if (mounted) setState(() => _dropItems = null);
        final paths = await Future.wait(
          event.session.items.map(readDroppedFilePath),
        );
        if (paths.any((path) => path == null)) {
          if (mounted) {
            showAppToast(l10n.fileDropRejected, tone: AppToastTone.error);
          }
          return;
        }
        unawaited(_outbox.sendDropped(paths.cast<String>()));
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          base,
          if (_dropItems case final count?)
            ShellDropFrame(
              device: device,
              canSend: _outbox.canSend,
              count: count,
            ),
        ],
      ),
    );
  }

  bool get _isConnectedSession {
    return socketManager.isConnectedTo(device.uid);
  }

  bool get _canToggleConnection {
    return _isLocalhost ||
        _isConnectedSession ||
        device.around == true ||
        device.host.isNotEmpty;
  }

  /// A phone can be this device's keyboard and mouse. Not known while there is
  /// no connection: then it may be.
  bool get _isControllable =>
      supportsManualRemoteInputSource() &&
      !_isLocalhost &&
      (!_isConnectedSession ||
          socketManager.supportsManualInputFor(device.uid));

  void _goBack() {
    if (widget.onBack case final onBack?) {
      onBack();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _openDevicePage() async {
    await Navigator.push(
      context,
      WhisperPageRoute<void>(
        builder: (context) => ShellPhoneDevicePage(
          device: device,
          connected: _isConnectedSession,
          entries: _isWeb
              ? const []
              : conversationPhoneEntries(
                  this.context,
                  device: device,
                  connected: _isConnectedSession,
                  controllable: _isControllable,
                  onControl: () => unawaited(_openMobileControl()),
                ),
          onSearchHistory: _openTransferAssistant,
          onDiagnostics: () => showAppToast(
            _isConnectedSession
                ? l10n.connectedNow
                : l10n.deviceFeatureNeedsConnection,
          ),
          onRemove: (uid) async {
            final delete = widget.onDeviceDeleted;
            if (delete == null) {
              await socketManager.deletePeer(uid);
            } else {
              await delete(uid);
            }
            if (context.mounted) {
              Navigator.popUntil(context, (route) => route.isFirst);
            }
          },
        ),
      ),
    );
    await _refreshCurrentDeviceState();
  }

  Future<void> _openMobileControl() => Navigator.push<void>(
    context,
    MaterialPageRoute<void>(
      builder: (_) => mobileControlPage(device: device, self: self, l10n: l10n),
    ),
  );

  Future<void> _openTransferAssistant() {
    return Navigator.push<void>(
      context,
      WhisperPageRoute<void>(
        builder: (context) => TransferAssistantScreen(peerId: device.uid),
      ),
    );
  }

  Widget _buildComposer() {
    return ChatComposer(
      clipboardEnabled: self?.clipboard == true,
      canSend: _outbox.canSend,
      isInputEmpty: isInputEmpty,
      isLoading: _outbox.busy,
      isDesktopStyle: isDesktop(),
      keyPressedMap: keyPressedMap,
      controller: _textController,
      focusNode: _composerFocusNode,
      pendingClipboardFiles: _outbox.files,
      pendingClipboardImages: _outbox.images,
      onPickFiles: _outbox.pickFiles,
      onPickFolder: isDesktop() && !_isLocalhost && !_isWeb
          ? _outbox.pickFolder
          : null,
      onSendClipboard: _outbox.sendClipboard,
      onSendText: _outbox.sendTyped,
      onPasteClipboard: _outbox.paste,
      onSendClipboardFiles: _outbox.sendFiles,
      onClearClipboardFiles: _outbox.clearFiles,
      onSendClipboardImages: _outbox.sendImages,
      onRemoveClipboardImage: _outbox.removeImage,
      onEditClipboardImage: _markUpImage,
      composerHint: l10n.shellComposerHint(device.label),
      disabledHint: _isWeb
          ? l10n.webTransferEnded(device.label)
          : l10n.shellComposerOffline(device.label),
    );
  }

  /// The picture on its way out, marked up: the marked-up one goes instead.
  Future<void> _markUpImage(int index) async {
    final draft = _outbox.images[index];
    final marked = await markUpDraftImage(
      Navigator.of(context),
      bytes: draft.bytes.isEmpty ? null : draft.bytes,
      path: draft.path,
      doneLabel: l10n.confirm,
    );
    if (marked != null && mounted) _outbox.replaceImage(draft, marked);
  }

  void _noteAdded(MessageData note) {
    if (mounted) onMessage(note);
    widget.onMessagesChanged?.call();
  }

  /// [chosen] is false when a connection that dropped is only being restored.
  Future<bool> _connectServer({bool chosen = true}) async {
    if (!mounted || _isConnecting) return false;
    setState(() => _isConnecting = true);
    try {
      if (await isLocalhost(device.host)) {
        afterAuth(true, device);
        return true;
      }
      if (!mounted) return false;
      final connected = await connectWithFeedback(
        context,
        host: device.host,
        port: device.port,
        peerId: device.uid,
        chosen: chosen,
        canShow: () => mounted && _isCurrentRoute,
        onRetry: _connectServer,
      );
      if (connected == null) return false;
      if (mounted) {
        setState(() => device = connected);
        unawaited(_refreshCurrentDeviceState());
      }
      return true;
    } finally {
      if (mounted) setState(() => _isConnecting = false);
    }
  }

  Future<bool> _restoreConnectionIfNeeded() async {
    if (_isConnectedSession) {
      return true;
    }
    if (!_canToggleConnection) {
      return false;
    }
    return _connectServer(chosen: false);
  }

  @override
  void onPairing(PairingRequest request, void Function(bool) resolve) {
    if (!mounted || !_isCurrentRoute) {
      resolve(false);
      return;
    }
    unawaited(_presentPairingRequest(request, resolve));
  }

  Future<void> _presentPairingRequest(
    PairingRequest request,
    void Function(bool) resolve,
  ) async {
    await revealDesktopWindowForAttention();
    if (request.presentation?.isDismissed == true) {
      return;
    }
    if (!mounted || !_isCurrentRoute) {
      resolve(false);
      return;
    }
    await showPairingDialog(context, request: request, resolve: resolve);
  }

  @override
  void onClose() {
    unawaited(
      AndroidBackgroundKeepAliveCoordinator.shared.setReason(
        AndroidKeepAliveReason.activeSession,
        false,
      ),
    );
    _refreshCurrentDeviceState();
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void onConnect() {
    _refreshCurrentDeviceState();
    _syncAndroidKeepAliveService();
  }

  var _isAlert = false;

  @override
  void onError(String message, {String? peerId}) {
    if (_isAlert || !_isCurrentRoute) return;
    _isAlert = true;
    unawaited(() async {
      await confirmReleasePeerConnection(context, peerId: peerId);
      _isAlert = false;
    }());
  }

  @override
  void onNotice(String message) {
    if (!_isCurrentRoute) {
      return;
    }
    showAppToast(
      transferFailureNotice(l10n, message),
      tone: AppToastTone.error,
    );
  }

  @override
  void afterAuth(bool allow, DeviceData? deviceData) {
    if (!mounted || !_isCurrentRoute || !allow || deviceData == null) {
      return;
    }
    if (deviceData.uid != device.uid) {
      if (!embedded && widget.onBack == null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => SendMessageScreen(
              device: deviceData,
              onDeviceDeleted: widget.onDeviceDeleted,
            ),
          ),
        );
      }
    } else {
      setState(() {
        device = deviceData;
      });
    }
    _refreshCurrentDeviceState();
  }

  @override
  void onMessage(MessageData messageData) {
    privacyLog.event(PrivacyEvent.messageReceived, <PrivacyField, Object>{
      PrivacyField.kind: messageData.type,
      PrivacyField.bytes: utf8.encode(messageData.content ?? '').length,
      PrivacyField.clipboard: messageData.clipboard,
    });
    // Copies made in the file manager are not part of the conversation.
    if (TransferPlacements.shared.isQuiet(messageData.uuid)) {
      return;
    }
    // Everything sent from here has this device as its sender: only the notes
    // belong in 本机.
    if (_isLocalhost
        ? messageData.receiver.isEmpty
        : messageData.sender == device.uid ||
              messageData.receiver == device.uid) {
      _insertItem(0, messageData);
      unawaited(_loadTransferSnapshotsForMessages(<MessageData>[messageData]));
    }
  }

  @override
  void onTransferUpdated(TransferSnapshot snapshot) {
    if (snapshot.peerUid != device.uid ||
        TransferPlacements.shared.isQuiet(snapshot.transferId)) {
      return;
    }
    if (!_files.update(snapshot)) return;
    if (mounted) setState(() => _keepFinalPath(snapshot));
    unawaited(_syncAndroidKeepAliveService());
  }
}
