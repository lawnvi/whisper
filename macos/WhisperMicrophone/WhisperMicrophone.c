// Whisper's virtual microphone: a Core Audio driver (AudioServerPlugIn),
// installed in /Library/Audio/Plug-Ins/HAL by script/build_whisper_microphone.sh.
//
// Two devices on one clock and one ring of samples:
//   - "Whisper Microphone": visible, input only. Apps record from it.
//   - "Whisper Microphone Feed": hidden, output only, found by its UID.
//     Whisper plays another device's microphone into it
//     (macos/Runner/AudioSharePlugin.swift); the mic reads it back one or two
//     IO cycles later.
// Core Audio carries the samples between the two, so Whisper and the driver
// need no channel of their own. A sample is read once, then cleared: with
// nothing playing into the feed the microphone is silent.

#include <CoreAudio/AudioServerPlugIn.h>
#include <mach/mach_time.h>
#include <math.h>
#include <os/log.h>
#include <pthread.h>
#include <stdbool.h>
#include <stddef.h>
#include <string.h>
#include <unistd.h>

enum {
  kObjPlugIn = kAudioObjectPlugInObject,
  kObjMic = 2,
  kObjMicStream = 3,
  kObjFeed = 4,
  kObjFeedStream = 5,
};

#define kSampleRate 48000.0
#define kChannels 1
#define kRingFrames 16384
#define kClockDomain 0x57485350u
#define kMicUID CFSTR("com.vireen.whisper.microphone")
#define kFeedUID CFSTR("com.vireen.whisper.microphone.feed")

static os_log_t gLog;
static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;
static UInt32 gRefCount = 0;
static AudioServerPlugInHostRef gHost = NULL;
static Float64 gTicksPerFrame = 0;
static UInt32 gRunning[2] = {0, 0};  // mic, feed
static UInt64 gAnchorHostTime = 0;
static UInt64 gTimeStampCount = 0;
static UInt32 gStreamActive[2] = {1, 1};
static float gRing[kRingFrames];

static HRESULT QueryInterface(void *, REFIID, LPVOID *);
static ULONG AddRef(void *);
static ULONG Release(void *);
static OSStatus Initialize(AudioServerPlugInDriverRef, AudioServerPlugInHostRef);
static OSStatus CreateDevice(AudioServerPlugInDriverRef, CFDictionaryRef,
                             const AudioServerPlugInClientInfo *, AudioObjectID *);
static OSStatus DestroyDevice(AudioServerPlugInDriverRef, AudioObjectID);
static OSStatus AddDeviceClient(AudioServerPlugInDriverRef, AudioObjectID,
                                const AudioServerPlugInClientInfo *);
static OSStatus RemoveDeviceClient(AudioServerPlugInDriverRef, AudioObjectID,
                                   const AudioServerPlugInClientInfo *);
static OSStatus PerformConfigChange(AudioServerPlugInDriverRef, AudioObjectID, UInt64, void *);
static OSStatus AbortConfigChange(AudioServerPlugInDriverRef, AudioObjectID, UInt64, void *);
static Boolean HasProperty(AudioServerPlugInDriverRef, AudioObjectID, pid_t,
                           const AudioObjectPropertyAddress *);
static OSStatus IsPropertySettable(AudioServerPlugInDriverRef, AudioObjectID, pid_t,
                                   const AudioObjectPropertyAddress *, Boolean *);
static OSStatus GetPropertyDataSize(AudioServerPlugInDriverRef, AudioObjectID, pid_t,
                                    const AudioObjectPropertyAddress *, UInt32, const void *,
                                    UInt32 *);
static OSStatus GetPropertyData(AudioServerPlugInDriverRef, AudioObjectID, pid_t,
                                const AudioObjectPropertyAddress *, UInt32, const void *,
                                UInt32, UInt32 *, void *);
static OSStatus SetPropertyData(AudioServerPlugInDriverRef, AudioObjectID, pid_t,
                                const AudioObjectPropertyAddress *, UInt32, const void *,
                                UInt32, const void *);
