#include "remote_input_ffi.h"

#include <cstdlib>
#include <cstring>
#include <mutex>

namespace remote_input_ffi {
namespace {

// sequence, wall-clock micros, then one buffer holding the session id, the
// event type and the payload, of the three lengths given. The callback owns
// the buffer and frees it with FreeBuffer.
using CaptureCallback = void (*)(int64_t, int64_t, uint8_t*, int32_t, int32_t,
                                 int32_t);

std::mutex capture_mutex;
CaptureCallback capture_callback = nullptr;

std::mutex inject_mutex;
Injector injector = nullptr;
void* injector_context = nullptr;

void SetCaptureCallback(void* callback) {
  std::lock_guard<std::mutex> lock(capture_mutex);
  capture_callback = reinterpret_cast<CaptureCallback>(callback);
}

void FreeBuffer(void* buffer) { std::free(buffer); }

// One buffer holding the session id, the event type and the payload, of the
// three lengths given. 0 when done; 1 when it could not be.
int32_t InjectEvent(const uint8_t* buffer,
                    int32_t session_length,
                    int32_t type_length,
                    int32_t payload_length,
                    int64_t) {
  if (buffer == nullptr || session_length < 0 || type_length < 0 ||
      payload_length < 0) {
    return 1;
  }
  const char* bytes = reinterpret_cast<const char*>(buffer);
  const std::string session_id(bytes, session_length);
  const std::string event_type(bytes + session_length, type_length);
  const uint8_t* payload = buffer + session_length + type_length;
  const std::vector<uint8_t> data(payload, payload + payload_length);
  std::lock_guard<std::mutex> lock(inject_mutex);
  if (injector == nullptr) return 1;
  injector(injector_context, session_id, event_type, data);
  return 0;
}

int64_t Address(void* function) {
  return static_cast<int64_t>(reinterpret_cast<intptr_t>(function));
}

}  // namespace

void SetInjector(Injector next, void* context) {
  std::lock_guard<std::mutex> lock(inject_mutex);
  injector = next;
  injector_context = context;
}

bool Deliver(const std::string& session_id,
             int64_t sequence,
             int64_t timestamp_micros,
             const std::string& event_type,
             const std::vector<uint8_t>& payload) {
  std::lock_guard<std::mutex> lock(capture_mutex);
  if (capture_callback == nullptr) return false;
  const size_t total = session_id.size() + event_type.size() + payload.size();
  auto* buffer = static_cast<uint8_t*>(std::malloc(total > 0 ? total : 1));
  if (buffer == nullptr) return true;
  std::memcpy(buffer, session_id.data(), session_id.size());
  std::memcpy(buffer + session_id.size(), event_type.data(),
              event_type.size());
  if (!payload.empty()) {
    std::memcpy(buffer + session_id.size() + event_type.size(), payload.data(),
                payload.size());
  }
  capture_callback(sequence, timestamp_micros, buffer,
                   static_cast<int32_t>(session_id.size()),
                   static_cast<int32_t>(event_type.size()),
                   static_cast<int32_t>(payload.size()));
  return true;
}

FlValue* EntryPoints() {
  FlValue* entries = fl_value_new_map();
  fl_value_set_string_take(entries, "version", fl_value_new_int(1));
  fl_value_set_string_take(
      entries, "setCaptureCallback",
      fl_value_new_int(Address(reinterpret_cast<void*>(&SetCaptureCallback))));
  fl_value_set_string_take(
      entries, "freeBuffer",
      fl_value_new_int(Address(reinterpret_cast<void*>(&FreeBuffer))));
  fl_value_set_string_take(
      entries, "injectEvent",
      fl_value_new_int(Address(reinterpret_cast<void*>(&InjectEvent))));
  return entries;
}

}  // namespace remote_input_ffi
