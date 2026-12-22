import SwiftUI
import WebKit

struct BrowserScreen: View {
    static let privacyURL = URL(string: "https://elevatorchaos-routepuzzle.top")!
    enum Mode {
        case policy
        case automatic(URL)

        var url: URL {
            switch self {
            case .policy: return BrowserScreen.privacyURL
            case .automatic(let url): return url
            }
        }
    }

    let mode: Mode
    let exit: () -> Void
    @EnvironmentObject private var orientation: BrowserOrientation
    @State private var status = BrowserStatus.loading
    @State private var attempt = 0

    var body: some View {
        ZStack {
            BrowserFrame(url: mode.url, status: $status)
                .id(attempt)
                .ignoresSafeArea(.container)
            if status == .loading {
                ProgressView().padding().background(.regularMaterial, in: Capsule())
            } else if status == .failed {
                Palette.paper.ignoresSafeArea()
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark").font(.largeTitle)
                    Text("Unable to open this page").font(.headline)
                    Button("Retry") {
                        status = .loading
                        attempt += 1
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .foregroundStyle(.white)
                    Button(action: exit) {
                        Text("Open game").frame(minHeight: 44).contentShape(Rectangle())
                    }
                }
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .padding()
            }
        }
        .overlay(alignment: .topTrailing) {
            if case .policy = mode {
                Button("Close", action: exit)
                    .font(.headline)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.horizontal, 8)
                    .padding(.top, 4)
                    .accessibilityIdentifier("closePolicy")
            }
        }
        .tint(Palette.blue)
        .statusBarHidden(true)
        .onAppear { orientation.setBrowserVisible(true) }
        .onDisappear { orientation.setBrowserVisible(false) }
        .preferredColorScheme(.light)
    }
}

private enum BrowserStatus { case loading, ready, failed }

private struct BrowserFrame: UIViewRepresentable {
    let url: URL
    @Binding var status: BrowserStatus

    func makeCoordinator() -> Coordinator { Coordinator(status: $status) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = ContentSession.shared.dataStore
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        web.allowsBackForwardNavigationGestures = true
        web.accessibilityIdentifier = url == BrowserScreen.privacyURL ? url.absoluteString : "entryBrowser"
        let coordinator = context.coordinator
        coordinator.initialLoad = Task { @MainActor in
            await ContentSession.shared.prepare()
            guard !Task.isCancelled else { return }
            let request = URLRequest(url: url, timeoutInterval: RequestPolicy.timeout)
            if web.load(RequestPolicy.fresh(request)) == nil {
                coordinator.status = .failed
            }
        }
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.initialLoad?.cancel()
        web.navigationDelegate = nil
        web.uiDelegate = nil
        web.stopLoading()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        @Binding var status: BrowserStatus
        var initialLoad: Task<Void, Never>?
        private var receivedPageResponse = false
        private var hasDisplayedPage = false
        init(status: Binding<BrowserStatus>) { _status = status }

        func webView(_ web: WKWebView, decidePolicyFor response: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            guard !hasDisplayedPage, response.isForMainFrame else {
                decisionHandler(.allow)
                return
            }
            guard response.canShowMIMEType, let http = response.response as? HTTPURLResponse,
                  http.statusCode < 400, http.statusCode != 204, http.statusCode != 205 else {
                status = .failed
                decisionHandler(.cancel)
                return
            }
            receivedPageResponse = true
            decisionHandler(.allow)
        }

        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
            // WebKit can finish an empty document without a response for a blocked URL.
            guard receivedPageResponse else { status = .failed; return }
            hasDisplayedPage = true
            status = .ready
        }

        func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        private func handle(_ error: Error) {
            let failure = error as NSError
            if !hasDisplayedPage && !(failure.domain == NSURLErrorDomain && failure.code == NSURLErrorCancelled) {
                status = .failed
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { status = .failed }

        func webView(_ web: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil { web.load(navigationAction.request) }
            return nil
        }
    }
}