static OSStatus StartIO(AudioServerPlugInDriverRef, AudioObjectID, UInt32);
static OSStatus StopIO(AudioServerPlugInDriverRef, AudioObjectID, UInt32);
static OSStatus GetZeroTimeStamp(AudioServerPlugInDriverRef, AudioObjectID, UInt32, Float64 *,
                                 UInt64 *, UInt64 *);
static OSStatus WillDoIOOperation(AudioServerPlugInDriverRef, AudioObjectID, UInt32, UInt32,
                                  Boolean *, Boolean *);
static OSStatus BeginIOOperation(AudioServerPlugInDriverRef, AudioObjectID, UInt32, UInt32,
                                 UInt32, const AudioServerPlugInIOCycleInfo *);
static OSStatus DoIOOperation(AudioServerPlugInDriverRef, AudioObjectID, AudioObjectID, UInt32,
                              UInt32, UInt32, const AudioServerPlugInIOCycleInfo *, void *,
                              void *);
static OSStatus EndIOOperation(AudioServerPlugInDriverRef, AudioObjectID, UInt32, UInt32,
                               UInt32, const AudioServerPlugInIOCycleInfo *);

static AudioServerPlugInDriverInterface gInterface = {
    NULL,           QueryInterface,      AddRef,
    Release,        Initialize,          CreateDevice,
    DestroyDevice,  AddDeviceClient,     RemoveDeviceClient,
    PerformConfigChange, AbortConfigChange, HasProperty,
    IsPropertySettable, GetPropertyDataSize, GetPropertyData,
    SetPropertyData, StartIO,            StopIO,
    GetZeroTimeStamp, WillDoIOOperation, BeginIOOperation,
    DoIOOperation,  EndIOOperation,
};
static AudioServerPlugInDriverInterface *gInterfacePtr = &gInterface;
static AudioServerPlugInDriverRef gDriverRef = &gInterfacePtr;

__attribute__((visibility("default"))) void *WhisperMicrophone_Create(CFAllocatorRef allocator,
                                                                    CFUUIDRef type) {
  (void)allocator;
  if (gLog == NULL) gLog = os_log_create("com.vireen.whisper.microphone", "driver");
  if (!CFEqual(type, kAudioServerPlugInTypeUUID)) return NULL;
  return gDriverRef;
}

static HRESULT QueryInterface(void *driver, REFIID uuid, LPVOID *out) {
  if (driver != gDriverRef || out == NULL) return kAudioHardwareBadObjectError;
  CFUUIDRef requested = CFUUIDCreateFromUUIDBytes(NULL, uuid);
  HRESULT result = E_NOINTERFACE;
  if (CFEqual(requested, IUnknownUUID) ||
      CFEqual(requested, kAudioServerPlugInDriverInterfaceUUID)) {
    pthread_mutex_lock(&gLock);
    ++gRefCount;
    pthread_mutex_unlock(&gLock);
    *out = gDriverRef;
    result = S_OK;
  }
  CFRelease(requested);
  return result;
}

static ULONG AddRef(void *driver) {
  if (driver != gDriverRef) return 0;
  pthread_mutex_lock(&gLock);
  ULONG count = ++gRefCount;
  pthread_mutex_unlock(&gLock);
  return count;
}

static ULONG Release(void *driver) {
  if (driver != gDriverRef) return 0;
  pthread_mutex_lock(&gLock);
  if (gRefCount > 0) --gRefCount;
  ULONG count = gRefCount;
  pthread_mutex_unlock(&gLock);
  return count;
}

static OSStatus Initialize(AudioServerPlugInDriverRef driver, AudioServerPlugInHostRef host) {
  if (driver != gDriverRef) return kAudioHardwareBadObjectError;
  gHost = host;
  struct mach_timebase_info tb;
  mach_timebase_info(&tb);
  Float64 hostHz = ((Float64)tb.denom / (Float64)tb.numer) * 1000000000.0;
  gTicksPerFrame = hostHz / kSampleRate;
  os_log(gLog, "Initialize: loaded in pid %d", getpid());
  return noErr;
}

static OSStatus CreateDevice(AudioServerPlugInDriverRef d, CFDictionaryRef desc,
                             const AudioServerPlugInClientInfo *c, AudioObjectID *out) {
  (void)d; (void)desc; (void)c; (void)out;
  return kAudioHardwareUnsupportedOperationError;
}

