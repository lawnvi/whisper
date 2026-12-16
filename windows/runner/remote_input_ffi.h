#ifndef RUNNER_REMOTE_INPUT_FFI_H_
#define RUNNER_REMOTE_INPUT_FFI_H_

#include <flutter/encodable_value.h>

#include <cstdint>
#include <string>
#include <vector>

// The functions the realtime isolate calls directly, without the method
// channel or the window's thread: capture hands it events through a callback
// it sets, and it injects on its own thread. The same contract as macOS's
// RemoteInputFfi (RemoteInputCaptureThread.swift) and linux/remote_input_ffi.
namespace remote_input_ffi {

// Injects one event of a desktop session on the calling thread.
using Injector = void (*)(void* context,
                          const std::string& session_id,
                          const std::string& event_type,
                          const std::vector<uint8_t>& payload);

// Null stops injection; once this returns no call is running.
void SetInjector(Injector injector, void* context);

// False when the realtime isolate has not asked for events: the caller
// sends them the old way.
bool Deliver(const std::string& session_id,
             int64_t sequence,
             int64_t timestamp_micros,
             const std::string& event_type,
             const std::vector<uint8_t>& payload);

// The addresses, for the `ffiEntryPoints` call.
flutter::EncodableMap EntryPoints();

}  // namespace remote_input_ffi

#endif  // RUNNER_REMOTE_INPUT_FFI_H_
