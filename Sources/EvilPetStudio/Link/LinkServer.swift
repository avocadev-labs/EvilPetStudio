import EvilPetCore
import Foundation
import Network

/// The app's end of EVIL PET Link (docs/EVIL_PET_LINK.md): listens on 127.0.0.1:47600 for Evil Pet
/// Studio VST3 instances and keeps each one's panel in step with this app. The app stays the only
/// owner of the PET's MIDI port; plug-in gestures and host automation arrive here as requests and
/// run through the same controller calls as the Panel tab.
@MainActor
final class LinkServer {
    /// Panel refresh rate while at least one plug-in is subscribed; idle otherwise.
    private static let refreshHz = 30.0

    private let controller: StudioController
    private let showEditor: () -> Void
    private var listener: NWListener?
    private var inbound: [NWConnection] = []
    private let sender = UDPSender()
    private var subscribers = LinkSubscribers()
    private var timer: Timer?
    private var card = LinkSnapshot.card()
    private var cardRefreshed = Date.distantPast

    /// - Parameters:
    ///   - controller: the app's one controller, which owns MIDI and state.
    ///   - showEditor: brings the editor window forward (a plug-in's "Show in EVIL PET Studio").
    init(controller: StudioController, showEditor: @escaping () -> Void) {
        self.controller = controller
        self.showEditor = showEditor
    }

    /// Starts listening. A second running copy of the app can't bind the port; it then just has no link.
    func start() {
        let parameters = NWParameters.udp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(integerLiteral: LinkProtocol.appPort))
        guard let listener = try? NWListener(using: parameters) else { return }
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.accept(connection) }
        }
        listener.start(queue: .main)
        self.listener = listener
    }

    /// Tells every plug-in the app is going away, so they fall back at once instead of timing out.
    func stop() {
        broadcast(OSCMessage(LinkProtocol.Address.bye))
        timer?.invalidate()
        listener?.cancel()
        inbound.forEach { $0.cancel() }
    }

    // MARK: Receiving

    private func accept(_ connection: NWConnection) {
        inbound.append(connection)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard case .cancelled = state, let connection else { return }
            MainActor.assumeIsolated { self?.inbound.removeAll { $0 === connection } }
        }
        connection.start(queue: .main)
        receive(on: connection)
    }

    private func receive(on connection: NWConnection) {
        connection.receiveMessage { [weak self] data, _, _, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let data, let message = OSCMessage(data: data), let request = LinkRequest(message) {
                    self.handle(request)
                }
                if error == nil { self.receive(on: connection) } else { connection.cancel() }
            }
        }
    }

    private func handle(_ request: LinkRequest) {
        let port = request.port
        switch request.command {
        case .discover:
            if subscribers.discover(port, at: Date()) { subscribe(port) }
            return
        case .requestState:
            subscribers.resync(port)
        case .leave:
            unsubscribe(port)
            return
        default:
            // Only subscribed plug-ins may change anything.
            guard subscribers.ports.contains(port) else { return }
            perform(request.command)
        }
        tick()
    }

    /// Runs a plug-in request through the same controller calls as the Panel tab.
    private func perform(_ command: LinkRequest.Command) {
        switch command {
        case .set(let id, let value): controller.setValue(id, value)
        case .reset(let id): controller.reset(id)
        case .key(.record, down: true): controller.toggleRecord()
        case .key(.bypass, down: true): controller.toggleBypass()
        case .key(.shift, down: true): controller.shiftLatched.toggle()
        case .key(.play, let down): controller.play(pressed: down)
        case .key: break
        case .function(let key, let kind): controller.press(key, kind)
        case .selectLFO(let lfo): controller.lfoSelection = lfo
        case .turnEncoder(let steps): controller.turnEncoder(by: steps)
        case .program(let program):
            controller.turnEncoder(by: program - controller.programIndex)
            controller.clickEncoder()
        case .loadProgram: controller.clickEncoder()
        case .cycleOLEDMode: UserDefaults.standard.set(OLEDMode.current.next.rawValue, forKey: OLEDMode.storageKey)
        case .undo: controller.undoFunction()
        case .resyncKeys: controller.resyncKeyStates()
        case .showEditor: showEditor()
        case .discover, .requestState, .leave: break
        }
    }

    // MARK: Sending

    private func subscribe(_ port: UInt16) {
        updateActivity()
    }

    private func unsubscribe(_ port: UInt16) {
        subscribers.remove(port)
        updateActivity()
    }

    /// Refreshes (and runs the level meters, which the plug-in's OLED shows too) only while a
    /// plug-in is subscribed.
    private func updateActivity() {
        if !subscribers.isEmpty, timer == nil {
            AudioInputMeter.shared.attach()
            timer = Timer.scheduledTimer(withTimeInterval: 1 / Self.refreshHz, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        } else if subscribers.isEmpty, let running = timer {
            running.invalidate()
            timer = nil
            AudioInputMeter.shared.detach()
        }
    }

    private func tick() {
        let now = Date()
        if !subscribers.expire(at: now).isEmpty { updateActivity() }
        guard !subscribers.isEmpty else { return }
        if now.timeIntervalSince(cardRefreshed) >= LinkProtocol.helloInterval {
            card = LinkSnapshot.card()
            cardRefreshed = now
        }
        var snapshot = LinkSnapshot.messages(controller)
        snapshot["card"] = card
        let hello = LinkSnapshot.hello
        for port in subscribers.ports {
            subscribers.pending(for: port, snapshot: snapshot, hello: hello, at: now).forEach { sender?.send($0, to: port) }
        }
    }

    private func broadcast(_ message: OSCMessage) {
        let bytes = message.encoded
        subscribers.ports.forEach { sender?.send(bytes, to: $0) }
    }
}
