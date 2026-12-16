# Project-level configuration.
cmake_minimum_required(VERSION 3.10)
project(runner LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "whisper")
# The unique GTK application identifier for this application. See:
# https://wiki.gnome.org/HowDoI/ChooseApplicationID
set(APPLICATION_ID "com.vireen.whisper")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(SET CMP0063 NEW)

# Load bundled libraries from the lib/ directory relative to the binary.
set(CMAKE_INSTALL_RPATH "$ORIGIN/lib")

# By default, "installing" just makes a relocatable bundle in the build
# directory. Set before any check that can fail: a first configure that
# stops early otherwise leaves the default /usr/local in the cache, and the
# next build installs there.
set(BUILD_BUNDLE_DIR "${PROJECT_BINARY_DIR}/bundle")
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

# Root filesystem for cross-building.
if(FLUTTER_TARGET_PLATFORM_SYSROOT)
  set(CMAKE_SYSROOT ${FLUTTER_TARGET_PLATFORM_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH ${CMAKE_SYSROOT})
  set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
  set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
  set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
endif()

# Define build configuration options.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE "Debug" CACHE
    STRING "Flutter build mode" FORCE)
  set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
    "Debug" "Profile" "Release")
endif()

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_14)
  target_compile_options(${TARGET} PRIVATE -Wall -Werror)
  target_compile_options(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:-O3>")
  target_compile_definitions(${TARGET} PRIVATE "$<$<NOT:$<CONFIG:Debug>>:NDEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# System-level dependencies.
find_package(PkgConfig REQUIRED)
pkg_check_modules(GTK REQUIRED IMPORTED_TARGET gtk+-3.0)
pkg_check_modules(KEYBINDER REQUIRED IMPORTED_TARGET keybinder-3.0)
pkg_check_modules(PULSE REQUIRED IMPORTED_TARGET libpulse libpulse-simple)
pkg_check_modules(X11_REMOTE_INPUT IMPORTED_TARGET x11 xtst)
pkg_check_modules(XI_REMOTE_INPUT IMPORTED_TARGET xi)
pkg_check_modules(XRANDR_REMOTE_INPUT IMPORTED_TARGET xrandr)
pkg_check_modules(LIBEI_REMOTE_INPUT IMPORTED_TARGET libei-1.0)
pkg_check_modules(GIO_UNIX_REMOTE_INPUT IMPORTED_TARGET gio-unix-2.0)
option(WHISPER_REQUIRE_WAYLAND_INPUT "Require portal input in release builds"
  "$ENV{WHISPER_REQUIRE_WAYLAND_INPUT}")
if(WHISPER_REQUIRE_WAYLAND_INPUT AND
    (NOT LIBEI_REMOTE_INPUT_FOUND OR NOT GIO_UNIX_REMOTE_INPUT_FOUND))
  message(FATAL_ERROR "Whisper releases require libei and gio-unix for Wayland input")
endif()

add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Define the application target. To change its name, change BINARY_NAME above,
# not the value here, or `flutter run` will no longer work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "audio_share_plugin.cc"
  "desktop_clipboard_image_plugin.cc"
  "desktop_quick_send_plugin.cc"
  "file_manager_plugin.cc"
  "main.cc"
  "my_application.cc"
  "private_tmpdir.cc"
  "remote_input_ffi.cc"
  "remote_input_plugin.cc"
  "screenshot_plugin.cc"
  "system_power_plugin.cc"
  "virtual_microphone.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add dependency libraries. Add any application-specific dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::KEYBINDER)
target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_PULSE_AUDIO=1)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::PULSE)
if(X11_REMOTE_INPUT_FOUND)
  target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_X11_REMOTE_INPUT=1)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::X11_REMOTE_INPUT)
  if(XI_REMOTE_INPUT_FOUND)
    target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_XI_REMOTE_INPUT=1)
    target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::XI_REMOTE_INPUT)
  endif()
  if(XRANDR_REMOTE_INPUT_FOUND)
    target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_XRANDR_REMOTE_INPUT=1)
    target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::XRANDR_REMOTE_INPUT)
  endif()
endif()
# The sleep notices need logind's inhibitor descriptor, which comes in a
# GUnixFDList. Without gio-unix the app simply gets no sleep notices.
if(GIO_UNIX_REMOTE_INPUT_FOUND)
  target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_GIO_UNIX=1)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GIO_UNIX_REMOTE_INPUT)
endif()
if(LIBEI_REMOTE_INPUT_FOUND AND GIO_UNIX_REMOTE_INPUT_FOUND)
  target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_LIBEI_REMOTE_INPUT=1)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::LIBEI_REMOTE_INPUT)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GIO_UNIX_REMOTE_INPUT)
endif()

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

# Only the install-generated bundle's copy of the executable will launch
# correctly, since the resources must in the right relative locations. To avoid
# people trying to run the unbundled copy, put it in a subdirectory instead of
# the default top-level location.
set_target_properties(${BINARY_NAME}
  PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/intermediates_do_not_run"
)


# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)
# package:jni comes with path_provider_android and is only used on Android.
# Its Linux library links libjvm.so, so the RPM would require a Java runtime
# (Fedora installs OpenJDK with it); nothing on Linux loads it.
list(FILTER PLUGIN_BUNDLED_LIBRARIES EXCLUDE REGEX "TARGET_FILE:jni>")
if(TARGET tray_manager_plugin)
  target_compile_options(tray_manager_plugin PRIVATE -Wno-deprecated-declarations)
endif()
# hotkey_manager_linux 0.2.0 leaves a pointer unset for unknown ids, which
# clang 21 turns into an error under -Werror.
if(TARGET hotkey_manager_linux_plugin)
  target_compile_options(hotkey_manager_linux_plugin PRIVATE -Wno-sometimes-uninitialized)
endif()

# The video plugin is built against libmpv's headers but not linked to it.
# Linked, the app fails to start wherever the libmpv.so.N of the build
# machine is missing, and distributions disagree on N. The plugin's calls
# bind on first use instead, after lib/helper/desktop_video_library.dart has
# loaded whichever libmpv the system has.
if(TARGET media_kit_video_plugin)
  get_target_property(WHISPER_VIDEO_PLUGIN_LIBRARIES
    media_kit_video_plugin LINK_LIBRARIES)
  if("PkgConfig::mpv" IN_LIST WHISPER_VIDEO_PLUGIN_LIBRARIES)
    list(REMOVE_ITEM WHISPER_VIDEO_PLUGIN_LIBRARIES PkgConfig::mpv)
    set_target_properties(media_kit_video_plugin PROPERTIES
      LINK_LIBRARIES "${WHISPER_VIDEO_PLUGIN_LIBRARIES}")
    pkg_check_modules(WHISPER_MPV_HEADERS REQUIRED mpv)
    target_include_directories(media_kit_video_plugin PRIVATE
      ${WHISPER_MPV_HEADERS_INCLUDE_DIRS})
    target_compile_options(media_kit_video_plugin PRIVATE
      ${WHISPER_MPV_HEADERS_CFLAGS_OTHER})
    # The executable links the plugin, whose libmpv symbols stay open.
    target_link_options(${BINARY_NAME} PRIVATE -Wl,--allow-shlib-undefined)
  endif()
endif()


# === Installation ===
# Start with a clean build bundle directory every time.
install(CODE "
  file(REMOVE_RECURSE \"${BUILD_BUNDLE_DIR}/\")
  " COMPONENT Runtime)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}/lib")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

if(LIBEI_REMOTE_INPUT_FOUND AND GIO_UNIX_REMOTE_INPUT_FOUND)
  find_library(WHISPER_LIBEI_LIBRARY NAMES ei
    HINTS ${LIBEI_REMOTE_INPUT_LIBRARY_DIRS} REQUIRED)
  get_filename_component(WHISPER_LIBEI_RUNTIME "${WHISPER_LIBEI_LIBRARY}" REALPATH)
  install(FILES "${WHISPER_LIBEI_RUNTIME}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" RENAME "libei.so.1" COMPONENT Runtime)
  install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/libei/LICENSE"
    DESTINATION "${CMAKE_INSTALL_PREFIX}/licenses/libei" COMPONENT Runtime)
endif()

foreach(bundled_library ${PLUGIN_BUNDLED_LIBRARIES})
  install(FILES "${bundled_library}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endforeach(bundled_library)

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/linux/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
if(NOT CMAKE_BUILD_TYPE MATCHES "Debug")
  install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

# Flutter 3.41.7's Linux engine comes with its debug information (43 MB, 16
# without it), as do the plugins; release bundles leave it out. The Dart code
# (libapp.so) has none, and is left as Flutter built it.
if(CMAKE_BUILD_TYPE STREQUAL "Release" AND CMAKE_STRIP)
  install(CODE "set(WHISPER_STRIP \"${CMAKE_STRIP}\")
    set(WHISPER_BINARY \"${BINARY_NAME}\")" COMPONENT Runtime)
  install(CODE [[
    file(GLOB whisper_stripped
      "$ENV{DESTDIR}${CMAKE_INSTALL_PREFIX}/${WHISPER_BINARY}"
      "$ENV{DESTDIR}${CMAKE_INSTALL_PREFIX}/lib/*.so*")
    list(FILTER whisper_stripped EXCLUDE REGEX "/libapp\\.so$")
    foreach(file IN LISTS whisper_stripped)
      if(IS_SYMLINK "${file}")
        continue()
      endif()
      execute_process(COMMAND "${WHISPER_STRIP}" --strip-unneeded "${file}"
        RESULT_VARIABLE result)
      if(NOT result EQUAL 0)
        message(FATAL_ERROR "Could not strip ${file}")
      endif()
    endforeach()
  ]] COMPONENT Runtime)
endif()
