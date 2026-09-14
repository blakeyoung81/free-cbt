import Foundation
import StoreKit

@Observable
@MainActor
final class StoreManager {
    enum LoadState: Equatable {
        case idle, loading, loaded, failed
    }

    enum PurchaseOutcome {
        case success, pending, cancelled
    }

    enum StoreError: LocalizedError {
        case productUnavailable, failedVerification

        var errorDescription: String? {
            switch self {
            case .productUnavailable: "The subscription isn't available right now. Please try again in a moment."
            case .failedVerification: "The App Store couldn't verify this purchase."
            }
        }
    }

    private(set) var product: Product?
    private(set) var productLoadState: LoadState = .idle
    private(set) var hasLoadedEntitlements = false
    private(set) var isPurchasing = false

    /// Signed App Store transaction for the active subscription. The edge function verifies it.
    private(set) var activeTransactionJWS: String?
    private(set) var renewalDate: Date?

    var isSubscribed: Bool { activeTransactionJWS != nil }

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
        Task {
            await refreshEntitlements()
            await loadProducts()
        }
    }

    func loadProducts() async {
        guard productLoadState != .loading else { return }
        productLoadState = .loading
        do {
            product = try await Product.products(for: [AppConfig.insightProductID]).first
            productLoadState = product == nil ? .failed : .loaded
        } catch {
            productLoadState = .failed
        }
    }

    func refreshEntitlements() async {
        var jws: String?
        var expiry: Date?

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == AppConfig.insightProductID,
                  transaction.revocationDate == nil
            else { continue }

            if let expiration = transaction.expirationDate, expiration < .now { continue }
            jws = result.jwsRepresentation
            expiry = transaction.expirationDate
        }

        activeTransactionJWS = jws
        renewalDate = expiry
        hasLoadedEntitlements = true
    }

    func purchase() async throws -> PurchaseOutcome {
        guard let product else { throw StoreError.productUnavailable }
        isPurchasing = true
        defer { isPurchasing = false }

        switch try await product.purchase() {
        case .success(let verification):
            guard case .verified(let transaction) = verification else {
                throw StoreError.failedVerification
            }
            await transaction.finish()
            await refreshEntitlements()
            return .success
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    func restore() async throws {
        try await AppStore.sync()
        await refreshEntitlements()
    }
}
