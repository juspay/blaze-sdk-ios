import AuthenticationServices
import UIKit

final class CustomTab: NSObject {

    private var session: ASWebAuthenticationSession?
    private var requestId: String?
    private var onResult: (([String: Any]) -> Void)?
    private weak var anchor: UIViewController?

    func launch(url: String, anchor: UIViewController, onResult: @escaping ([String: Any]) -> Void) {
        guard let components = URLComponents(string: url),
            components.scheme?.lowercased() == "https",
            let host = components.host, !host.isEmpty,
            let launchURL = components.url
        else {
            onResult(CustomTab.failed("invalid_url"))
            return
        }

        if session != nil {
            onResult(CustomTab.failed("tab_already_open"))
            return
        }

        let requestId = UUID().uuidString
        let session = ASWebAuthenticationSession(url: launchURL, callbackURLScheme: CustomTab.callbackScheme) {
            [weak self] callbackURL, error in
            DispatchQueue.main.async {
                self?.handle(callbackURL: callbackURL, error: error, requestId: requestId)
            }
        }
        if #available(iOS 13.0, *) {
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = true
        }

        self.session = session
        self.requestId = requestId
        self.onResult = onResult
        self.anchor = anchor
        if !session.start() {
            finish(CustomTab.failed("browser_unavailable"))
        }
    }

    func cancel() {
        let session = self.session
        clear()
        session?.cancel()
    }

    private func handle(callbackURL: URL?, error: Error?, requestId: String) {
        guard self.requestId == requestId else {
            return
        }
        if let error = error {
            let cancelled = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
            finish(cancelled ? ["status": "cancelled"] : CustomTab.failed("session_failed"))
            return
        }
        guard let url = callbackURL else {
            finish(CustomTab.failed("session_failed"))
            return
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        finish([
            "status": "returned",
            "path": components?.path ?? "",
            "query": components?.percentEncodedQuery ?? "",
        ])
    }

    private func finish(_ result: [String: Any]) {
        let callback = onResult
        clear()
        callback?(result)
    }

    private func clear() {
        session = nil
        requestId = nil
        onResult = nil
    }

    private static var callbackScheme: String {
        return (Bundle.main.bundleIdentifier ?? "blaze").lowercased() + ".blaze"
    }

    private static func failed(_ error: String) -> [String: Any] {
        return ["status": "failed", "error": error]
    }
}

@available(iOS 13.0, *)
extension CustomTab: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        return anchor?.view.window ?? keyWindow ?? ASPresentationAnchor()
    }
}
