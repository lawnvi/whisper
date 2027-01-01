import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:media_kit/media_kit.dart';
import 'package:win32/win32.dart' show COINIT, CoInitializeEx;

typedef _DlopenNative = Pointer<Void> Function(Pointer<Utf8> name, Int32 mode);
typedef _Dlopen = Pointer<Void> Function(Pointer<Utf8> name, int mode);

const int _rtldLazy = 0x1;
const int _rtldGlobal = 0x100;

bool _linuxLibmpvSearched = false;
String? _linuxLibmpv;

/// The libmpv this Linux system has, by the name it was loaded under, or
/// null when it has none.
///
/// The video plugin is built without a link to libmpv here, because with one
/// the whole app fails to start wherever the build machine's libmpv.so.N is
/// missing; see linux/CMakeLists.txt. The plugin's calls into libmpv bind
/// the first time they are made, and for that libmpv has to be loaded where
/// every library sees it. Opening it from Dart alone keeps it private.
String? linuxSystemLibmpv() {
  if (_linuxLibmpvSearched) {
    return _linuxLibmpv;
  }
  _linuxLibmpvSearched = true;
  final dlopen = DynamicLibrary.process()
      .lookupFunction<_DlopenNative, _Dlopen>('dlopen');
  for (final name in const <String>[
    'libmpv.so.2',
    'libmpv.so.1',
    'libmpv.so',
  ]) {
    final nativeName = name.toNativeUtf8();
    try {
      if (dlopen(nativeName, _rtldLazy | _rtldGlobal) != nullptr) {
        return _linuxLibmpv = name;
      }
    } finally {
      calloc.free(nativeName);
    }
  }
  return null;
}

/// Gets the video library ready, or reports that this system has none.
/// Thumbnails of videos, the video window and casting all go through it.
bool ensureDesktopVideoLibrary() {
  if (!Platform.isLinux) {
    MediaKit.ensureInitialized();
    return true;
  }
  final libmpv = linuxSystemLibmpv();
  if (libmpv == null) {
    return false;
  }
  MediaKit.ensureInitialized(libmpv: libmpv);
  return true;
}

/// Makes a video player. Every one on a desktop has to come from here.
///
/// On Windows, destroying a player gives back a COM reference libmpv never
/// took on this thread: `hotplug_uninit` in its ao_wasapi.c calls
/// CoUninitialize on the thread that destroys the player, and media_kit does
/// that on this one, which is also the window's. After a few videos COM was
/// gone from it, and with it drag and drop: Windows showed the "not allowed"
/// cursor over Whisper until it was restarted. So each player gets a reference
/// of its own to give back. One that is not given back does no harm.
Player createDesktopPlayer(PlayerConfiguration configuration) {
  if (Platform.isWindows) {
    CoInitializeEx(nullptr, COINIT.COINIT_APARTMENTTHREADED);
  }
  return Player(configuration: configuration);
}
