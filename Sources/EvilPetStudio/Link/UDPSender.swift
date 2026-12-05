import Darwin
import Foundation

/// One unconnected UDP socket that sends datagrams to 127.0.0.1 ports. Used for the link's
/// app → plug-in traffic: a plain `sendto` per datagram, nothing to set up per subscriber.
final class UDPSender {
    private let socketDescriptor: Int32

    init?() {
        socketDescriptor = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard socketDescriptor >= 0 else { return nil }
    }

    deinit { close(socketDescriptor) }

    /// Sends `data` to 127.0.0.1:`port`. A plug-in that has gone away just drops it.
    func send(_ data: Data, to port: UInt16) {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        data.withUnsafeBytes { bytes in
            withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    _ = sendto(socketDescriptor, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }
}
