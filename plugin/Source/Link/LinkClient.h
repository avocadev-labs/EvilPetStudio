#pragma once
#include "LinkDecoder.h"
#include <juce_osc/juce_osc.h>

namespace evp {

/// The plug-in's end of EVIL PET Link. Listens on its own port, subscribes to the app once a
/// second, and turns app messages into PanelModel updates. All callbacks run on the message thread.
class LinkClient final : private juce::OSCReceiver::Listener<juce::OSCReceiver::MessageLoopCallback>,
                         private juce::Timer {
public:
    class Listener {
    public:
        virtual ~Listener() = default;
        /// The app reported a parameter's base value (any source: knob, hardware, preset, LFO base).
        virtual void linkParameterChanged(const juce::String& id, int value) = 0;
        /// Something the panel shows changed, or the link came up or went down.
        virtual void linkPanelChanged() = 0;
    };

    LinkClient(PanelModel& model, Listener& listener);
    ~LinkClient() override;

    bool isLinked() const { return linked; }
    /// The port this instance listens on, 0 when every port of the range is taken.
    int port() const { return listenPort; }

    /// Sends a plug-in → app message; the listening port is prepended. Dropped when not linked,
    /// except `discover`.
    void send(const char* address, std::initializer_list<juce::OSCArgument> arguments = {});

private:
    void oscMessageReceived(const juce::OSCMessage& message) override;
    void timerCallback() override;
    void setLinked(bool isUp);

    PanelModel& model;
    Listener& listener;
    juce::OSCReceiver receiver;
    juce::OSCSender sender;
    int listenPort = 0;
    bool linked = false;
    double lastHello = 0.0;
};

} // namespace evp
