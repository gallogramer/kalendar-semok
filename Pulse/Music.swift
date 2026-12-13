import SwiftUI
import WebKit
import AVFoundation
import Combine

struct Track: Equatable {
    var title = ""
    var artist = ""
    var time = ""
    var playing = false
    var ready = false
    var progress = 0.0
    var cover: URL?
}

@MainActor
final class Music: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let site: WKWebView
    @Published var popup: WKWebView?
    @Published var browser = false
    @Published var player = false
    @Published var track = Track()
    @Published var error: String?
    @Published var host = "music.yandex.ru"
    @Published var loading = false
    @Published var original = false
    @Published var term = ""
    @Published var search = false
    @Published var pageName = "Яндекс Музыка"
    private var pending: String?
    private var busy = false
    static let home = URL(string: "https://music.yandex.ru/")!
    static let bridge = (try? String(contentsOf: Bundle.main.url(forResource: "Bridge", withExtension: "txt")!, encoding: .utf8)) ?? ""
    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.preferredContentMode = .desktop
        site = WKWebView(frame: .zero, configuration: config)
        super.init()
        site.navigationDelegate = self
        site.uiDelegate = self
        site.allowsBackForwardNavigationGestures = true
        site.scrollView.contentInsetAdjustmentBehavior = .never
        site.underPageBackgroundColor = .black
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    }
    var active: WKWebView { popup ?? site }
    func trusted(_ url: URL?) -> Bool {
        guard let url, let domain = url.host?.lowercased(), url.scheme == "https" else { return false }
        return ["yandex.ru","yandex.com","ya.ru","yandex.net","yandex.kz","yandex.by","yandex.uz","kinopoisk.ru"].contains { domain == $0 || domain.hasSuffix("." + $0) }
    }
    func run(_ action: String, result: @escaping (Any?) -> Void) {
        guard site.url?.host == "music.yandex.ru", popup == nil else { result(nil); return }
        site.callAsyncJavaScript(Self.bridge, arguments: ["action":action,"themed":!original], in: nil, in: .defaultClient) { response in
            result(try? response.get())
        }
    }
    func refresh() {
        guard !busy, !site.isLoading, popup == nil else { return }
        busy = true
        run("state") { [weak self] response in
            guard let self else { return }
            self.busy = false
            guard let d = response as? [String:Any] else { return }
            var current = Track()
            current.title = d["title"] as? String ?? ""
            current.artist = d["artist"] as? String ?? ""
            current.time = d["time"] as? String ?? ""
            current.playing = d["playing"] as? Bool ?? false
            current.ready = d["ready"] as? Bool ?? false
            current.progress = min(1, max(0, d["progress"] as? Double ?? 0))
            if let s = d["cover"] as? String, let u = URL(string:s), u.scheme == "https",
               let host = u.host, ["avatars.yandex.net","avatars.mds.yandex.net"].contains(host) { current.cover = u }
            if current != self.track { self.track = current }
        }
    }
    func open(_ action: String) {
        browser = true
        search = false
        player = false
        guard popup == nil else { return }
        error = nil
        pageName = ["wave":"Моя волна","library":"Коллекция","search":"Поиск","books":"Книги и подкасты","profile":"Яндекс ID"][action] ?? "Яндекс Музыка"
        if action == "site" {
            if site.url == nil { site.load(URLRequest(url: Self.home)) }
            return
        }
        if site.url == nil || site.isLoading {
            pending = action
            if site.url == nil { site.load(URLRequest(url: Self.home)) }
            return
        }
        guard site.url?.host == "music.yandex.ru" else { return }
        if action == "query" {
            var u = URLComponents(string:"https://music.yandex.ru/search")!
            u.queryItems = [URLQueryItem(name:"text",value:term)]
            pageName = "Поиск"
            if let url = u.url { site.load(URLRequest(url:url)) }
            return
        }
        run(action) { [weak self] result in
            guard let self, result as? Bool != true else { return }
            let paths = ["search":"search","wave":"","books":"non-music","library":"collection"]
            if let path = paths[action] { self.site.load(URLRequest(url:Self.home.appendingPathComponent(path))) }
            else if action == "profile" { self.site.load(URLRequest(url:Self.home)) }
        }
    }
    func command(_ action:String) {
        run(action) { [weak self] result in
            if result as? Bool != true { self?.open("site") }
            else { self?.refresh() }
        }
    }
    func closePopup() {
        popup = nil
        host = site.url?.host ?? "music.yandex.ru"
        error = nil
        loading = site.isLoading
        refresh()
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        if navigationAction.targetFrame?.isMainFrame == false || trusted(url) || url?.absoluteString == "about:blank" {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if navigationAction.navigationType == .linkActivated, let url, url.scheme == "https" { UIApplication.shared.open(url) }
        }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard popup == nil else { return nil }
        let w = WKWebView(frame: .zero, configuration: configuration)
        w.navigationDelegate = self
        w.uiDelegate = self
        popup = w
        browser = true
        return w
    }
    func webViewDidClose(_ webView: WKWebView) {
        if webView === popup { closePopup() }
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if webView === active { loading = true; error = nil; host = webView.url?.host ?? "" }
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if webView === active { host = webView.url?.host ?? "" }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === active { loading = false; host = webView.url?.host ?? "" }
        if webView === site {
            refresh()
            if let action = pending {
                pending = nil
                if browser { open(action) }
            }
        }
    }
    func failed(_ reason: Error) {
        let e = reason as NSError
        if e.code == NSURLErrorCancelled || (e.domain == "WebKitErrorDomain" && e.code == 102) { return }
        loading = false
        pending = nil
        error = reason.localizedDescription
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { track = Track(); webView.reload() }
}

struct WebSurface: UIViewRepresentable {
    let view: WKWebView
    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
