import Foundation
import Network

struct HTTPRequest {
    let method: String
    let path: String
    let body: Data
}

struct HTTPResponse {
    var status = 200
    var type = "application/json; charset=utf-8"
    var body = Data()

    var serialized: Data {
        let reasons = [200: "OK", 400: "Bad Request", 404: "Not Found",
                       500: "Internal Server Error", 503: "Service Unavailable"]
        var head = "HTTP/1.1 \(status) \(reasons[status] ?? "OK")\r\n"
        head += "Content-Type: \(type)\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Cache-Control: no-store\r\n"
        head += "Connection: close\r\n\r\n"
        var data = Data(head.utf8)
        data.append(body)
        return data
    }
}

/// Mini serveur HTTP sur le réseau local. Il envoie la page d'arbitrage aux téléphones
/// des joueurs et transmet leurs scores à l'appli. `start`, `stop` et le handler
/// sont utilisés sur le thread principal.
final class LocalServer {
    let port: UInt16
    var handler: ((HTTPRequest, @escaping (HTTPResponse) -> Void) -> Void)?

    private var listener: NWListener?
    private var isReady = false
    private var wanted = false
    private var lastError: String?
    private var waiting: [(String?) -> Void] = []
    private let queue = DispatchQueue(label: "flechettes.server")

    init(port: UInt16) {
        self.port = port
    }

    /// `done(nil)` quand le serveur écoute, sinon `done(message d'erreur)`.
    func start(_ done: @escaping (String?) -> Void) {
        wanted = true
        if listener != nil && isReady {
            done(nil)
            return
        }
        if listener != nil, let error = lastError {
            done(error)
            return
        }
        waiting.append(done)
        if listener == nil {
            launch()
        }
    }

    func stop() {
        wanted = false
        isReady = false
        listener?.cancel()
        listener = nil
        finish("Serveur arrêté.")
    }

    private func launch() {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            finish("Port invalide.")
            return
        }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let newListener: NWListener
        do {
            newListener = try NWListener(using: parameters, on: nwPort)
        } catch {
            finish("Impossible d’ouvrir le port \(port) : \(error.localizedDescription)")
            return
        }
        // L'annonce Bonjour déclenche la demande d'accès au réseau local d'iOS.
        newListener.service = NWListener.Service(name: "Fléchettes", type: "_http._tcp")
        newListener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        newListener.stateUpdateHandler = { [weak self, weak newListener] state in
            DispatchQueue.main.async {
                guard let self = self, let changed = newListener else { return }
                self.stateChanged(changed, state)
            }
        }
        listener = newListener
        isReady = false
        lastError = nil
        newListener.start(queue: queue)
    }

    private func stateChanged(_ changed: NWListener, _ state: NWListener.State) {
        guard changed === listener else { return }
        switch state {
        case .ready:
            isReady = true
            lastError = nil
            finish(nil)
        case .waiting(let error):
            isReady = false
            lastError = "Le réseau local n’est pas accessible (\(error.localizedDescription))."
            finish(lastError)
        case .failed(let error):
            isReady = false
            lastError = nil
            changed.cancel()
            listener = nil
            finish("Le serveur s’est arrêté (\(error.localizedDescription)).")
            if wanted {
                // Relance automatique, par exemple au retour au premier plan.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    guard let self = self, self.wanted, self.listener == nil else { return }
                    self.launch()
                }
            }
        default:
            break
        }
    }

    private func finish(_ error: String?) {
        let callbacks = waiting
        waiting.removeAll()
        callbacks.forEach { $0(error) }
    }

    // MARK: - Connexions (file `queue`)

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self = self else {
                connection.cancel()
                return
            }
            var received = buffer
            if let data = data {
                received.append(data)
            }
            switch LocalServer.parse(received) {
            case .complete(let request):
                DispatchQueue.main.async {
                    guard let handler = self.handler else {
                        self.send(HTTPResponse(status: 503), on: connection)
                        return
                    }
                    handler(request) { response in
                        self.send(response, on: connection)
                    }
                }
            case .invalid:
                self.send(HTTPResponse(status: 400), on: connection)
            case .incomplete:
                if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self.receive(on: connection, buffer: received)
                }
            }
        }
    }

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        connection.send(content: response.serialized, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - Lecture d'une requête HTTP

    private enum Parsed {
        case incomplete
        case invalid
        case complete(HTTPRequest)
    }

    private static func parse(_ data: Data) -> Parsed {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > 16_384 ? .invalid : .incomplete
        }
        guard let head = String(data: data.subdata(in: data.startIndex..<headerEnd.lowerBound), encoding: .utf8) else {
            return .invalid
        }
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines[0].split(separator: " ")
        guard requestLine.count >= 2 else { return .invalid }
        var length = 0
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1)
            if pair.count == 2,
               pair[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                length = Int(pair[1].trimmingCharacters(in: .whitespaces)) ?? 0
            }
        }
        guard length >= 0, length <= 1_000_000 else { return .invalid }
        let bodyStart = headerEnd.upperBound
        guard data.endIndex - bodyStart >= length else { return .incomplete }
        let body = data.subdata(in: bodyStart..<(bodyStart + length))
        return .complete(HTTPRequest(method: String(requestLine[0]), path: String(requestLine[1]), body: body))
    }
}