static OSStatus DestroyDevice(AudioServerPlugInDriverRef d, AudioObjectID dev) {
  (void)d; (void)dev;
  return kAudioHardwareUnsupportedOperationError;
}

static int DevIndex(AudioObjectID obj) {
  return obj == kObjMic ? 0 : obj == kObjFeed ? 1 : -1;
}

static int StreamIndex(AudioObjectID obj) {
  return obj == kObjMicStream ? 0 : obj == kObjFeedStream ? 1 : -1;
}

static OSStatus AddDeviceClient(AudioServerPlugInDriverRef d, AudioObjectID dev,
                                const AudioServerPlugInClientInfo *c) {
  (void)d; (void)c;
  return DevIndex(dev) < 0 ? kAudioHardwareBadObjectError : noErr;
}

static OSStatus RemoveDeviceClient(AudioServerPlugInDriverRef d, AudioObjectID dev,
                                   const AudioServerPlugInClientInfo *c) {
  (void)d; (void)c;
  return DevIndex(dev) < 0 ? kAudioHardwareBadObjectError : noErr;
}

static OSStatus PerformConfigChange(AudioServerPlugInDriverRef d, AudioObjectID dev,
                                    UInt64 action, void *info) {
  (void)d; (void)action; (void)info;
  return DevIndex(dev) < 0 ? kAudioHardwareBadObjectError : noErr;
}

static OSStatus AbortConfigChange(AudioServerPlugInDriverRef d, AudioObjectID dev,
                                  UInt64 action, void *info) {
  (void)d; (void)action; (void)info;
  return DevIndex(dev) < 0 ? kAudioHardwareBadObjectError : noErr;
}

// ---- Properties -----------------------------------------------------------
// One function answers both "how big" (out == NULL) and "what".

#define RETURN_VALUE(T, V)                                        \
  do {                                                            \
    *outSize = (UInt32)sizeof(T);                                 \
    if (out) {                                                    \
      if (cap < sizeof(T)) return kAudioHardwareBadPropertySizeError; \
      *(T *)out = (V);                                            \
    }                                                             \
    return noErr;                                                 \
  } while (0)

static OSStatus ReturnIDs(const AudioObjectID *ids, UInt32 n, UInt32 cap, UInt32 *outSize,
                          void *out) {
  if (out) {
    UInt32 fit = cap / (UInt32)sizeof(AudioObjectID);
    if (n > fit) n = fit;
    if (n) memcpy(out, ids, n * sizeof(AudioObjectID));
  }
  *outSize = n * (UInt32)sizeof(AudioObjectID);
  return noErr;
}

static AudioStreamBasicDescription Format(void) {
  AudioStreamBasicDescription f;
  memset(&f, 0, sizeof f);
  f.mSampleRate = kSampleRate;
  f.mFormatID = kAudioFormatLinearPCM;
  f.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian |
                   kAudioFormatFlagIsPacked;
  f.mBytesPerPacket = 4 * kChannels;
  f.mFramesPerPacket = 1;
  f.mBytesPerFrame = 4 * kChannels;
  f.mChannelsPerFrame = kChannels;
  f.mBitsPerChannel = 32;
  return f;
}

static OSStatus PlugInProp(const AudioObjectPropertyAddress *a, UInt32 qSize, const void *q,
                           UInt32 cap, UInt32 *outSize, void *out) {
  switch (a->mSelector) {
    case kAudioObjectPropertyBaseClass: RETURN_VALUE(AudioClassID, kAudioObjectClassID);
    case kAudioObjectPropertyClass: RETURN_VALUE(AudioClassID, kAudioPlugInClassID);
    case kAudioObjectPropertyOwner: RETURN_VALUE(AudioObjectID, kAudioObjectUnknown);
    case kAudioObjectPropertyManufacturer: RETURN_VALUE(CFStringRef, CFSTR("Whisper"));
    case kAudioObjectPropertyOwnedObjects:
    case kAudioPlugInPropertyDeviceList: {
      AudioObjectID ids[] = {kObjMic, kObjFeed};
      return ReturnIDs(ids, 2, cap, outSize, out);
    }
    case kAudioPlugInPropertyTranslateUIDToDevice: {
      AudioObjectID found = kAudioObjectUnknown;
      if (q && qSize == sizeof(CFStringRef)) {
        CFStringRef uid = *(const CFStringRef *)q;
        if (uid && CFEqual(uid, kMicUID)) found = kObjMic;
        if (uid && CFEqual(uid, kFeedUID)) found = kObjFeed;
      }
      RETURN_VALUE(AudioObjectID, found);
    }
    case kAudioPlugInPropertyResourceBundle: RETURN_VALUE(CFStringRef, CFSTR(""));
  }
  return kAudioHardwareUnknownPropertyError;
}

