import AppKit
import SwiftUI
import WebKit

enum DaymarkMotion: String {
    case daylight, celebration

    var still: NSImage? {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "png", subdirectory: "Animations") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}

struct DaymarkAnimation: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleID: Int?
    @State private var finishedID: Int?

    let motion: DaymarkMotion
    let playID: Int

    init(_ motion: DaymarkMotion, playID: Int = 0) {
        self.motion = motion
        self.playID = playID
    }

    var body: some View {
        let isPlaying = !reduceMotion && finishedID != playID
        let showsPlayer = isPlaying && visibleID == playID

        ZStack {
            if let still = motion.still {
                Image(nsImage: still)
                    .resizable()
                    .scaledToFit()
                    .opacity(showsPlayer ? 0 : 1)
            }

            if isPlaying {
                LottiePlayer(motion: motion) { event in
                    switch event {
                    case .ready: visibleID = playID
                    case .finished: finishedID = playID
                    }
                }
                .id(playID)
                .opacity(showsPlayer ? 1 : 0)
                .task(id: playID) {
                    do {
                        try await Task.sleep(for: .seconds(5))
                        finishedID = playID
                    } catch {}
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct LottiePlayer: NSViewRepresentable {
    enum Event: String {
        case ready, finished
    }

    let motion: DaymarkMotion
    let onEvent: (Event) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onEvent: onEvent)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(LocalAnimationFiles(), forURLScheme: LocalAnimationFiles.scheme)
        configuration.userContentController.add(context.coordinator, name: "daymarkMotion")

        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.underPageBackgroundColor = .clear
        if view.responds(to: NSSelectorFromString("setDrawsBackground:")) {
            view.setValue(false, forKey: "drawsBackground")
        }

        var location = URLComponents()
        location.scheme = LocalAnimationFiles.scheme
        location.host = "assets"
        location.path = "/player.html"
        location.queryItems = [URLQueryItem(name: "animation", value: motion.rawValue)]
        if let url = location.url {
            view.load(URLRequest(url: url))
        }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.onEvent = onEvent
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.navigationDelegate = nil
        view.configuration.userContentController.removeScriptMessageHandler(forName: "daymarkMotion")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var onEvent: (Event) -> Void

        init(onEvent: @escaping (Event) -> Void) {
            self.onEvent = onEvent
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame,
                  let value = message.body as? String,
                  let event = Event(rawValue: value) else { return }
            onEvent(event)
        }

        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            action.request.url?.scheme == LocalAnimationFiles.scheme ? .allow : .cancel
        }
    }
}

private final class LocalAnimationFiles: NSObject, WKURLSchemeHandler {
    static let scheme = "daymark-motion"

    private let mimeTypes = [
        "player.html": "text/html",
        "player.js": "text/javascript",
        "player.css": "text/css",
        "dotlottie.js": "text/javascript",
        "dotlottie-player.wasm": "application/wasm",
        "daylight.json": "application/json",
        "celebration.json": "application/json"
    ]

    func webView(_ view: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url,
              url.host == "assets",
              url.path == "/" + url.lastPathComponent,
              let mime = mimeTypes[url.lastPathComponent],
              let resource = Bundle.main.url(forResource: url.lastPathComponent, withExtension: nil, subdirectory: "Animations"),
              let data = try? Data(contentsOf: resource),
              let response = HTTPURLResponse(
                  url: url, statusCode: 200, httpVersion: nil,
                  headerFields: ["Content-Type": mime, "Access-Control-Allow-Origin": "*"]
              ) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ view: WKWebView, stop task: any WKURLSchemeTask) {}
}
