#include "LinkClient.h"
#include "LinkProtocol.h"

namespace evp {

LinkClient::LinkClient(PanelModel& panelModel, Listener& owner) : model(panelModel), listener(owner) {
    for (int candidate = link::firstInstancePort; candidate <= link::lastInstancePort; ++candidate)
        if (receiver.connect(candidate)) {
            listenPort = candidate;
            break;
        }
    receiver.addListener(this);
    sender.connect("127.0.0.1", link::appPort);
    timerCallback();
    startTimer(link::discoverIntervalMs);
}

LinkClient::~LinkClient() {
    stopTimer();
    send(link::leave);
    receiver.removeListener(this);
    receiver.disconnect();
    sender.disconnect();
}

void LinkClient::send(const char* address, std::initializer_list<juce::OSCArgument> arguments) {
    const bool isDiscover = juce::String(address) == link::discover;
    if (listenPort == 0 || (!linked && !isDiscover))
        return;
    juce::OSCMessage message {juce::OSCAddressPattern(address)};
    message.addInt32(listenPort);
    for (const auto& argument : arguments)
        message.addArgument(argument);
    sender.send(message);
}

void LinkClient::oscMessageReceived(const juce::OSCMessage& message) {
    const auto decoded = link::decode(message, model);
    using Kind = link::Decoded::Kind;
    switch (decoded.kind) {
        case Kind::hello:
            lastHello = juce::Time::getMillisecondCounterHiRes() / 1000.0;
            setLinked(true);
            break;
        case Kind::bye:
            setLinked(false);
            break;
        case Kind::parameter:
            if (linked)
                listener.linkParameterChanged(decoded.id, decoded.value);
            break;
        case Kind::panel:
            if (linked)
                listener.linkPanelChanged();
            break;
        case Kind::ignored:
            break;
    }
}

void LinkClient::timerCallback() {
    // A lost app (quit, crash) never says bye: time it out, keep asking so it relinks on relaunch.
    const double now = juce::Time::getMillisecondCounterHiRes() / 1000.0;
    if (linked && now - lastHello > link::helloTimeoutSeconds)
        setLinked(false);
    send(link::discover);
}

void LinkClient::setLinked(bool isUp) {
    if (linked == isUp)
        return;
    linked = isUp;
    model.linked = isUp;
    // A fresh subscription gets the full state; ask explicitly in case the app saw us before.
    if (isUp)
        send(link::requestState);
    listener.linkPanelChanged();
}

} // namespace evp
