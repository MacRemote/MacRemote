import MacRemoteKit
import Network
import Observation

/// A Mac near the iPhone, from its Bonjour services.
struct NearbyMac: Identifiable, Equatable {
    /// The Mac's ID, from the TXT record.
    let id: String
    let name: String
    /// The session service. Every running Mac advertises it.
    var sessionEndpoint: NWEndpoint?
    /// The pairing service. It is present only while the Mac's pairing window is open.
    var pairingEndpoint: NWEndpoint?
}

/// Finds Macs that advertise the MacRemote services, on the same network or peer to peer.
/// It matches the session and pairing services of one Mac by the Mac ID in their TXT records.
@MainActor @Observable final class MacBrowser {
    private(set) var macs: [NearbyMac] = []
    /// Called after `macs` changes.
    @ObservationIgnored var onChange: (() -> Void)?

    private var sessionResults: [String: (name: String, endpoint: NWEndpoint)] = [:]
    private var pairingResults: [String: (name: String, endpoint: NWEndpoint)] = [:]
    private var browsers: [NWBrowser] = []
    private var browsesPeerToPeer = true

    var isRunning: Bool { !browsers.isEmpty }

    /// Starts the browse. A running browse with a different peer-to-peer value starts again.
    func start(peerToPeer: Bool) {
        if !browsers.isEmpty, browsesPeerToPeer != peerToPeer { stop() }
        guard browsers.isEmpty else { return }
        browsesPeerToPeer = peerToPeer
        browsers = [
            makeBrowser(type: RemoteService.bonjourType, peerToPeer: peerToPeer) { [weak self] in
                self?.sessionResults = $0
            },
            makeBrowser(type: RemoteService.pairingBonjourType, peerToPeer: peerToPeer) { [weak self] in
                self?.pairingResults = $0
            },
        ]
    }

    func stop() {
        for browser in browsers { browser.cancel() }
        browsers = []
    }

    func mac(id: String) -> NearbyMac? {
        macs.first { $0.id == id }
    }

    private func makeBrowser(
        type: String, peerToPeer: Bool,
        update: @escaping @MainActor ([String: (name: String, endpoint: NWEndpoint)]) -> Void
    ) -> NWBrowser {
        let parameters = NWParameters()
        parameters.includePeerToPeer = peerToPeer
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: parameters)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            var found: [String: (name: String, endpoint: NWEndpoint)] = [:]
            for result in results {
                guard case .bonjour(let txt) = result.metadata, let id = txt[RemoteService.macIDKey],
                    case .service(let name, _, _, _) = result.endpoint
                else { continue }
                found[id] = (name, result.endpoint)
            }
            onMain {
                update(found)
                self?.merge()
            }
        }
        browser.start(queue: .main)
        return browser
    }

    private func merge() {
        let ids = Set(sessionResults.keys).union(pairingResults.keys)
        macs = ids.map { id in
            NearbyMac(
                id: id, name: sessionResults[id]?.name ?? pairingResults[id]?.name ?? "Mac",
                sessionEndpoint: sessionResults[id]?.endpoint, pairingEndpoint: pairingResults[id]?.endpoint)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        onChange?()
    }
}
