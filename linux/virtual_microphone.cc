#include "virtual_microphone.h"

#include <pulse/pulseaudio.h>

#include <cstring>
#include <utility>
#include <vector>

namespace virtual_microphone {
namespace {

// A connection to the sound server, for requests made one after another
// from the calling thread.
class Pulse {
 public:
  Pulse() {
    loop_ = pa_threaded_mainloop_new();
    if (loop_ == nullptr) return;
    context_ = pa_context_new(pa_threaded_mainloop_get_api(loop_), "whisper");
    if (context_ == nullptr) return;
    pa_context_set_state_callback(context_, &Pulse::OnState, loop_);
    if (pa_context_connect(context_, nullptr, PA_CONTEXT_NOAUTOSPAWN, nullptr) < 0 ||
        pa_threaded_mainloop_start(loop_) < 0) {
      return;
    }
    started_ = true;
    pa_threaded_mainloop_lock(loop_);
    while (true) {
      const pa_context_state_t state = pa_context_get_state(context_);
      if (state == PA_CONTEXT_READY) {
        ready_ = true;
        break;
      }
      if (!PA_CONTEXT_IS_GOOD(state)) break;
      pa_threaded_mainloop_wait(loop_);
    }
    pa_threaded_mainloop_unlock(loop_);
  }

  ~Pulse() {
    if (started_) pa_threaded_mainloop_stop(loop_);
    if (context_ != nullptr) {
      pa_context_disconnect(context_);
      pa_context_unref(context_);
    }
    if (loop_ != nullptr) pa_threaded_mainloop_free(loop_);
  }

  Pulse(const Pulse&) = delete;
  Pulse& operator=(const Pulse&) = delete;

  bool ready() const { return ready_; }

  // Still connected: false once the server went away.
  bool alive() {
    if (!ready_) return false;
    pa_threaded_mainloop_lock(loop_);
    const bool good = pa_context_get_state(context_) == PA_CONTEXT_READY;
    pa_threaded_mainloop_unlock(loop_);
    return good;
  }

  // Starts a request and waits for its callbacks, which signal the loop.
  template <typename Start>
  void Run(Start start) {
    pa_threaded_mainloop_lock(loop_);
    pa_operation* operation = start(context_);
    if (operation != nullptr) {
      while (pa_operation_get_state(operation) == PA_OPERATION_RUNNING) {
        pa_threaded_mainloop_wait(loop_);
      }
      pa_operation_unref(operation);
    }
    pa_threaded_mainloop_unlock(loop_);
  }

  pa_threaded_mainloop* loop() const { return loop_; }

 private:
  static void OnState(pa_context*, void* loop) {
    pa_threaded_mainloop_signal(static_cast<pa_threaded_mainloop*>(loop), 0);
  }

