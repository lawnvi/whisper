import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:whisper/model/LocalDatabase.dart';
import 'package:whisper/new_ui/input/input_controller.dart';
import 'package:whisper/new_ui/input/input_footer.dart';
import 'package:whisper/new_ui/input/input_rules.dart';
import 'package:whisper/new_ui/input/input_screen_block.dart';
import 'package:whisper/new_ui/share/share_parts.dart';
import 'package:whisper/new_ui/shell/shell_parts.dart';
import 'package:whisper/state/chat_session_list.dart';
import 'package:whisper/theme/whisper_device_art.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/widget/island/island_home.dart';

const _canvasMinHeight = 240.0;

/// How near, on the canvas, a dragged screen goes to where it would land.
const _magnet = 24.0;

/// docs/design/surfaces.md「键鼠」: screens arranged like the system's display
/// settings. Fills the area right of the sidebar, toolbar included.
class ShellInputPage extends StatefulWidget {
  const ShellInputPage({
    super.key,
    required this.rightInset,
    required this.selfDevice,
    required this.sessions,
    this.controller,
    this.titleKey,
    this.controlsKey,
  });

  /// Room for the window buttons, as on a device's page.
  final double rightInset;
  final DeviceData? selfDevice;

  /// Every device in the sidebar's order. Phones are left out here.
  final List<ChatSessionItem> sessions;
  final ShellInputController? controller;
  final GlobalKey? titleKey, controlsKey;

  @override
  State<ShellInputPage> createState() => _ShellInputPageState();
}

class _Drag {
  _Drag({
    required this.peerId,
    required this.fromCandidate,
    required this.grabX,
    required this.grabY,
    required this.x,
    required this.y,
  });

  final String peerId;
  final bool fromCandidate;

  /// Where in the screen it is held, in arrangement units.
  final double grabX, grabY;
  int x, y;
  math.Point<int>? snap;
  bool inside = false;
}