static OSStatus DeviceProp(AudioObjectID obj, int d, const AudioObjectPropertyAddress *a,
                           UInt32 cap, UInt32 *outSize, void *out) {
  switch (a->mSelector) {
    case kAudioObjectPropertyBaseClass: RETURN_VALUE(AudioClassID, kAudioObjectClassID);
    case kAudioObjectPropertyClass: RETURN_VALUE(AudioClassID, kAudioDeviceClassID);
    case kAudioObjectPropertyOwner: RETURN_VALUE(AudioObjectID, kObjPlugIn);
    case kAudioObjectPropertyName:
      RETURN_VALUE(CFStringRef,
                   d == 0 ? CFSTR("Whisper Microphone") : CFSTR("Whisper Microphone Feed"));
    case kAudioObjectPropertyManufacturer: RETURN_VALUE(CFStringRef, CFSTR("Whisper"));
    case kAudioObjectPropertyOwnedObjects:
    case kAudioDevicePropertyStreams: {
      bool match = a->mScope == kAudioObjectPropertyScopeGlobal ||
                   (d == 0 && a->mScope == kAudioObjectPropertyScopeInput) ||
                   (d == 1 && a->mScope == kAudioObjectPropertyScopeOutput);
      AudioObjectID stream = d == 0 ? kObjMicStream : kObjFeedStream;
      return ReturnIDs(&stream, match ? 1 : 0, cap, outSize, out);
    }
    case kAudioObjectPropertyControlList: return ReturnIDs(NULL, 0, cap, outSize, out);
    case kAudioDevicePropertyDeviceUID: RETURN_VALUE(CFStringRef, d == 0 ? kMicUID : kFeedUID);
    case kAudioDevicePropertyModelUID: RETURN_VALUE(CFStringRef, CFSTR("com.vireen.whisper.microphone.model"));
    case kAudioDevicePropertyTransportType: RETURN_VALUE(UInt32, kAudioDeviceTransportTypeVirtual);
    case kAudioDevicePropertyRelatedDevices: return ReturnIDs(&obj, 1, cap, outSize, out);
    case kAudioDevicePropertyClockDomain: RETURN_VALUE(UInt32, kClockDomain);
    case kAudioDevicePropertyDeviceIsAlive: RETURN_VALUE(UInt32, 1);
    case kAudioDevicePropertyDeviceIsRunning: {
      pthread_mutex_lock(&gLock);
      UInt32 running = gRunning[d] > 0;
      pthread_mutex_unlock(&gLock);
      RETURN_VALUE(UInt32, running);
    }
    case kAudioDevicePropertyDeviceCanBeDefaultDevice: RETURN_VALUE(UInt32, d == 0 ? 1 : 0);
    case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice: RETURN_VALUE(UInt32, 0);
    case kAudioDevicePropertyLatency: RETURN_VALUE(UInt32, 0);
    case kAudioDevicePropertySafetyOffset: RETURN_VALUE(UInt32, 0);
    case kAudioDevicePropertyNominalSampleRate: RETURN_VALUE(Float64, kSampleRate);
    case kAudioDevicePropertyAvailableNominalSampleRates: {
      AudioValueRange range = {kSampleRate, kSampleRate};
      RETURN_VALUE(AudioValueRange, range);
    }
    case kAudioDevicePropertyIsHidden: RETURN_VALUE(UInt32, d == 1 ? 1 : 0);
    case kAudioDevicePropertyPreferredChannelsForStereo: {
      UInt32 channels[2] = {1, 1};
      *outSize = sizeof channels;
      if (out) {
        if (cap < sizeof channels) return kAudioHardwareBadPropertySizeError;
        memcpy(out, channels, sizeof channels);
      }
      return noErr;
    }
    case kAudioDevicePropertyPreferredChannelLayout: {
      UInt32 size = (UInt32)(offsetof(AudioChannelLayout, mChannelDescriptions) +
                             kChannels * sizeof(AudioChannelDescription));
      *outSize = size;
      if (out) {
        if (cap < size) return kAudioHardwareBadPropertySizeError;
        AudioChannelLayout *layout = out;
        memset(layout, 0, size);
        layout->mChannelLayoutTag = kAudioChannelLayoutTag_UseChannelDescriptions;
        layout->mNumberChannelDescriptions = kChannels;
        layout->mChannelDescriptions[0].mChannelLabel = kAudioChannelLabel_Mono;
      }
      return noErr;
    }
    case kAudioDevicePropertyZeroTimeStampPeriod: RETURN_VALUE(UInt32, kRingFrames);
  }
  return kAudioHardwareUnknownPropertyError;
}

