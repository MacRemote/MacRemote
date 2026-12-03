import MacRemoteKit
import Network
import Observation

/// Finds Macs that advertise the MacRemote service, on the same network or peer to peer.
@MainActor @Observable final class MacBrowser {
    private(set) var macs: [NWEndpoint] = []
    private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: RemoteService.bonjourType, domain: nil), using: parameters)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let endpoints = results.map(\.endpoint)
            onMain { self?.macs = endpoints }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }

    /// The name to show for a Mac.
    static func displayName(of endpoint: NWEndpoint) -> String {
        if case .service(let name, _, _, _) = endpoint { name } else { "\(endpoint)" }
    }
}
