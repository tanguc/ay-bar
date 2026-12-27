// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation

/// Where a provider sends the browser after a sign-in, when that is a port on
/// the Mac the browser runs on.
public struct GatewayLoginReturn: Equatable, Sendable {
    /// `localhost` or `127.0.0.1`
    public let host: String
    public let port: UInt16
    public let path: String

    /// Reads the `redirect_uri` of a sign-in page; `nil` when it has none, or
    /// one that leads elsewhere
    public init?(signInPage: URL) {
        let items = URLComponents(url: signInPage, resolvingAgainstBaseURL: false)?.queryItems
        guard let to = items?.first(where: { $0.name == "redirect_uri" })?.value.flatMap({ URLComponents(string: $0) }),
              to.scheme?.lowercased() == "http", let host = to.host?.lowercased(), ["localhost", "127.0.0.1"].contains(host),
              let port = to.port.flatMap(UInt16.init(exactly:)), port > 0 else { return nil }
        self.host = host
        self.port = port
        path = to.percentEncodedPath.isEmpty ? "/" : to.percentEncodedPath
    }
}

/// Waits on this Mac for the browser to come back from one sign-in
public protocol GatewayLoginReturning: Sendable {
    /// Whether it listens; `false` when another program has the port.
    /// - Parameter onReturn: gets the whole address the browser came back to,
    ///   at most once. It holds a one-time code: never log it or show it.
    func listen(at address: GatewayLoginReturn, state: String, onReturn: @escaping @Sendable (String) -> Void) async -> Bool

    /// Returns once the port is free again, also when it never listened
    func stop() async
}
