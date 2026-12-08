import BetterGuestsUI
import SwiftUI
import WebKit

struct SitePage: Identifiable, Hashable {
    let path: String
    let title: String

    var id: String { path }

    var url: URL? { URL(string: SiteAddress.base + path) }

    static let help = SitePage(path: "/help", title: "Help")
    static let trust = SitePage(path: "/trust", title: "Trust and safety")
    static let privacy = SitePage(path: "/privacy", title: "Privacy")
    static let terms = SitePage(path: "/terms", title: "Terms")
    static let cookies = SitePage(path: "/cookies", title: "Cookies")
    static let taskPolicy = SitePage(path: "/task-policy", title: "Task policy")
    static let copyright = SitePage(path: "/dmca", title: "Copyright")
    static let accessibility = SitePage(path: "/accessibility", title: "Accessibility")
    static let identity = SitePage(path: "/identity-verification", title: "Identity verification")
    static let emailPreferences = SitePage(path: "/email-preferences", title: "Email preferences")

    static let legal = [
        privacy, terms, cookies, taskPolicy, copyright, accessibility, identity, emailPreferences,
    ]

    static let information = [help, trust] + legal
}

enum SupportContact {
    static let email = "support@better-guests.com"

    static func url(code: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [URLQueryItem(name: "subject", value: "Booking \(code)")]
        return components.url
    }
}

enum SiteAddress {
    private static let production = "https://better-guests.com"

    static var base: String {
        LaunchOptions.string("site") ?? production
    }
}

struct SitePageView: View {
    let page: SitePage

    @State private var phase = WebPhase.loading
    @State private var attempt = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                BGCloseButton { dismiss() }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 8)
            if let url = page.url, phase == .loading || phase == .ready {
                SiteWebView(url: url, phase: $phase)
                    .id(attempt)
                    .overlay {
                        if phase == .loading {
                            VStack(alignment: .leading, spacing: 14) {
                                BGSkeleton(width: 220, height: 28)
                                ForEach(0..<5, id: \.self) { _ in BGSkeleton(height: 14) }
                                Spacer()
                            }
                            .padding(16)
                            .background(BGColor.ground)
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
            } else {
                Spacer()
                EmptyPanel(
                    image: "camp-lantern.webp",
                    title: phase == .closed ? "\(page.title) is not public yet" : "This page didn’t load",
                    message: phase == .closed ? nil : "Check your connection.",
                    actionLabel: "Try again"
                ) {
                    phase = .loading
                    attempt += 1
                }
                Spacer()
            }
        }
        .background(BGColor.ground)
        .accessibilityAction(.escape) { dismiss() }
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
    }
}

enum WebPhase {
    case loading, ready, failed, closed
}

private struct SiteWebView: UIViewRepresentable {
    let url: URL
    @Binding var phase: WebPhase

    private static let hideSiteChrome = """
    const style = document.createElement('style');
    style.textContent = '.site-bar, .dock, .foot, footer.footer, [aria-label="Cookie choices"] { display: none !important; }';
    document.documentElement.appendChild(style);
    """

    func makeCoordinator() -> Coordinator {
        Coordinator(phase: $phase, host: url.host())
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.hideSiteChrome, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private static let gatePaths = ["/early-access", "/waitlist"]

        private let phase: Binding<WebPhase>
        private let host: String?

        init(phase: Binding<WebPhase>, host: String?) {
            self.phase = phase
            self.host = host
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor action: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard action.navigationType == .linkActivated, let target = action.request.url,
                  !staysInSheet(target) else {
                decisionHandler(.allow)
                return
            }
            UIApplication.shared.open(target)
            decisionHandler(.cancel)
        }

        private func staysInSheet(_ target: URL) -> Bool {
            target.host() == host && SitePage.information.contains { $0.path == target.path() }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor response: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            let status = (response.response as? HTTPURLResponse)?.statusCode ?? 200
            guard response.isForMainFrame, status >= 400 else {
                decisionHandler(.allow)
                return
            }
            phase.wrappedValue = .failed
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let gated = Self.gatePaths.contains(webView.url?.path() ?? "")
            phase.wrappedValue = gated ? .closed : .ready
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            fail(with: error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            fail(with: error)
        }

        private func fail(with error: Error) {
            guard (error as NSError).code != NSURLErrorCancelled, phase.wrappedValue == .loading else { return }
            phase.wrappedValue = .failed
        }
    }
}
