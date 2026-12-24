// Phone app for your own Wizarr server (github.com/wizarrrr/wizarr).
// It shows the Wizarr site from the address you enter; the server itself runs elsewhere.
import UIKit
import WebKit

let bgColor = UIColor(red: 0.07, green: 0.09, blue: 0.16, alpha: 1)
let accentColor = UIColor(red: 0.96, green: 0.36, blue: 0.42, alpha: 1)

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { true }
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
    }
}

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        w.overrideUserInterfaceStyle = .dark
        w.tintColor = accentColor
        w.rootViewController = MainViewController()
        w.makeKeyAndVisible()
        window = w
    }
}

enum Server {
    static var url: URL? {
        get { UserDefaults.standard.string(forKey: "url").flatMap { URL(string: $0) } }
        set { UserDefaults.standard.set(newValue?.absoluteString, forKey: "url") }
    }

    /// Accepts "wizarr.example.com", "192.168.1.5:5690" or a full link.
    static func parse(_ text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t.contains(" ") { return nil }
        if !t.contains("://") {
            let host = t.split(whereSeparator: { $0 == "/" || $0 == ":" }).first.map { String($0).lowercased() } ?? ""
            let isIP = !host.isEmpty && host.allSatisfy { $0.isNumber || $0 == "." }
            let local = isIP || host.hasSuffix(".local") || !host.contains(".")
            t = (local ? "http://" : "https://") + t
        }
        while t.hasSuffix("/") { t.removeLast() }
        guard let u = URL(string: t), let s = u.scheme?.lowercased(), s == "http" || s == "https",
              let h = u.host, !h.isEmpty else { return nil }
        return u
    }
}

// MARK: - Address screen

class SetupViewController: UIViewController, UITextFieldDelegate {
    var message: String?
    var onSave: ((URL) -> Void)?
    private let field = UITextField()
    private let note = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bgColor

        let title = UILabel()
        title.text = "Your Wizarr server"
        title.font = .systemFont(ofSize: 28, weight: .bold)
        title.textColor = .white
        title.numberOfLines = 0

        note.text = message ?? "Type the address you use to open Wizarr in a browser."
        note.font = .systemFont(ofSize: 16)
        note.textColor = UIColor(white: 1, alpha: 0.8)
        note.numberOfLines = 0

        field.text = Server.url?.absoluteString
        field.attributedPlaceholder = NSAttributedString(string: "https://wizarr.example.com", attributes: [.foregroundColor: UIColor(white: 1, alpha: 0.4)])
        field.textColor = .white
        field.backgroundColor = UIColor(white: 1, alpha: 0.1)
        field.layer.cornerRadius = 12
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.clearButtonMode = .whileEditing
        field.keyboardType = .URL
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.returnKeyType = .go
        field.accessibilityLabel = "Wizarr address"
        field.delegate = self