static OSStatus StreamProp(int s, const AudioObjectPropertyAddress *a, UInt32 cap,
                           UInt32 *outSize, void *out) {
  switch (a->mSelector) {
    case kAudioObjectPropertyBaseClass: RETURN_VALUE(AudioClassID, kAudioObjectClassID);
    case kAudioObjectPropertyClass: RETURN_VALUE(AudioClassID, kAudioStreamClassID);
    case kAudioObjectPropertyOwner: RETURN_VALUE(AudioObjectID, s == 0 ? kObjMic : kObjFeed);
    case kAudioObjectPropertyOwnedObjects: return ReturnIDs(NULL, 0, cap, outSize, out);
    case kAudioStreamPropertyIsActive: {
      pthread_mutex_lock(&gLock);
      UInt32 active = gStreamActive[s];
      pthread_mutex_unlock(&gLock);
      RETURN_VALUE(UInt32, active);
    }
    case kAudioStreamPropertyDirection: RETURN_VALUE(UInt32, s == 0 ? 1 : 0);
    case kAudioStreamPropertyTerminalType:
      RETURN_VALUE(UInt32, s == 0 ? kAudioStreamTerminalTypeMicrophone
                                  : kAudioStreamTerminalTypeLine);
    case kAudioStreamPropertyStartingChannel: RETURN_VALUE(UInt32, 1);
    case kAudioStreamPropertyLatency: RETURN_VALUE(UInt32, 0);
    case kAudioStreamPropertyVirtualFormat:
    case kAudioStreamPropertyPhysicalFormat:
      RETURN_VALUE(AudioStreamBasicDescription, Format());
    case kAudioStreamPropertyAvailableVirtualFormats:
    case kAudioStreamPropertyAvailablePhysicalFormats: {
      AudioStreamRangedDescription ranged;
      ranged.mFormat = Format();
      ranged.mSampleRateRange.mMinimum = kSampleRate;
      ranged.mSampleRateRange.mMaximum = kSampleRate;
      RETURN_VALUE(AudioStreamRangedDescription, ranged);
    }
  }
  return kAudioHardwareUnknownPropertyError;
}

static OSStatus Prop(AudioObjectID obj, const AudioObjectPropertyAddress *a, UInt32 qSize,
                     const void *q, UInt32 cap, UInt32 *outSize, void *out) {
  if (a == NULL || outSize == NULL) return kAudioHardwareIllegalOperationError;
  if (obj == kObjPlugIn) return PlugInProp(a, qSize, q, cap, outSize, out);
  int d = DevIndex(obj);
  if (d >= 0) return DeviceProp(obj, d, a, cap, outSize, out);
  int s = StreamIndex(obj);
  if (s >= 0) return StreamProp(s, a, cap, outSize, out);
  return kAudioHardwareBadObjectError;
}

static Boolean HasProperty(AudioServerPlugInDriverRef driver, AudioObjectID obj, pid_t pid,
                           const AudioObjectPropertyAddress *a) {
  (void)pid;
  if (driver != gDriverRef) return false;
  UInt32 size = 0;
  return Prop(obj, a, 0, NULL, 0, &size, NULL) == noErr;
}

