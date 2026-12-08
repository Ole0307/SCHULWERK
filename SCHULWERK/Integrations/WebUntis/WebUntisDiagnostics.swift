import Foundation

/// Interne Protokollierung des WebUntis-Ablaufs: Anmeldung, jeder einzelne
/// JSON-RPC-Aufruf und Abmeldung. Die Datei enthält niemals Passwörter und
/// niemals vollständige Sitzungs-IDs – nur deren Länge und Fehlercodes.
///
/// Abschalten mit `SCHULWERK_WEBUNTIS_LOG=0`. Während Unit-Tests wird nicht
/// geschrieben.
enum WebUntisDiagnostics {
    private static let queue = DispatchQueue(label: "de.schulwerk.webuntis.diagnose")
    private static let formatter = ISO8601DateFormatter()
    private static let maxBytes = 512 * 1024

    private static var isEnabled: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil { return false }
        return environment["SCHULWERK_WEBUNTIS_LOG"] != "0"
    }

    static var logFileURL: URL? {
        let base: URL?
        if let custom = ProcessInfo.processInfo.environment["SCHULWERK_DATA_DIR"], !custom.isEmpty {
            base = URL(fileURLWithPath: custom, isDirectory: true)
        } else {
            base = FileManager.default
                .urls(for: .applicationSupportDirectory, in: .userDomainMask)
                .first?
                .appendingPathComponent("SCHULWERK", isDirectory: true)
        }
        return base?.appendingPathComponent("webuntis-diagnose.log")
    }

    static func log(_ message: String) {
        guard isEnabled, let url = logFileURL else { return }
        // Synchron, damit auch die letzten Zeilen eines Laufs (logout) sicher
        // auf der Platte stehen, bevor die App oder ein Test endet.
        queue.sync {
            let line = "\(formatter.string(from: Date())) \(message)\n"
            guard let data = line.data(using: .utf8) else { return }
            let manager = FileManager.default
            try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let attributes = try? manager.attributesOfItem(atPath: url.path)
            let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
            if size > maxBytes || !manager.fileExists(atPath: url.path) {
                try? data.write(to: url, options: .atomic)
            } else if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        }
    }

    /// Sitzungs-IDs werden nur als Länge protokolliert.
    static func sessionLabel(_ sessionID: String?) -> String {
        guard let sessionID, !sessionID.isEmpty else { return "keine" }
        return "len=\(sessionID.count)"
    }

    /// Keine Parameterwerte: `authenticate` enthält das Passwort.
    static func parameterNames(_ params: [String: Any]) -> String {
        params.keys.sorted().joined(separator: ",")
    }

    /// Fasst eine JSON-RPC-Antwort ohne Inhalte zusammen.
    static func describeResponse(_ data: Data, method: String) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else {
            return "kein JSON (\(data.count) Bytes)"
        }
        if let error = root["error"] as? [String: Any] {
            let code = (error["code"] as? NSNumber)?.intValue ?? 0
            let message = (error["message"] as? String) ?? ""
            return "rpcError code=\(code) message=\"\(message)\""
        }
        guard let result = root["result"] else { return "kein result" }
        if result is NSNull { return "result=null" }
        if let list = result as? [Any] { return "result=list count=\(list.count)" }
        if let dictionary = result as? [String: Any] {
            if let code = dictionary["code"] as? NSNumber, code.intValue < 0 {
                let message = (dictionary["message"] as? String) ?? ""
                return "result.code=\(code.intValue) message=\"\(message)\""
            }
            let keys = dictionary.keys.sorted().joined(separator: ",")
            return "result=object keys=\(keys)"
        }
        return "result=\(type(of: result))"
    }
}

extension WebUntisError {
    /// Kurzname für das Diagnoseprotokoll – ohne vertrauliche Inhalte.
    var diagnosticName: String {
        switch self {
        case .invalidCredentials: return "invalidCredentials"
        case .permissionDenied: return "permissionDenied"
        case .sessionExpired: return "sessionExpired"
        case .unauthorized: return "unauthorized"
        case .notConfigured: return "notConfigured"
        case .missingPassword: return "missingPassword"
        case .invalidServer: return "invalidServer"
        case .unreachable: return "unreachable"
        case .timedOut: return "timedOut"
        case .offline: return "offline"
        case .tlsFailure: return "tlsFailure"
        case .http(let code): return "http(\(code))"
        case .rateLimited: return "rateLimited"
        case .invalidResponse: return "invalidResponse"
        case .server(let message): return "server(\(message.prefix(120)))"
        case .unsupported(let feature): return "unsupported(\(feature.prefix(80)))"
        }
    }
}
