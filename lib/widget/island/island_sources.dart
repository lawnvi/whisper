import 'package:flutter/widgets.dart';

import '../../helper/helper.dart';
import '../../page/window_stream/flow_offer_banner.dart';
import '../../remote_files/fs_copies.dart';
import 'island_center.dart';
import 'sources/audio_source.dart';
import 'sources/copy_source.dart';
import 'sources/microphone_source.dart';
import 'sources/streamed_source.dart';

/// Puts every kind of activity on the app's island, once.
abstract final class IslandSetup {
  static OfferIslandSource? _offers;
  static bool _desktopInstalled = false;

  /// The app's island with all its sources; [navigatorKey] opens windows
  /// sent here.
  ///
  /// A desktop has fewer: it opens a window sent here at once, and its sidebar
  /// shows sound that plays here and leads to the page with its controls.
  static IslandCenter install(GlobalKey<NavigatorState> navigatorKey) {
    final center = IslandCenter.shared;
    if (isDesktop()) {
      if (!_desktopInstalled) {
        _desktopInstalled = true;
        center.addSource(CopyIslandSource(FileCopies.shared));
      }
      return center;
    }
    final offers = _offers;
    if (offers != null) {
      offers.navigatorKey = navigatorKey;
      return center;
    }
    _offers = OfferIslandSource()..navigatorKey = navigatorKey;
    center
      ..addSource(_offers!)
      ..addSource(StreamedIslandSource())
      ..addSource(CopyIslandSource(FileCopies.shared))
      ..addSource(AudioIslandSource())
      ..addSource(MicrophoneIslandSource());
    return center;
  }
}
