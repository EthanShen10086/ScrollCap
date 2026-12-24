import Foundation

/// Client-side payment configuration.
///
/// StoreKit 2 App Store purchases are handled by `StoreManager` and talk to Apple
/// directly. They do **not** use this type. Product IDs live in
/// `StoreManager.productIDs` and the StoreKit Testing file `Products.storekit`.
///
/// Backend-mediated methods (Stripe Checkout, Apple Pay token processing,
/// WeChat Pay, Alipay, PayPal) call `serverBaseURL`. The app never stores Stripe
/// secret keys, webhook secrets, merchant private keys, or other live payment
/// credentials — those belong only on the payment backend.
///
/// Resolution order:
/// 1. Info.plist `PaymentServerURL` when it is a valid HTTPS URL without userinfo
/// 2. DEBUG fallback: `https://localhost:8443`
/// 3. Release fallback: `https://api.scrollcap.app`
///
/// The fallback hosts are public API origins, not secrets. Override them per
/// build by setting `PaymentServerURL` in Info.plist.
final class PaymentConfig: Sendable {
    static let shared = PaymentConfig()

    /// Public HTTPS origin for backend payment APIs. Not a secret.
    let serverBaseURL: URL

    private init() {
        if let urlString = Bundle.main.object(forInfoDictionaryKey: "PaymentServerURL") as? String,
           let url = Self.httpsURL(from: urlString) {
            self.serverBaseURL = url
        } else {
            self.serverBaseURL = Self.defaultServerBaseURL
        }
    }

    private static var defaultServerBaseURL: URL {
        #if DEBUG
        Self.requireHTTPSURL("https://localhost:8443")
        #else
        Self.requireHTTPSURL("https://api.scrollcap.app")
        #endif
    }

    /// Accepts only absolute HTTPS URLs with a host and no embedded credentials.
    static func httpsURL(from string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty,
              url.user == nil,
              url.password == nil
        else {
            return nil
        }
        return url
    }

    private static func requireHTTPSURL(_ string: String) -> URL {
        guard let url = httpsURL(from: string) else {
            preconditionFailure("Invalid default payment server URL")
        }
        return url
    }
}

struct PaymentServerResponse: Codable {
    let transactionId: String
    let status: String
}

enum PaymentResult {
    case success(transactionId: String)
    case cancelled
    case failed(Error)

    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }

    var transactionId: String? {
        if case let .success(id) = self { return id }
        return nil
    }
}

extension PaymentResult: @unchecked Sendable {}
