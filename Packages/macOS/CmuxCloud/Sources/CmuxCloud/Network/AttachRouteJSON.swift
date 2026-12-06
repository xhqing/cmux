import CMUXMobileCore
import Foundation

/// JSON encodings of attach routes for the device registry (`/api/devices`).
///
/// Moved here from the former `CmuxMobileHost` package when the Phone feature
/// was removed (#160): `RemotesClient` still registers manual remotes with the
/// registry, so the route payload shape has to stay exactly as it was.
extension CmxAttachRoute {
    func mobileHostJSONObject(at now: Date) -> [String: Any] {
        var endpointPayload: [String: Any] = [:]
        switch endpoint {
        case let .hostPort(host, port):
            endpointPayload = [
                "type": "host_port",
                "host": host,
                "port": port,
            ]
        case let .peer(identity, pathHints):
            let currentPathHints = pathHints.filter { $0.isUsable(at: now) }
            let relayHint = currentPathHints.first {
                $0.kind == .relayIdentifier
            }?.value
            let directAddrs = currentPathHints
                .filter { $0.kind == .directAddress && $0.use == .primary }
                .map(\.value)
            let relayURL = currentPathHints.first {
                $0.kind == .relayURL
            }?.value
            endpointPayload = [
                "type": "peer",
                "id": identity.endpointID,
                "relay_hint": relayHint ?? NSNull(),
            ]
            if !directAddrs.isEmpty {
                endpointPayload["direct_addrs"] = directAddrs
            }
            if let relayURL {
                endpointPayload["relay_url"] = relayURL
            }
            if !currentPathHints.isEmpty {
                endpointPayload["path_hints"] = currentPathHints.map(\.mobileHostJSONObject)
            }
        case let .url(url):
            endpointPayload = [
                "type": "url",
                "url": url,
            ]
        }

        return [
            "id": id,
            "kind": kind.rawValue,
            "endpoint": endpointPayload,
            "priority": priority,
        ]
    }
}

private extension CmxIrohPathHint {
    var mobileHostJSONObject: [String: Any] {
        var payload: [String: Any] = [
            "kind": kind.rawValue,
            "value": value,
            "source": source.rawValue,
            "privacy_scope": privacyScope.rawValue,
        ]
        if let observedAt {
            payload["observed_at"] = observedAt.timeIntervalSinceReferenceDate
        }
        if let expiresAt {
            payload["expires_at"] = expiresAt.timeIntervalSinceReferenceDate
        }
        if let networkProfile {
            payload["network_profile"] = [
                "source": networkProfile.source.rawValue,
                "profile_id": networkProfile.profileID,
            ]
        }
        return payload
    }
}

extension Array where Element == CmxAttachRoute {
    func mobileHostJSONObjects(
        for disclosure: CmxAttachRouteDisclosure,
        at now: Date = Date()
    ) -> [[String: Any]] {
        compactMap { route in
            route.disclosed(for: disclosure, at: now)?.mobileHostJSONObject(at: now)
        }
    }
}