  pa_threaded_mainloop* loop_ = nullptr;
  pa_context* context_ = nullptr;
  bool started_ = false;
  bool ready_ = false;
};

struct SourceLookup {
  pa_threaded_mainloop* loop;
  bool found = false;
  pa_source_state_t state = PA_SOURCE_INVALID_STATE;
};

// Whether the source is there, and in [state] what it is doing.
bool SourceState(Pulse& pulse, const char* name, pa_source_state_t* state) {
  SourceLookup lookup{pulse.loop()};
  pulse.Run([&](pa_context* context) {
    return pa_context_get_source_info_by_name(
        context, name,
        [](pa_context*, const pa_source_info* info, int eol, void* data) {
          auto* lookup = static_cast<SourceLookup*>(data);
          if (eol == 0 && info != nullptr) {
            lookup->found = true;
            lookup->state = info->state;
          }
          pa_threaded_mainloop_signal(lookup->loop, 0);
        },
        &lookup);
  });
  if (lookup.found && state != nullptr) *state = lookup.state;
  return lookup.found;
}

bool SinkExists(Pulse& pulse, const char* name) {
  struct Lookup {
    pa_threaded_mainloop* loop;
    bool found = false;
  } lookup{pulse.loop()};
  pulse.Run([&](pa_context* context) {
    return pa_context_get_sink_info_by_name(
        context, name,
        [](pa_context*, const pa_sink_info* info, int eol, void* data) {
          auto* lookup = static_cast<Lookup*>(data);
          if (eol == 0 && info != nullptr) lookup->found = true;
          pa_threaded_mainloop_signal(lookup->loop, 0);
        },
        &lookup);
  });
  return lookup.found;
}

bool LoadModule(Pulse& pulse, const char* name, const std::string& arguments) {
  struct Load {
    pa_threaded_mainloop* loop;
    uint32_t index = PA_INVALID_INDEX;
  } load{pulse.loop()};
  pulse.Run([&](pa_context* context) {
    return pa_context_load_module(
        context, name, arguments.c_str(),
        [](pa_context*, uint32_t index, void* data) {
          auto* load = static_cast<Load*>(data);
          load->index = index;
          pa_threaded_mainloop_signal(load->loop, 0);
        },
        &load);
  });
  return load.index != PA_INVALID_INDEX;
}

// Ours, found by the names their arguments give: the remapped source first,
// so the sink it reads is not taken from under it.
std::vector<uint32_t> OurModules(Pulse& pulse) {
  struct List {
    pa_threaded_mainloop* loop;
    std::vector<std::pair<int, uint32_t>> found;
  } list{pulse.loop(), {}};
  pulse.Run([&](pa_context* context) {
    return pa_context_get_module_info_list(
        context,
        [](pa_context*, const pa_module_info* info, int eol, void* data) {
          auto* list = static_cast<List*>(data);
          if (eol != 0 || info == nullptr) {
            pa_threaded_mainloop_signal(list->loop, 0);
            return;
          }
          const char* arguments = info->argument != nullptr ? info->argument : "";
          const std::string source = std::string("source_name=") + kSource + " ";
          const std::string sink = std::string("sink_name=") + kFeedSink + " ";
          if (std::strstr(arguments, source.c_str()) != nullptr) {
            list->found.emplace_back(0, info->index);
          } else if (std::strstr(arguments, sink.c_str()) != nullptr) {
            list->found.emplace_back(1, info->index);
          }
        },
        &list);
  });
  std::vector<uint32_t> ordered;
  for (int rank = 0; rank < 2; rank++) {
    for (const auto& found : list.found) {
      if (found.first == rank) ordered.push_back(found.second);
    }
  }
  return ordered;
}

void UnloadModule(Pulse& pulse, uint32_t index) {
  struct Unload {
    pa_threaded_mainloop* loop;
  } unload{pulse.loop()};
  pulse.Run([&](pa_context* context) {
    return pa_context_unload_module(
        context, index,
        [](pa_context*, int, void* data) {
          pa_threaded_mainloop_signal(static_cast<Unload*>(data)->loop, 0);
        },
        &unload);
  });
}

}  // namespace

std::string State() {
  Pulse pulse;
  if (!pulse.ready()) return "unsupported";
  return SourceState(pulse, kSource, nullptr) ? "on" : "off";
}

bool SetEnabled(bool enabled, std::string* error) {
  Pulse pulse;
  if (!pulse.ready()) {
    *error = "no sound server";
    return false;
  }
  if (!enabled) {
    for (uint32_t index : OurModules(pulse)) UnloadModule(pulse, index);
    return true;
  }
  if (SourceState(pulse, kSource, nullptr)) return true;
  // The trailing spaces after each name let OurModules find them again.
  if (!SinkExists(pulse, kFeedSink) &&
      !LoadModule(pulse, "module-null-sink",
                  std::string("sink_name=") + kFeedSink +
                      " rate=48000 channels=1 channel_map=mono"
                      " sink_properties=\"device.description='Whisper Microphone Feed'\"")) {
    *error = "could not make the feed sink";
    return false;
  }
  if (!LoadModule(pulse, "module-remap-source",
                  std::string("source_name=") + kSource + " master=" + kFeedSink +
                      ".monitor channels=1 channel_map=mono"
                      " source_properties=\"device.description='Whisper Microphone'"
                      " device.icon_name=audio-input-microphone\"")) {
    *error = "could not make the source";
    for (uint32_t index : OurModules(pulse)) UnloadModule(pulse, index);
    return false;
  }
  return true;
}

int InUse() {
  // Asked four times a second while a microphone plays here
  // (`VirtualMicrophone.watchInUse`): one connection is kept for it, and
  // made again after the server went away. Only the main thread asks.
  static Pulse* pulse = nullptr;
  if (pulse != nullptr && !pulse->alive()) {
    delete pulse;
    pulse = nullptr;
  }
  if (pulse == nullptr) pulse = new Pulse();
  if (!pulse->ready()) {
    delete pulse;
    pulse = nullptr;
    return -1;
  }
  pa_source_state_t state = PA_SOURCE_INVALID_STATE;
  if (!SourceState(*pulse, kSource, &state)) return -1;
  return state == PA_SOURCE_RUNNING ? 1 : 0;
}

}  // namespace virtual_microphone
