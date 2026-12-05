#include "CoreAudioInput.h"

namespace evp {
namespace {

AudioObjectPropertyAddress address(AudioObjectPropertySelector selector, AudioObjectPropertyScope scope = kAudioObjectPropertyScopeGlobal,
                                   AudioObjectPropertyElement element = kAudioObjectPropertyElementMain) {
    return {selector, scope, element};
}

template <typename T>
T scalar(AudioObjectID object, const AudioObjectPropertyAddress& where, T fallback) {
    T value = fallback;
    UInt32 size = sizeof(T);
    return AudioObjectGetPropertyData(object, &where, 0, nullptr, &size, &value) == noErr ? value : fallback;
}

juce::String string(AudioObjectID object, const AudioObjectPropertyAddress& where) {
    CFStringRef value = nullptr;
    UInt32 size = sizeof(value);
    if (AudioObjectGetPropertyData(object, &where, 0, nullptr, &size, &value) != noErr || value == nullptr)
        return {};
    const auto result = juce::String::fromCFString(value);
    CFRelease(value);
    return result;
}

int inputChannelCount(AudioObjectID object) {
    const auto where = address(kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeInput);
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(object, &where, 0, nullptr, &size) != noErr || size == 0)
        return 0;
    juce::HeapBlock<char> storage(size);
    auto* list = reinterpret_cast<AudioBufferList*>(storage.get());
    if (AudioObjectGetPropertyData(object, &where, 0, nullptr, &size, list) != noErr)
        return 0;
    int channels = 0;
    for (UInt32 i = 0; i < list->mNumberBuffers; ++i)
        channels += (int) list->mBuffers[i].mNumberChannels;
    return channels;
}

/// The IOProc reads raw floats, so every input stream must present Float32 linear PCM.
bool inputsAreFloat(AudioObjectID object) {
    const auto where = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput);
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(object, &where, 0, nullptr, &size) != noErr)
        return false;
    std::vector<AudioStreamID> streams(size / sizeof(AudioStreamID));
    if (AudioObjectGetPropertyData(object, &where, 0, nullptr, &size, streams.data()) != noErr)
        return false;
    for (const auto stream : streams) {
        const auto format = scalar(stream, address(kAudioStreamPropertyVirtualFormat), AudioStreamBasicDescription {});
        if (format.mFormatID != kAudioFormatLinearPCM || (format.mFormatFlags & kAudioFormatFlagIsFloat) == 0
            || format.mBitsPerChannel != 32 || (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0)
            return false;
    }
    return true;
}

AudioObjectID deviceForUid(const juce::String& uid) {
    const auto where = address(kAudioHardwarePropertyTranslateUIDToDevice);
    CFStringRef key = uid.toCFString();
    AudioObjectID device = kAudioObjectUnknown;
    UInt32 size = sizeof(device);
    AudioObjectGetPropertyData(kAudioObjectSystemObject, &where, sizeof(key), &key, &size, &device);
    CFRelease(key);
    return device;
}

const AudioObjectPropertyAddress rateAddress = address(kAudioDevicePropertyNominalSampleRate);

} // namespace

std::vector<CoreAudioInput::DeviceInfo> CoreAudioInput::inputDevices() {
    std::vector<DeviceInfo> result;
    const auto where = address(kAudioHardwarePropertyDevices);
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &where, 0, nullptr, &size) != noErr)
        return result;
    std::vector<AudioObjectID> ids(size / sizeof(AudioObjectID));
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &where, 0, nullptr, &size, ids.data()) != noErr)
        return result;
    for (const auto id : ids) {
        const int channels = inputChannelCount(id);
        if (channels == 0)
            continue;
        DeviceInfo info {string(id, address(kAudioDevicePropertyDeviceUID)), string(id, address(kAudioObjectPropertyName)), {}};
        for (int ch = 0; ch < channels; ++ch) {
            const auto name = string(id, address(kAudioObjectPropertyElementName, kAudioObjectPropertyScopeInput, (UInt32) ch + 1));
            info.inputs.add(name.isNotEmpty() ? name : "In " + juce::String(ch + 1));
        }
        result.push_back(info);
    }
    return result;
}

double CoreAudioInput::nominalRate(const juce::String& uid) { return scalar(deviceForUid(uid), rateAddress, 0.0); }

int CoreAudioInput::bufferFrames(const juce::String& uid) {
    return (int) scalar(deviceForUid(uid), address(kAudioDevicePropertyBufferFrameSize), UInt32 {0});
}

juce::String CoreAudioInput::open(const juce::String& uid, int firstChannel, int numChannels, Sink& target) {
    close();
    device = deviceForUid(uid);
    if (device == kAudioObjectUnknown)
        return "not connected";
    if (firstChannel < 0 || numChannels < 1 || firstChannel + numChannels > inputChannelCount(device))
        return "that input no longer exists";
    if (!inputsAreFloat(device))
        return "unsupported sample format";
    sink = &target;
    first = firstChannel;
    count = juce::jmin(2, numChannels);
    if (AudioDeviceCreateIOProcID(device, ioProc, this, &procId) != noErr || procId == nullptr) {
        procId = nullptr;
        return "could not attach to the device";
    }
    AudioObjectAddPropertyListener(device, &rateAddress, rateListener, this);
    if (AudioDeviceStart(device, procId) != noErr) {
        close();
        return "could not start the device";
    }
    return {};
}

void CoreAudioInput::close() {
    if (procId == nullptr)
        return;
    // AudioDeviceStop waits for a running IOProc to return, so `this` is safe to release after.
    AudioDeviceStop(device, procId);
    AudioObjectRemovePropertyListener(device, &rateAddress, rateListener, this);
    AudioDeviceDestroyIOProcID(device, procId);
    procId = nullptr;
}

OSStatus CoreAudioInput::ioProc(AudioObjectID, const AudioTimeStamp*, const AudioBufferList* input, const AudioTimeStamp*,
                                AudioBufferList*, const AudioTimeStamp*, void* self) {
    if (input != nullptr)
        static_cast<CoreAudioInput*>(self)->deliver(*input);
    return noErr;
}

OSStatus CoreAudioInput::rateListener(AudioObjectID object, UInt32, const AudioObjectPropertyAddress*, void* self) {
    auto& owner = *static_cast<CoreAudioInput*>(self);
    if (owner.sink != nullptr)
        owner.sink->rateChanged(scalar(object, rateAddress, 0.0));
    return noErr;
}

void CoreAudioInput::deliver(const AudioBufferList& input) {
    float* outputs[] = {left.get(), right.get()};
    int frames = 0, base = 0, found = 0;
    // Channels are numbered across all input streams; each stream is interleaved Float32.
    for (UInt32 b = 0; b < input.mNumberBuffers && found < count; ++b) {
        const auto& buffer = input.mBuffers[b];
        const int width = (int) buffer.mNumberChannels;
        if (width == 0 || buffer.mData == nullptr) {
            base += width;
            continue;
        }
        frames = juce::jmin(maxFrames, (int) (buffer.mDataByteSize / (sizeof(float) * (UInt32) width)));
        const auto* samples = static_cast<const float*>(buffer.mData);
        for (int ch = 0; ch < count; ++ch) {
            const int local = first + ch - base;
            if (local < 0 || local >= width)
                continue;
            for (int i = 0; i < frames; ++i)
                outputs[ch][i] = samples[i * width + local];
            ++found;
        }
        base += width;
    }
    if (found == count && frames > 0)
        sink->received(outputs, count, frames);
}

} // namespace evp