        let button = UIButton(type: .system)
        button.setTitle("Connect", for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        button.setTitleColor(bgColor, for: .normal)
        button.backgroundColor = accentColor
        button.layer.cornerRadius = 12
        button.addTarget(self, action: #selector(save), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [title, note, field, button])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        let g = view.safeAreaLayoutGuide
        let wide = stack.widthAnchor.constraint(equalTo: g.widthAnchor, constant: -48)
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: g.topAnchor, constant: 48),
            stack.centerXAnchor.constraint(equalTo: g.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            wide,
            field.heightAnchor.constraint(equalToConstant: 52),
            button.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool { save(); return true }

    @objc private func save() {
        guard let u = Server.parse(field.text ?? "") else {
            note.text = "That address doesn't look right. Example: https://wizarr.example.com"
            return
        }
        field.resignFirstResponder()
        Server.url = u
        dismiss(animated: true) { [onSave] in onSave?(u) }
    }
}

// MARK: - Wizarr screen

class MainViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private var web: WKWebView!
    private var popup: UINavigationController?
    private let refresh = UIRefreshControl()
    private var started = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bgColor
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.websiteDataStore = .default()
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = true
        web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = bgColor
        web.allowsBackForwardNavigationGestures = true
        web.navigationDelegate = self
        web.uiDelegate = self
        refresh.addTarget(self, action: #selector(reload), for: .valueChanged)
        web.scrollView.refreshControl = refresh

        func item(_ icon: String, _ label: String, _ action: Selector) -> UIBarButtonItem {
            let b = UIBarButtonItem(image: UIImage(systemName: icon), style: .plain, target: self, action: action)
            b.accessibilityLabel = label
            return b
        }
        func gap() -> UIBarButtonItem { UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil) }
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        bar.items = [
            item("chevron.left", "Back", #selector(back)), gap(),
            item("house", "Home", #selector(goHome)), gap(),
            item("arrow.clockwise", "Reload", #selector(reload)), gap(),
            item("server.rack", "Server address", #selector(changeServer))
        ]

        web.translatesAutoresizingMaskIntoConstraints = false
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        view.addSubview(bar)
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: g.topAnchor),
            web.leadingAnchor.constraint(equalTo: g.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: g.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: bar.topAnchor),
            bar.leadingAnchor.constraint(equalTo: g.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: g.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: g.bottomAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if started { return }
        started = true
        if Server.url == nil { showSetup(nil) } else { goHome() }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    @objc private func back() { if web.canGoBack { web.goBack() } }
    @objc private func goHome() { if let u = Server.url { web.load(URLRequest(url: u)) } else { showSetup(nil) } }
    @objc private func reload() { if web.url == nil { goHome() } else { web.reload() } }
    @objc private func changeServer() { showSetup(nil) }

    private func showSetup(_ message: String?) {
        refresh.endRefreshing()
        if presentedViewController != nil { return }
        let s = SetupViewController()
        s.message = message
        s.isModalInPresentation = Server.url == nil
        s.onSave = { [weak self] u in self?.web.load(URLRequest(url: u)) }
        present(s, animated: true)
    }

    private func staysInApp(_ u: URL) -> Bool {
        guard let h = u.host?.lowercased() else { return false }
        if h == Server.url?.host?.lowercased() { return true }
        // Cloudflare Access login sits in front of some servers
        return h.hasSuffix(".cloudflareaccess.com")
    }

    // MARK: navigation

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = action.request.url else { return decisionHandler(.allow) }
        let scheme = (u.scheme ?? "").lowercased()
        let isWeb = scheme == "http" || scheme == "https"
        if scheme == "about" || scheme == "blob" || scheme == "data" { return decisionHandler(.allow) }
        if webView !== web && isWeb { return decisionHandler(.allow) }          // sign-in pop-up
        if action.targetFrame == nil && isWeb { return decisionHandler(.allow) } // handled in createWebViewWith
        if let f = action.targetFrame, !f.isMainFrame, isWeb { return decisionHandler(.allow) }
        if isWeb && staysInApp(u) { return decisionHandler(.allow) }
        UIApplication.shared.open(u)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        // 502-504 and 520-530: the tunnel or proxy answered, but Wizarr behind it didn't
        if webView === web, response.isForMainFrame, let r = response.response as? HTTPURLResponse,
           (502...504).contains(r.statusCode) || (520...530).contains(r.statusCode) {
            decisionHandler(.cancel)
            showSetup("The address works, but Wizarr isn't answering (error \(r.statusCode)). Make sure Wizarr is running on your server, then tap Connect.")
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { refresh.endRefreshing() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(webView, error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(webView, error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    private func failed(_ webView: WKWebView, _ error: Error) {
        refresh.endRefreshing()
        let e = error as NSError
        if webView !== web || e.domain == "WebKitErrorDomain" { return }
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        showSetup("Can't reach Wizarr. \(e.localizedDescription) Check the address and that Wizarr is running, then tap Connect.")
    }

    // MARK: new windows

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let u = action.request.url
        let host = u?.host?.lowercased() ?? ""
        let blank = u == nil || u?.absoluteString.isEmpty == true || u?.scheme == "about"
        // Plex sign-in needs a real pop-up so the page can tell when it's done
        if (blank || host == "plex.tv" || host.hasSuffix(".plex.tv")) && presentedViewController == nil {
            let child = WKWebView(frame: .zero, configuration: configuration)
            child.navigationDelegate = self
            child.uiDelegate = self
            let vc = UIViewController()
            vc.view = child
            vc.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(closePopup))
            let nav = UINavigationController(rootViewController: vc)
            popup = nav
            present(nav, animated: true)
            return child
        }
        if let u = u, !blank {
            if staysInApp(u) { web.load(action.request) } else { UIApplication.shared.open(u) }
        }
        return nil
    }

    func webViewDidClose(_ webView: WKWebView) { if webView !== web { closePopup() } }
    @objc private func closePopup() { popup?.dismiss(animated: true); popup = nil }

    // MARK: page dialogs

    private var top: UIViewController {
        var v: UIViewController = self
        while let p = v.presentedViewController, !p.isBeingDismissed { v = p }
        return v
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        top.present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        top.present(a, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { [weak a] _ in completionHandler(a?.textFields?.first?.text) })
        top.present(a, animated: true)
    }
}
