#ifndef LINUX_VIRTUAL_MICROPHONE_H_
#define LINUX_VIRTUAL_MICROPHONE_H_

#include <string>

// The virtual microphone another device's microphone plays into, as Dart's
// `VirtualMicrophone` sees it. Made of two PulseAudio modules (PipeWire's
// pulse server takes them too): a null sink Whisper plays into, and a source
// remapped from that sink's monitor, which apps record from.
//
// Pulse clients can only play into sinks, so the feed sink shows among the
// outputs. Only while it is turned on, and named so it is not picked by
// mistake. A virtual source fed by a PipeWire stream would hide it, but
// needs the PipeWire API; see docs/records/2026-12-14-virtual-microphone-probe.md.
namespace virtual_microphone {

// The sink to play into; also the startPlayback outputDevice.
constexpr const char* kFeedSink = "whisper_microphone_feed";
// The source apps record from.
constexpr const char* kSource = "whisper_microphone";

// "on" when the source exists, "off" when it can be made, "unsupported"
// without a sound server.
std::string State();

// Makes (or takes away) the two modules. Returns false with [error] set when
// the sound server refused. Making them when they exist changes nothing.
bool SetEnabled(bool enabled, std::string* error);

// Whether an app records from the source: 1 yes, 0 no, -1 without it.
int InUse();

}  // namespace virtual_microphone

#endif  // LINUX_VIRTUAL_MICROPHONE_H_
