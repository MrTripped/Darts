import SwiftUI
import WebKit
import AVFoundation
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Affiche l'appli (web/index.html, embarqué dans l'app) dans une WKWebView plein écran.
/// Tout fonctionne hors ligne : aucune ressource n'est chargée depuis Internet.
struct WebAppView: UIViewRepresentable {
    func makeCoordinator() -> Bridge {
        Bridge()
    }

    func makeUIView(context: Context) -> WKWebView {
        // L'écran reste allumé tant que l'appli est ouverte (matchs, serveur d'arbitrage).
        UIApplication.shared.isIdleTimerDisabled = true

        let bridge = context.coordinator
        let controller = WKUserContentController()
        let saved = Store.load() ?? "null"
        controller.addUserScript(WKUserScript(source: "window.__SAVED__ = \(saved);",
                                              injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true))
        controller.add(bridge, name: "native")

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        let background = UIColor(red: 18 / 255, green: 21 / 255, blue: 23 / 255, alpha: 1)
        webView.isOpaque = false
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsLinkPreview = false
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        bridge.webView = webView

        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Pont entre la page et iOS : sauvegarde, voix, presse-papiers, QR codes et serveur d'arbitrage.
@MainActor
final class Bridge: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    private let speaker = Speaker()
    private let server = LocalServer(port: 8501)

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let command = body["cmd"] as? String else { return }
        let requestID = body["rid"] as? Int

        switch command {
        case "save":
            if let data = body["data"] as? String {
                Store.save(data)
            }
        case "speak":
            if let text = body["text"] as? String {
                speaker.say(text)
            }
        case "copy":
            if let text = body["text"] as? String {
                UIPasteboard.general.string = text
            }
        case "qr":
            if let text = body["text"] as? String, let image = QRImage.dataURL(for: text) {
                reply(requestID, image)
            } else {
                reply(requestID, NSNull())
            }
        case "server":
            if (body["on"] as? Bool) == false {
                server.stop()
                let result: [String: Any] = ["ok": true]
                reply(requestID, result)
            } else {
                startServer(requestID)
            }
        default:
            break
        }
    }

    private func startServer(_ requestID: Int?) {
        server.handler = { [weak self] request, respond in
            self?.route(request, respond: respond)
        }
        server.start { [weak self] error in
            guard let self = self else { return }
            var result: [String: Any] = ["ok": error == nil, "port": Int(self.server.port)]
            if let error = error {
                result["err"] = error
            } else {
                result["ips"] = LocalIP.addresses().map { ["name": $0.name, "ip": $0.ip] }
            }
            self.reply(requestID, result)
        }
    }

    /// Requêtes des téléphones des joueurs : la page elle-même, ou l'API traitée par le JavaScript de l'appli.
    private func route(_ request: HTTPRequest, respond: @escaping (HTTPResponse) -> Void) {
        let path = request.path
        if request.method == "GET" && !path.hasPrefix("/api/") {
            // Fichiers de l'appli (page, configuration…) pris dans le dossier « web » embarqué.
            let clean = path.split(separator: "?").first.map(String.init) ?? "/"
            let name = clean == "/" ? "index.html" : String(clean.dropFirst())
            let types = ["html": "text/html; charset=utf-8", "js": "application/javascript; charset=utf-8",
                         "css": "text/css; charset=utf-8", "png": "image/png", "json": "application/json"]
            guard !name.isEmpty, !name.contains(".."), !name.contains("/"),
                  let folder = Bundle.main.url(forResource: "web", withExtension: nil),
                  let data = try? Data(contentsOf: folder.appendingPathComponent(name)) else {
                respond(HTTPResponse(status: 404, type: "text/plain; charset=utf-8", body: Data("Introuvable".utf8)))
                return
            }
            let ext = (name as NSString).pathExtension.lowercased()
            respond(HTTPResponse(status: 200, type: types[ext] ?? "application/octet-stream", body: data))
            return
        }
        guard path.hasPrefix("/api/"), let webView = webView else {
            respond(HTTPResponse(status: 404, type: "text/plain; charset=utf-8", body: Data("Introuvable".utf8)))
            return
        }
        let bodyText = String(data: request.body, encoding: .utf8) ?? ""
        webView.callAsyncJavaScript("return window.A ? A.api(m, p, b) : null;",
                                    arguments: ["m": request.method, "p": path, "b": bodyText],
                                    in: nil,
                                    in: .page) { result in
            if case .success(let value) = result, let text = value as? String {
                respond(HTTPResponse(status: 200, body: Data(text.utf8)))
            } else {
                respond(HTTPResponse(status: 503, body: Data(#"{"ok":false,"msg":"L’appli de l’organisateur n’est pas prête."}"#.utf8)))
            }
        }
    }

    private func reply(_ requestID: Int?, _ value: Any) {
        guard let requestID = requestID, let webView = webView else { return }
        webView.callAsyncJavaScript("if (window.__reply) { window.__reply(rid, value); }",
                                    arguments: ["rid": requestID, "value": value],
                                    in: nil,
                                    in: .page,
                                    completionHandler: nil)
    }
}

/// Annonce vocale des scores avec la voix française d'iOS, même téléphone en mode silencieux.
/// La musique éventuelle baisse pendant l'annonce puis reprend.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func say(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "fr-FR")
        synthesizer.speak(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard !synthesizer.isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Sauvegarde des joueurs, parties, tournois et stats dans un fichier de l'appli
/// (inclus dans les sauvegardes iCloud de l'iPhone).
enum Store {
    private static let queue = DispatchQueue(label: "flechettes.store")

    private static var fileURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("flechettes.json")
    }

    static func load() -> String? {
        guard let data = try? Data(contentsOf: fileURL),
              (try? JSONSerialization.jsonObject(with: data)) != nil else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ text: String) {
        let url = fileURL
        queue.async {
            try? Data(text.utf8).write(to: url, options: .atomic)
        }
    }
}

/// Génère un QR code (image PNG en data URL) avec Core Image.
enum QRImage {
    static func dataURL(for text: String) -> String? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let image = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = CIContext().createCGImage(image, from: image.extent),
              let png = UIImage(cgImage: cgImage).pngData() else { return nil }
        return "data:image/png;base64," + png.base64EncodedString()
    }
}

/// Adresses IPv4 du téléphone : Wi-Fi (en0) et partage de connexion (bridge100).
enum LocalIP {
    struct Address {
        let name: String
        let ip: String
    }

    static func addresses() -> [Address] {
        var result: [Address] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return result }
        defer { freeifaddrs(list) }

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            guard let address = interface.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(bitPattern: interface.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            let name = String(cString: interface.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("bridge") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len),
                              &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = host.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
            guard !ip.hasPrefix("169.254.") else { continue }
            result.append(Address(name: name, ip: ip))
        }
        return result.sorted { $0.name.hasPrefix("en") && !$1.name.hasPrefix("en") }
    }
}