class _ShellInputPageState extends State<ShellInputPage>
    with WidgetsBindingObserver {
  late final ShellInputController _controller =
      widget.controller ?? ShellInputController.shared;
  final _canvasKey = GlobalKey();
  InputFit _fit = const InputFit(.08, 0, 0);
  _Drag? _drag;

  List<DeviceData> get _devices => [
    for (final session in widget.sessions) session.device,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.attach(devices: _devices, self: widget.selfDevice);
  }

  @override
  void didUpdateWidget(ShellInputPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.sessions, widget.sessions) ||
        old.selfDevice != widget.selfDevice) {
      // Reporting what changed notifies listeners, which may be in this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _controller.updateDevices(devices: _devices, self: widget.selfDevice);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.detach();
    super.dispose();
  }

  @override
  void didChangeMetrics() => unawaited(_controller.refreshLocalTopology());

  // ---- Dragging: a screen on the canvas, or a candidate coming in ----

  RenderBox? get _canvasBox =>
      _canvasKey.currentContext?.findRenderObject() as RenderBox?;

  Offset _toModel(Offset global) {
    final box = _canvasBox;
    final local = box?.globalToLocal(global) ?? Offset.zero;
    return Offset(
      (local.dx - _fit.dx) / _fit.scale,
      (local.dy - _fit.dy) / _fit.scale,
    );
  }

  void _startScreenDrag(InputScreen screen, Offset global) {
    final model = _toModel(global);
    setState(() {
      _drag = _Drag(
        peerId: screen.peerId,
        fromCandidate: false,
        grabX: model.dx - screen.bounds.x,
        grabY: model.dy - screen.bounds.y,
        x: screen.bounds.x,
        y: screen.bounds.y,
      );
      _updateDrag(global);
    });
  }

  void _startCandidateDrag(String peerId, Offset global) {
    final preview = _controller.previewScreen(peerId);
    if (preview == null) return;
    final model = _toModel(global);
    final grabX = preview.bounds.width / 2, grabY = preview.bounds.height / 2;
    setState(() {
      _drag = _Drag(
        peerId: peerId,
        fromCandidate: true,
        grabX: grabX,
        grabY: grabY,
        x: (model.dx - grabX).round(),
        y: (model.dy - grabY).round(),
      );
      _updateDrag(global);
    });
  }

  void _updateDrag(Offset global) {
    final drag = _drag;
    final box = _canvasBox;
    if (drag == null || box == null) return;
    final local = box.globalToLocal(global);
    final model = Offset(
      (local.dx - _fit.dx) / _fit.scale,
      (local.dy - _fit.dy) / _fit.scale,
    );
    drag.x = (model.dx - drag.grabX).round();
    drag.y = (model.dy - drag.grabY).round();
    drag.inside = (Offset.zero & box.size).contains(local);
    drag.snap = drag.inside
        ? _controller.snapFor(drag.peerId, drag.x, drag.y)
        : null;
  }

  void _endDrag() {
    final drag = _drag;
    if (drag == null) return;
    setState(() => _drag = null);
    final snap = drag.snap;
    if (drag.inside && snap != null) {
      unawaited(_controller.place(drag.peerId, snap.x, snap.y));
    } else if (!drag.fromCandidate) {
      // Dragged out of the canvas: it leaves.
      unawaited(_controller.remove(drag.peerId));
    }
  }

  void _cancelDrag() {
    if (_drag != null) setState(() => _drag = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final l10n = context.shellL10n;
    return IslandHome(
      home: IslandHomes.input,
      child: ColoredBox(
        color: c.canvas,
        child: Material(
          type: MaterialType.transparency,
          child: ShareEntrance(
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) {
                final controlledBy = _controller.controlledBy;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ShareToolbar(
                      title: l10n.shellInput,
                      rightInset: widget.rightInset,
                      titleKey: widget.titleKey,
                      controlsKey: widget.controlsKey,
                      // The one being controlled cannot start anything.
                      trailing: controlledBy != null
                          ? null
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_controller.on) ...[
                                  ShareButton(
                                    label: _controller.locked
                                        ? l10n.inputUnlock
                                        : l10n.inputLock,
                                    kind: ShareButtonKind.tinted,
                                    onTap: () => unawaited(
                                      _controller.setLocked(
                                        !_controller.locked,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                ShareSwitch(
                                  label: l10n.inputSwitchLabel,
                                  value: _controller.on,
                                  onChanged: _controller.switchEnabled
                                      ? (on) => unawaited(_controller.setOn(on))
                                      : null,
                                ),
                              ],
                            ),
                    ),
                    Expanded(
                      child: controlledBy != null
                          ? _Controlled(
                              peerId: controlledBy,
                              sessions: widget.sessions,
                              controller: _controller,
                            )
                          : _arrangement(context),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _arrangement(BuildContext context) {
    final candidates = _controller.candidates;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _canvasMinHeight),
                child: _canvas(context),
              ),
            ),
            if (candidates.isNotEmpty) ...[
              const SizedBox(height: 14),
              ConstrainedBox(
                // Two rows at most: the canvas keeps its room.
                constraints: const BoxConstraints(maxHeight: 76),
                child: SingleChildScrollView(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final candidate in candidates)
                          _CandidateChip(
                            key: ValueKey(candidate.device.uid),
                            candidate: candidate,
                            onAdd: () => unawaited(
                              _controller.add(candidate.device.uid),
                            ),
                            onDragStart: (global) => _startCandidateDrag(
                              candidate.device.uid,
                              global,
                            ),
                            onDragUpdate: (global) =>
                                setState(() => _updateDrag(global)),
                            onDragEnd: _endDrag,
                            onDragCancel: _cancelDrag,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            InputFooterBar(controller: _controller),
          ],
        ),
      ),
    );
  }

  Widget _canvas(BuildContext context) {
    final screens = _controller.screens;
    var left = screens.first.bounds.left, top = screens.first.bounds.top;
    var right = screens.first.bounds.right;
    var bottom = screens.first.bounds.bottom;
    for (final screen in screens.skip(1)) {
      left = math.min(left, screen.bounds.left);
      top = math.min(top, screen.bounds.top);
      right = math.max(right, screen.bounds.right);
      bottom = math.max(bottom, screen.bounds.bottom);
    }
    return _CanvasFrame(
      key: _canvasKey,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (_controller.selected != null) _controller.select(null);
        },
        child: LayoutBuilder(
          builder: (context, constraints) => _smooth(
            left.toDouble(),
            (l) => _smooth(
              top.toDouble(),
              (t) => _smooth(
                right.toDouble(),
                (r) => _smooth(bottom.toDouble(), (b) {
                  // The canvas follows the window at once; only the screens
                  // being added or removed animate the scale.
                  final fit = InputFit.of(
                    left: l,
                    top: t,
                    right: r,
                    bottom: b,
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                  );
                  _fit = fit;
                  return _stack(fit, screens);
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _smooth(double value, Widget Function(double) child) => SpringBuilder(
    value: value,
    spring: WhisperSprings.smooth,
    builder: (context, v, _) => child(v),
  );

  Widget _stack(InputFit fit, List<InputScreen> screens) {
    final drag = _drag;
    final moving = drag == null
        ? null
        : drag.fromCandidate
        ? _controller.previewScreen(drag.peerId)
        : screens.where((s) => s.peerId == drag.peerId).firstOrNull;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final screen in screens)
          if (screen.peerId != moving?.peerId) _screen(fit, screen),
        if (moving != null && drag != null)
          _screen(fit, moving, at: _heldAt(drag, fit)),
        if (_controller.on) _pointer(fit, screens),
      ],
    );
  }

  /// Where the screen being dragged is drawn: on the hand, or, once the hand
  /// is near where it would land, already there, so what is seen is what a
  /// release does.
  math.Point<int> _heldAt(_Drag drag, InputFit fit) {
    final hand = math.Point(drag.x, drag.y);
    final snap = drag.snap;
    if (snap == null) return hand;
    return snap.distanceTo(hand) * fit.scale <= _magnet ? snap : hand;
  }

  Widget _screen(InputFit fit, InputScreen screen, {math.Point<int>? at}) {
    final held = at != null;
    final targetX = (at?.x ?? screen.bounds.x).toDouble();
    final targetY = (at?.y ?? screen.bounds.y).toDouble();
    final spring = held ? WhisperSprings.follow : WhisperSprings.snappy;
    return SpringBuilder(
      key: ValueKey('screen-${screen.peerId}'),
      value: targetX,
      spring: spring,
      builder: (context, x, _) => SpringBuilder(
        value: targetY,
        spring: spring,
        builder: (context, y, _) => Positioned(
          left: fit.dx + x * fit.scale,
          top: fit.dy + y * fit.scale,
          width: screen.bounds.width * fit.scale,
          height: screen.bounds.height * fit.scale,
          child: InputScreenBlock(
            screen: screen,
            scale: fit.scale,
            held: held,
            selected: _controller.selected == screen.peerId,
            selfName: _selfName,
            onTap: () =>
                _controller.select(screen.isSelf ? null : screen.peerId),
            onDragStart: screen.isSelf
                ? null
                : (global) => _startScreenDrag(screen, global),
            onDragUpdate: (global) => setState(() => _updateDrag(global)),
            onDragEnd: _endDrag,
            onDragCancel: _cancelDrag,
            onNudge: screen.isSelf
                ? null
                : (dx, dy) =>
                      unawaited(_controller.nudge(screen.peerId, dx, dy)),
          ),
        ),
      ),
    );
  }

  String get _selfName => widget.selfDevice?.name ?? '';

  Widget _pointer(InputFit fit, List<InputScreen> screens) {
    final peerId = _controller.pointerPeerId;
    final on = screens.where((s) => s.peerId == peerId).firstOrNull;
    final bounds = (on ?? screens.first).bounds;
    return SpringBuilder(
      key: const ValueKey('pointer'),
      value: bounds.x + bounds.width * .62,
      builder: (context, x, _) => SpringBuilder(
        value: bounds.y + bounds.height * .62,
        builder: (context, y, _) => Positioned(
          left: fit.dx + x * fit.scale,
          top: fit.dy + y * fit.scale,
          child: const IgnorePointer(child: _Arrow()),
        ),
      ),
    );
  }
}

/// `.kb-canvas`: a dip in the page, not a card. The shadow is on the inside.
class _CanvasFrame extends StatelessWidget {
  const _CanvasFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final radius = BorderRadius.circular(WhisperRadius.m);
    return Semantics(
      container: true,
      label: context.shellL10n.remoteInputWorkspaceCanvasTitle,
      child: ClipRRect(
        borderRadius: radius,
        child: CustomPaint(
          painter: _CanvasInset(
            fill: c.fill,
            line: c.sep,
            hairline: math.max(.5, 1 / MediaQuery.devicePixelRatioOf(context)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _CanvasInset extends CustomPainter {
  const _CanvasInset({
    required this.fill,
    required this.line,
    required this.hairline,
  });

  final Color fill, line;
  final double hairline;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(WhisperRadius.m),
    );
    canvas.drawRRect(shape, Paint()..color = fill);
    const inset = WhisperScreens.canvasInset;
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(inset.blurRadius * 3))
      ..addRRect(shape);
    canvas.save();
    canvas.clipRRect(shape);
    canvas.translate(inset.offset.dx, inset.offset.dy);
    canvas.drawPath(outside, inset.toPaint());
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(hairline / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hairline
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(_CanvasInset old) =>
      old.fill != fill || old.line != line || old.hairline != hairline;
}

/// `.kb-ghost`: where it will land.
/// `CURSOR`: the real arrow, 15 × 21.
class _Arrow extends StatelessWidget {
  const _Arrow();

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(15, 21), painter: _ArrowPainter());
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();

  static final _path = Path()
    ..moveTo(1, 1)
    ..lineTo(1, 16.5)
    ..lineTo(4.8, 13.1)
    ..lineTo(7.5, 19.3)
    ..lineTo(10.2, 18.1)
    ..lineTo(7.5, 12)
    ..lineTo(12.7, 12)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    const shadow = WhisperScreens.pointerShadow;
    canvas.drawPath(
      _path.shift(shadow.offset),
      Paint()
        ..color = shadow.color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow.blurSigma),
    );
    canvas.drawPath(_path, Paint()..color = WhisperScreens.pointerFill);
    canvas.drawPath(
      _path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeJoin = StrokeJoin.round
        ..color = WhisperScreens.pointerStroke,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => false;
}

const _grey = <double>[
  .2126, .7152, .0722, 0, 0, //
  .2126, .7152, .0722, 0, 0, //
  .2126, .7152, .0722, 0, 0, //
  0, 0, 0, 1, 0, //
];

/// `.bchip`: 34 high, a little screen and a name. Tap or drag to bring it in.
class _CandidateChip extends StatefulWidget {
  const _CandidateChip({
    super.key,
    required this.candidate,
    required this.onAdd,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  final InputCandidate candidate;
  final VoidCallback onAdd;
  final ValueChanged<Offset> onDragStart, onDragUpdate;
  final VoidCallback onDragEnd, onDragCancel;

  @override
  State<_CandidateChip> createState() => _CandidateChipState();
}

class _CandidateChipState extends State<_CandidateChip> {
  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final l10n = context.shellL10n;
    const type = WhisperType(touch: false);
    final candidate = widget.candidate;
    final enabled = candidate.enabled;
    final device = candidate.device;
    final mini = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(WhisperRadius.xs - 2),
        border: Border.all(color: WhisperScreens.shadow.last.color, width: .5),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: deviceArtFor(device, size: 1).wallpaper.gradient,
          borderRadius: BorderRadius.circular(WhisperRadius.xs - 2),
        ),
        child: const SizedBox(width: 32, height: 22),
      ),
    );
    final note = switch (candidate.state) {
      InputCandidateState.unsupported => l10n.inputCandidateUnsupported,
      InputCandidateState.available => null,
    };
    return ShareHover(
      enabled: enabled,
      builder: (context, hover) => Opacity(
        opacity: enabled ? 1 : .55,
        child: Pressable(
          radius: WhisperRadius.capsule,
          label: l10n.inputAddLabel(device.label),
          onTap: enabled ? widget.onAdd : null,
          child: GestureDetector(
            onPanStart: enabled
                ? (details) => widget.onDragStart(details.globalPosition)
                : null,
            onPanUpdate: enabled
                ? (details) => widget.onDragUpdate(details.globalPosition)
                : null,
            onPanEnd: enabled ? (_) => widget.onDragEnd() : null,
            onPanCancel: enabled ? widget.onDragCancel : null,
            child: Container(
              height: 34,
              padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
              decoration: BoxDecoration(
                color: enabled ? Color.lerp(c.group, c.raised, hover) : c.fill,
                borderRadius: BorderRadius.circular(WhisperRadius.capsule),
                boxShadow: enabled
                    ? WhisperShadow.e1(Theme.of(context).brightness)
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (enabled)
                    mini
                  else
                    ColorFiltered(
                      colorFilter: const ColorFilter.matrix(_grey),
                      child: mini,
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      device.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: type.note,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                      ),
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      note,
                      maxLines: 1,
                      style: TextStyle(fontSize: type.tiny, color: c.ink2),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.empty`: this device is being controlled, and can only stop that.

class _Controlled extends StatelessWidget {
  const _Controlled({
    required this.peerId,
    required this.sessions,
    required this.controller,
  });

  final String peerId;
  final List<ChatSessionItem> sessions;
  final ShellInputController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.wc;
    final l10n = context.shellL10n;
    const type = WhisperType(touch: false);
    DeviceData? device;
    for (final session in sessions) {
      if (session.device.uid == peerId) device = session.device;
    }
    final source = device;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (source == null)
              const DeviceArt(
                kind: DeviceKind.desktop,
                wallpaper: DeviceWallpaper.unpaired,
                size: 96,
              )
            else
              deviceArtFor(source, size: 96),
            const SizedBox(height: 10),
            Text(
              l10n.inputControlledTitle(source?.label ?? ''),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: type.title,
                fontWeight: FontWeight.w600,
                height: 1.4,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 16),
            ShareButton(
              label: l10n.remoteInputWorkspaceStop,
              large: true,
              onTap: () => unawaited(controller.stopBeingControlled()),
            ),
          ],
        ),
      ),
    );
  }
}
