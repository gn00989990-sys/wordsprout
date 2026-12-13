import UIKit
import WebKit
import StoreKit

/// Loads the bundled WordSprout web app (WordSprout/www/index.html)
/// in a full-screen WKWebView. All app state (stars, progress, garden)
/// is stored in the web page's localStorage, so it persists on device.
///
/// In-app purchases use StoreKit 2 natively. The web page asks native
/// code to buy / restore / load via:
///   window.webkit.messageHandlers.iap.postMessage({action: "buy", productId: "..."})
///   window.webkit.messageHandlers.iap.postMessage({action: "restore"})
///   window.webkit.messageHandlers.iap.postMessage({action: "load"})
/// Native code replies by calling window.__iapResult({...}) in the page.
/// Unlock flags in the page are only set from verified StoreKit
/// entitlements, never directly by tapping a button.
class ViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
    private var webView: WKWebView!

    static let unlockProductID = "com.wordsprout.bwapp.unlockall"
    static let boostProductID = "com.wordsprout.bwapp.gardenboost"
    private let productIDs = [ViewController.unlockProductID, ViewController.boostProductID]
    private var products: [String: Product] = [:]
    private var updatesTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 1.0, green: 0.976, blue: 0.839, alpha: 1.0)

        let config = WKWebViewConfiguration()
        // Auto Play must be able to start audio without an extra tap.
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = false
        // Read-aloud uses bundled pre-recorded mp3 files in www/assets/audio/.
        config.preferences.javaScriptEnabled = true
        config.userContentController.add(self, name: "iap")

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.scrollView.bounces = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)
        ])

        // Listen for transactions that arrive outside a purchase call
        // (e.g. Ask to Buy approval, purchases on another device).
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.sendEntitlements(status: "entitlements")
            }
        }

        guard let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www")
            ?? Bundle.main.url(forResource: "index", withExtension: "html") else {
            return
        }
        // Allow the page to read its own folder (fonts, assets) if any are added later.
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    deinit {
        updatesTask?.cancel()
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Page is ready: load products/prices and sync entitlements so
        // reinstalls and previous purchases keep their unlocks.
        Task { await self.loadProductsAndEntitlements() }
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "iap",
              let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }

        switch action {
        case "load":
            Task { await self.loadProductsAndEntitlements() }
        case "buy":
            guard let productID = body["productId"] as? String,
                  productIDs.contains(productID) else {
                sendResult(["status": "failed", "message": "This item is not available."])
                return
            }
            Task { await self.buy(productID: productID) }
        case "restore":
            Task { await self.restore() }
        default:
            break
        }
    }

    // MARK: - StoreKit

    private func loadProductsAndEntitlements() async {
        var prices: [String: String] = [:]
        do {
            let loaded = try await Product.products(for: productIDs)
            for product in loaded {
                products[product.id] = product
                prices[product.id] = product.displayPrice
            }
        } catch {
            // Prices keep their fallback labels in the page; entitlements
            // below are still checked from the local transaction history.
        }
        let entitlements = await currentEntitlements()
        sendResult([
            "status": "loaded",
            "prices": prices,
            "entitlements": entitlements,
            "authoritative": true
        ])
    }

    private func buy(productID: String) async {
        if products[productID] == nil {
            await loadProductsAndEntitlements()
        }
        guard let product = products[productID] else {
            sendResult(["status": "failed",
                        "productId": productID,
                        "message": "This item could not be loaded from the App Store. Please check your connection and try again."])
            return
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    let entitlements = await currentEntitlements()
                    sendResult([
                        "status": "success",
                        "productId": productID,
                        "entitlements": entitlements,
                        "authoritative": true
                    ])
                case .unverified:
                    sendResult(["status": "failed",
                                "productId": productID,
                                "message": "The purchase could not be verified. Please try Restore Purchases."])
                }
            case .userCancelled:
                sendResult(["status": "cancelled", "productId": productID])
            case .pending:
                sendResult(["status": "pending",
                            "productId": productID,
                            "message": "Your purchase is pending approval. It will unlock once it is approved."])
            @unknown default:
                sendResult(["status": "failed",
                            "productId": productID,
                            "message": "The purchase did not complete. Please try again."])
            }
        } catch {
            sendResult(["status": "failed",
                        "productId": productID,
                        "message": "The purchase did not complete. Please try again."])
        }
    }

    private func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            sendResult(["status": "failed",
                        "message": "Restore did not complete. Please try again."])
            return
        }
        let entitlements = await currentEntitlements()
        sendResult([
            "status": "restored",
            "entitlements": entitlements,
            "authoritative": true
        ])
    }

    /// Verified, non-revoked entitlements for the two unlock products.
    private func currentEntitlements() async -> [String: Bool] {
        var entitlements: [String: Bool] = [
            ViewController.unlockProductID: false,
            ViewController.boostProductID: false
        ]
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.revocationDate == nil,
               entitlements[transaction.productID] != nil {
                entitlements[transaction.productID] = true
            }
        }
        return entitlements
    }

    private func sendEntitlements(status: String) async {
        let entitlements = await currentEntitlements()
        sendResult([
            "status": status,
            "entitlements": entitlements,
            "authoritative": true
        ])
    }

    // MARK: - Native -> JS

    private func sendResult(_ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript("window.__iapResult && window.__iapResult(\(json));",
                                             completionHandler: nil)
        }
    }
}
