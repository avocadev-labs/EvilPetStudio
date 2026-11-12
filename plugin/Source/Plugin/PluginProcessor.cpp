#include "PluginProcessor.h"
#include "Gui/PluginEditor.h"
#include "Link/LinkProtocol.h"
#include "LocalPanel.h"
#include "ParameterMapping.h"

namespace evp {
namespace {

constexpr int timerHz = 50;
constexpr const char* presetId = "preset";
constexpr const char* appBundleId = "studio.evilpet.app";
constexpr int playNote = 60;
constexpr int playCc = 58;
constexpr int bypassCc = 59;

const char* keyName(PanelKey key) {
    switch (key) {
        case PanelKey::record: return "record";
        case PanelKey::bypass: return "bypass";
        case PanelKey::play: return "play";
        case PanelKey::shift: return "shift";
    }
    return "";
}

const char* functionName(FunctionKey key) {
    switch (key) {
        case FunctionKey::clear: return "clear";
        case FunctionKey::random: return "random";
        case FunctionKey::lfoAssign: return "lfoAssign";
        case FunctionKey::lfoSelect: return "lfoSelect";
    }
    return "";
}

const char* pressName(PressKind kind) {
    switch (kind) {
        case PressKind::click: return "click";
        case PressKind::hold: return "hold";
        case PressKind::shiftClick: return "shiftClick";
        case PressKind::shiftHold: return "shiftHold";
    }
    return "";
}

} // namespace

EvilPetProcessor::EvilPetProcessor()
    : AudioProcessor(BusesProperties()
                         .withInput("Input", juce::AudioChannelSet::stereo(), true)
                         .withOutput("Output", juce::AudioChannelSet::stereo(), true)),
      state(*this, nullptr, "EvilPetState", createLayout()),
      lastSent(definitions.size(), 0) {
    takeBaseline();
    refreshLocalPanel();
    startTimerHz(timerHz);
    // A new instance captures the last input picked anywhere; a loaded set overrides it afterwards.
    juce::MessageManager::callAsync([safe = juce::WeakReference<EvilPetProcessor>(this)] {
        if (safe != nullptr)
            safe->selectAudioInput(AudioInputCapture::remembered());
    });
}

EvilPetProcessor::~EvilPetProcessor() { stopTimer(); }

juce::AudioProcessorValueTreeState::ParameterLayout EvilPetProcessor::createLayout() {
    juce::AudioProcessorValueTreeState::ParameterLayout layout;
    for (const auto& d : definitions) {
        const juce::ParameterID id {d.id, 1};
        if (!d.choices.isEmpty())
            layout.add(std::make_unique<juce::AudioParameterChoice>(id, d.name, d.choices, 0));
        else if (d.toggle)
            layout.add(std::make_unique<juce::AudioParameterBool>(id, d.name, false));
        else
            layout.add(std::make_unique<juce::AudioParameterInt>(id, d.name, 0, 127, d.initial));
    }
    layout.add(std::make_unique<juce::AudioParameterInt>(juce::ParameterID {presetId, 1}, "Preset index", 0, 127, 0));
    return layout;
}

bool EvilPetProcessor::isBusesLayoutSupported(const BusesLayout& layouts) const {
    const auto out = layouts.getMainOutputChannelSet();
    return layouts.getMainInputChannelSet() == out
        && (out == juce::AudioChannelSet::stereo() || out == juce::AudioChannelSet::mono());
}

void EvilPetProcessor::prepareToPlay(double sampleRate, int maximumBlock) {
    captured.setSize(2, maximumBlock);
    capture.prepare(sampleRate, maximumBlock);
    setLatencySamples(capture.latencyFrames());
}

void EvilPetProcessor::processBlock(juce::AudioBuffer<float>& audio, juce::MidiBuffer& midi) {
    midi.clear();
    const int frames = audio.getNumSamples();
    if (!capture.isActive() || frames > captured.getNumSamples())
        return;
    capture.read(captured, frames);
    if (audio.getNumChannels() == 1) {
        audio.copyFrom(0, 0, captured.getReadPointer(0), frames, 0.5f);
        audio.addFrom(0, 0, captured, 1, 0, frames, 0.5f);
        return;
    }
    for (int ch = 0; ch < juce::jmin(2, audio.getNumChannels()); ++ch)
        audio.copyFrom(ch, 0, captured, ch, 0, frames);
}

void EvilPetProcessor::selectAudioInput(const CaptureSource& source) {
    capture.select(source);
    AudioInputCapture::remember(source);
    setLatencySamples(capture.latencyFrames());
    panelChanged.sendChangeMessage();
}

int EvilPetProcessor::rawValue(size_t index) const {
    const auto& d = definitions[index];
    return evp::rawValue(d, state.getRawParameterValue(d.id)->load());
}

int EvilPetProcessor::rawValue(const juce::String& id) const {
    const int index = definitionIndex(id);
    return index < 0 ? 0 : rawValue((size_t) index);
}

int EvilPetProcessor::presetValue() const {
    return juce::roundToInt(state.getRawParameterValue(presetId)->load());
}

void EvilPetProcessor::takeBaseline() {
    for (size_t i = 0; i < definitions.size(); ++i)
        lastSent[i] = rawValue(i);
    lastPreset = presetValue();
}

void EvilPetProcessor::refreshLocalPanel() {
    if (model.linked)
        return;
    model.program = presetValue() + 1;
    // Same rule as the app: coral while a MIDI output is there, grey without one.
    model.hardware = direct.isOpen() ? HardwareStatus::unverified : HardwareStatus::disconnected;
    fillLocalKnobs(model, [this](const juce::String& id) { return rawValue(id); });
    panelChanged.sendChangeMessage();
}

void EvilPetProcessor::sendParameter(size_t index, int raw) {
    if (link.isLinked())
        link.send(link::set, {juce::String(definitions[index].id), raw});
    else
        direct.controller(definitions[index].cc, raw);
}

void EvilPetProcessor::timerCallback() {
    if (restoring.load())
        return;
    bool changed = false;
    for (size_t i = 0; i < definitions.size(); ++i) {
        const int value = rawValue(i);
        if (value == lastSent[i])
            continue;
        lastSent[i] = value;
        sendParameter(i, value);
        changed = true;
    }
    const int preset = presetValue();
    if (preset != lastPreset) {
        lastPreset = preset;
        if (link.isLinked())
            link.send(link::program, {preset});
        else
            direct.programChange(preset);
        changed = true;
    }
    if (changed)
        refreshLocalPanel();
}

void EvilPetProcessor::linkParameterChanged(const juce::String& id, int value) {
    const int index = definitionIndex(id);
    if (index < 0)
        return;
    const auto& d = definitions[(size_t) index];
    const float plain = plainValue(d, value);
    // Record the normalised value as sent first, so this update is never echoed back to the app.
    lastSent[(size_t) index] = evp::rawValue(d, plain);
    if (auto* parameter = state.getParameter(d.id))
        parameter->setValueNotifyingHost(parameter->convertTo0to1(plain));
}

void EvilPetProcessor::linkPanelChanged() {
    if (model.linked) {
        // Mirror the encoder's Program Change into the automatable preset index, without sending it.
        const int preset = juce::jlimit(0, 127, model.program - 1);
        if (preset != presetValue()) {
            lastPreset = preset;
            if (auto* parameter = state.getParameter(presetId))
                parameter->setValueNotifyingHost(parameter->convertTo0to1((float) preset));
        }
        panelChanged.sendChangeMessage();
    } else {
        model.status = "EVIL PET Studio is not running: direct MIDI only.";
        refreshLocalPanel();
    }
}

// MARK: PanelActions

void EvilPetProcessor::changeParameter(const juce::String& id, int value) {
    const int index = definitionIndex(id);
    if (index < 0) {
        // Not a plug-in parameter (e.g. a firmware-only CC): only the app can set it.
        link.send(link::set, {id, value});
        return;
    }
    const auto& d = definitions[(size_t) index];
    if (auto* parameter = state.getParameter(d.id)) {
        // A host gesture, so Live records automation while the user drags a panel knob.
        parameter->beginChangeGesture();
        parameter->setValueNotifyingHost(parameter->convertTo0to1(plainValue(d, value)));
        parameter->endChangeGesture();
    }
}

void EvilPetProcessor::resetParameter(const juce::String& id) {
    if (link.isLinked()) {
        link.send(link::reset, {id});
        return;
    }
    const int index = definitionIndex(id);
    if (index >= 0)
        changeParameter(id, definitions[(size_t) index].initial);
}

void EvilPetProcessor::pressKey(PanelKey key, bool down) {
    if (link.isLinked()) {
        link.send(link::key, {juce::String(keyName(key)), down ? 1 : 0});
        return;
    }
    switch (key) {
        case PanelKey::shift:
            if (down) {
                model.shift = !model.shift;
                refreshLocalPanel();
            }
            break;
        case PanelKey::record:
            if (down)
                changeParameter("recordEnable", rawValue(juce::String("recordEnable")) > 63 ? 0 : 127);
            break;
        case PanelKey::bypass:
            if (down) {
                fallbackBypass = !fallbackBypass;
                direct.controller(bypassCc, fallbackBypass ? 127 : 0);
            }
            break;
        case PanelKey::play:
            // The app's hold sequence: CC58 starts the transport, note 60 sounds the voice.
            if (down) {
                direct.controller(playCc, 127);
                direct.note(playNote, true);
            } else {
                direct.note(playNote, false);
                direct.controller(playCc, 0);
            }
            break;
    }
}

void EvilPetProcessor::pressFunction(FunctionKey key, PressKind kind) {
    if (link.isLinked()) {
        link.send(link::function, {juce::String(functionName(key)), juce::String(pressName(kind))});
        return;
    }
    if (key == FunctionKey::lfoSelect && kind == PressKind::click) {
        selectLfo(model.lfoSelection % 3 + 1);
        return;
    }
    model.status = "Function keys need EVIL PET Studio: open it to use them.";
    panelChanged.sendChangeMessage();
}

void EvilPetProcessor::selectLfo(int lfo) {
    if (link.isLinked()) {
        link.send(link::lfo, {lfo});
        return;
    }
    model.lfoSelection = juce::jlimit(1, 3, lfo);
    refreshLocalPanel();
}

void EvilPetProcessor::turnEncoder(int steps) {
    if (link.isLinked()) {
        link.send(link::encoder, {steps});
        return;
    }
    model.program = juce::jlimit(1, 128, model.program + steps);
    panelChanged.sendChangeMessage();
}

void EvilPetProcessor::loadProgram() {
    if (link.isLinked()) {
        link.send(link::loadProgram);
        return;
    }
    if (auto* parameter = state.getParameter(presetId))
        parameter->setValueNotifyingHost(parameter->convertTo0to1((float) (model.program - 1)));
    // Re-send even when unchanged: LOAD means "load it now".
    direct.programChange(model.program - 1);
    lastPreset = model.program - 1;
}

void EvilPetProcessor::cycleOledMode() { link.send(link::oledMode); }

void EvilPetProcessor::undo() { link.send(link::undo); }

void EvilPetProcessor::resyncKeys() { link.send(link::resync); }

void EvilPetProcessor::openApp() {
    if (link.isLinked()) {
        link.send(link::open);
        return;
    }
    juce::ChildProcess launcher;
    launcher.start(juce::StringArray {"/usr/bin/open", "-b", appBundleId});
}

void EvilPetProcessor::recallSetValues() {
    for (size_t i = 0; i < recallValues.size() && i < definitions.size(); ++i) {
        // Performance toggles (RECORD, sustain) are not part of a sound; never replay them.
        if (definitions[i].toggle)
            continue;
        lastSent[i] = -1;
        changeParameter(definitions[i].id, recallValues[i]);
    }
}

void EvilPetProcessor::panic() { direct.panic(); }

// MARK: State

void EvilPetProcessor::getStateInformation(juce::MemoryBlock& destination) {
    auto tree = state.copyState();
    tree.setProperty("port", direct.identifier(), nullptr);
    tree.setProperty("channel", direct.getChannel(), nullptr);
    tree.setProperty("audioIn", capture.source().toString(), nullptr);
    if (auto xml = tree.createXml())
        copyXmlToBinary(*xml, destination);
}

void EvilPetProcessor::setStateInformation(const void* data, int size) {
    auto xml = getXmlFromBinary(data, size);
    if (xml == nullptr || !xml->hasTagName(state.state.getType()))
        return;
    restoring = true;
    const auto tree = juce::ValueTree::fromXml(*xml);
    state.replaceState(tree);
    const auto port = tree.getProperty("port").toString();
    const int channel = (int) tree.getProperty("channel", 1);
    // Sets saved before audio capture keep whatever the new instance picked.
    const auto audioIn = tree.getPropertyPointer("audioIn");
    const auto source = audioIn != nullptr ? std::optional(CaptureSource::fromString(audioIn->toString())) : std::nullopt;
    // CoreMIDI endpoints change on the message thread. Loading a set sends nothing: the baseline
    // is the restored values; "Recall set values" sends them on request.
    juce::MessageManager::callAsync([safe = juce::WeakReference<EvilPetProcessor>(this), port, channel, source] {
        if (safe == nullptr)
            return;
        safe->direct.setChannel(channel);
        safe->direct.select(port);
        if (source && *source != safe->capture.source())
            safe->selectAudioInput(*source);
        safe->takeBaseline();
        safe->recallValues = safe->lastSent;
        safe->restoring = false;
        safe->refreshLocalPanel();
    });
}

juce::AudioProcessorEditor* EvilPetProcessor::createEditor() { return new PluginEditor(*this); }

} // namespace evp

juce::AudioProcessor* JUCE_CALLTYPE createPluginFilter() { return new evp::EvilPetProcessor(); }