static bool Settable(AudioObjectID obj, const AudioObjectPropertyAddress *a) {
  if (StreamIndex(obj) < 0) return false;
  return a->mSelector == kAudioStreamPropertyIsActive ||
         a->mSelector == kAudioStreamPropertyVirtualFormat ||
         a->mSelector == kAudioStreamPropertyPhysicalFormat;
}

static OSStatus IsPropertySettable(AudioServerPlugInDriverRef driver, AudioObjectID obj,
                                   pid_t pid, const AudioObjectPropertyAddress *a,
                                   Boolean *outSettable) {
  if (!HasProperty(driver, obj, pid, a)) return kAudioHardwareUnknownPropertyError;
  if (outSettable) *outSettable = Settable(obj, a);
  return noErr;
}

static OSStatus GetPropertyDataSize(AudioServerPlugInDriverRef driver, AudioObjectID obj,
                                    pid_t pid, const AudioObjectPropertyAddress *a,
                                    UInt32 qSize, const void *q, UInt32 *outSize) {
  (void)pid;
  if (driver != gDriverRef) return kAudioHardwareBadObjectError;
  return Prop(obj, a, qSize, q, 0, outSize, NULL);
}

static OSStatus GetPropertyData(AudioServerPlugInDriverRef driver, AudioObjectID obj, pid_t pid,
                                const AudioObjectPropertyAddress *a, UInt32 qSize,
                                const void *q, UInt32 inSize, UInt32 *outSize, void *out) {
  (void)pid;
  if (driver != gDriverRef) return kAudioHardwareBadObjectError;
  if (out == NULL) return kAudioHardwareIllegalOperationError;
  return Prop(obj, a, qSize, q, inSize, outSize, out);
}

static OSStatus SetPropertyData(AudioServerPlugInDriverRef driver, AudioObjectID obj, pid_t pid,
                                const AudioObjectPropertyAddress *a, UInt32 qSize,
                                const void *q, UInt32 inSize, const void *data) {
  (void)pid; (void)qSize; (void)q;
  if (driver != gDriverRef) return kAudioHardwareBadObjectError;
  if (!HasProperty(driver, obj, pid, a)) return kAudioHardwareUnknownPropertyError;
  if (!Settable(obj, a)) return kAudioHardwareUnsupportedOperationError;
  int s = StreamIndex(obj);
  if (a->mSelector == kAudioStreamPropertyIsActive) {
    if (inSize != sizeof(UInt32)) return kAudioHardwareBadPropertySizeError;
    pthread_mutex_lock(&gLock);
    gStreamActive[s] = *(const UInt32 *)data != 0;
    pthread_mutex_unlock(&gLock);
    if (gHost) gHost->PropertiesChanged(gHost, obj, 1, a);
    return noErr;
  }
  if (inSize != sizeof(AudioStreamBasicDescription)) return kAudioHardwareBadPropertySizeError;
  const AudioStreamBasicDescription *f = data;
  AudioStreamBasicDescription ours = Format();
  if (f->mSampleRate != ours.mSampleRate || f->mFormatID != ours.mFormatID ||
      f->mChannelsPerFrame != ours.mChannelsPerFrame ||
      f->mBitsPerChannel != ours.mBitsPerChannel) {
    return kAudioDeviceUnsupportedFormatError;
  }
  return noErr;
}

// ---- IO -------------------------------------------------------------------

static OSStatus StartIO(AudioServerPlugInDriverRef driver, AudioObjectID dev, UInt32 client) {
  (void)client;
  int d = DevIndex(dev);
  if (driver != gDriverRef || d < 0) return kAudioHardwareBadObjectError;
  pthread_mutex_lock(&gLock);
  if (gRunning[0] + gRunning[1] == 0) {
    gAnchorHostTime = mach_absolute_time();
    gTimeStampCount = 0;
    memset(gRing, 0, sizeof gRing);
  }
  gRunning[d]++;
  pthread_mutex_unlock(&gLock);
  return noErr;
}

static OSStatus StopIO(AudioServerPlugInDriverRef driver, AudioObjectID dev, UInt32 client) {
  (void)client;
  int d = DevIndex(dev);
  if (driver != gDriverRef || d < 0) return kAudioHardwareBadObjectError;
  pthread_mutex_lock(&gLock);
  if (gRunning[d] > 0) gRunning[d]--;
  pthread_mutex_unlock(&gLock);
  return noErr;
}

static OSStatus GetZeroTimeStamp(AudioServerPlugInDriverRef driver, AudioObjectID dev,
                                 UInt32 client, Float64 *outSampleTime, UInt64 *outHostTime,
                                 UInt64 *outSeed) {
  (void)client;
  if (driver != gDriverRef || DevIndex(dev) < 0) return kAudioHardwareBadObjectError;
  pthread_mutex_lock(&gLock);
  UInt64 now = mach_absolute_time();
  Float64 ticksPerRing = gTicksPerFrame * kRingFrames;
  UInt64 next = gAnchorHostTime + (UInt64)((Float64)(gTimeStampCount + 1) * ticksPerRing);
  if (next <= now) ++gTimeStampCount;
  *outSampleTime = (Float64)(gTimeStampCount * kRingFrames);
  *outHostTime = gAnchorHostTime + (UInt64)((Float64)gTimeStampCount * ticksPerRing);
  *outSeed = 1;
  pthread_mutex_unlock(&gLock);
  return noErr;
}

static OSStatus WillDoIOOperation(AudioServerPlugInDriverRef driver, AudioObjectID dev,
                                  UInt32 client, UInt32 op, Boolean *outWillDo,
                                  Boolean *outInPlace) {
  (void)client;
  int d = DevIndex(dev);
  if (driver != gDriverRef || d < 0) return kAudioHardwareBadObjectError;
  bool will = (d == 0 && op == kAudioServerPlugInIOOperationReadInput) ||
              (d == 1 && op == kAudioServerPlugInIOOperationWriteMix);
  if (outWillDo) *outWillDo = will;
  if (outInPlace) *outInPlace = true;
  return noErr;
}

static OSStatus BeginIOOperation(AudioServerPlugInDriverRef driver, AudioObjectID dev,
                                 UInt32 client, UInt32 op, UInt32 frames,
                                 const AudioServerPlugInIOCycleInfo *cycle) {
  (void)client; (void)op; (void)frames; (void)cycle;
  return driver == gDriverRef && DevIndex(dev) >= 0 ? noErr : kAudioHardwareBadObjectError;
}

static OSStatus EndIOOperation(AudioServerPlugInDriverRef driver, AudioObjectID dev,
                               UInt32 client, UInt32 op, UInt32 frames,
                               const AudioServerPlugInIOCycleInfo *cycle) {
  (void)client; (void)op; (void)frames; (void)cycle;
  return driver == gDriverRef && DevIndex(dev) >= 0 ? noErr : kAudioHardwareBadObjectError;
}

static UInt32 RingIndex(Float64 sampleTime, UInt32 offset) {
  int64_t t = (int64_t)llround(sampleTime) + offset;
  int64_t r = t % kRingFrames;
  return (UInt32)(r < 0 ? r + kRingFrames : r);
}

static OSStatus DoIOOperation(AudioServerPlugInDriverRef driver, AudioObjectID dev,
                              AudioObjectID stream, UInt32 client, UInt32 op, UInt32 frames,
                              const AudioServerPlugInIOCycleInfo *cycle, void *main,
                              void *secondary) {
  (void)client; (void)secondary;
  if (driver != gDriverRef || DevIndex(dev) < 0) return kAudioHardwareBadObjectError;
  float *buffer = main;
  if (stream == kObjMicStream && op == kAudioServerPlugInIOOperationReadInput) {
    for (UInt32 i = 0; i < frames; i++) {
      UInt32 idx = RingIndex(cycle->mInputTime.mSampleTime, i);
      buffer[i] = gRing[idx];
      gRing[idx] = 0;
    }
  } else if (stream == kObjFeedStream && op == kAudioServerPlugInIOOperationWriteMix) {
    for (UInt32 i = 0; i < frames; i++) {
      gRing[RingIndex(cycle->mOutputTime.mSampleTime, i)] = buffer[i];
    }
  }
  return noErr;
}
