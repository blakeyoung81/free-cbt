import Foundation
import RevenueCat
import StoreKit

/// Insight subscription state. Uses RevenueCat when `AppConfig.revenueCatAPIKey` is set,
/// otherwise falls back to StoreKit 2 directly (handy for local testing with the .storekit file).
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

    struct Plan: Identifiable {
        enum Backing {
            case revenueCat(Package)
            case storeKit(Product)
        }

        let id: String
        let price: String
        let isAnnual: Bool
        let backing: Backing

        var periodLabel: String { isAnnual ? "year" : "month" }

        /// Monthly equivalent for annual plans, e.g. "$4.99/mo".
        var monthlyEquivalent: String? {
            guard isAnnual else { return nil }
            switch backing {
            case .revenueCat(let package):
                return package.storeProduct.localizedPricePerMonth.map { "\($0)/mo" }
            case .storeKit(let product):
                let monthly = product.price / 12
                return monthly.formatted(product.priceFormatStyle) + "/mo"
            }
        }
    }

    let usesRevenueCat: Bool

    private(set) var plans: [Plan] = []
    private(set) var productLoadState: LoadState = .idle
    private(set) var hasLoadedEntitlements = false
    private(set) var isPurchasing = false

    private(set) var revenueCatEntitlementActive = false
    /// Signed App Store transaction for the active subscription. The edge function verifies it.
    private(set) var activeTransactionJWS: String?
    private(set) var renewalDate: Date?

    var isSubscribed: Bool { revenueCatEntitlementActive || activeTransactionJWS != nil }
    var revenueCatAppUserID: String? { usesRevenueCat ? Purchases.shared.appUserID : nil }

    /// Preferred plan to highlight: monthly (the advertised $9.99/month), else the first available.
    var primaryPlan: Plan? { plans.first { !$0.isAnnual } ?? plans.first }

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var customerInfoTask: Task<Void, Never>?

    init() {
        let key = AppConfig.revenueCatAPIKey.trimmingCharacters(in: .whitespaces)
        usesRevenueCat = !key.isEmpty

        if usesRevenueCat {
            Purchases.logLevel = .warn
            Purchases.configure(withAPIKey: key)
            customerInfoTask = Task { [weak self] in
                for await info in Purchases.shared.customerInfoStream {
                    self?.apply(info)
                    await self?.refreshTransactionJWS()
                }
            }
        }

        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update, self?.usesRevenueCat == false {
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

    // MARK: Products

    func loadProducts() async {
        guard productLoadState != .loading else { return }
        productLoadState = .loading
        do {
            if usesRevenueCat {
                let packages = try await Purchases.shared.offerings().current?.availablePackages ?? []
                plans = packages
                    .filter { $0.packageType == .monthly || $0.packageType == .annual }
                    .map {
                        Plan(id: $0.identifier, price: $0.storeProduct.localizedPriceString,
                             isAnnual: $0.packageType == .annual, backing: .revenueCat($0))
                    }
                    .sorted { !$0.isAnnual && $1.isAnnual }
            } else {
                let products = try await Product.products(for: AppConfig.insightProductIDs)
                plans = products
                    .map {
                        Plan(id: $0.id, price: $0.displayPrice,
                             isAnnual: $0.subscription?.subscriptionPeriod.unit == .year, backing: .storeKit($0))
                    }
                    .sorted { !$0.isAnnual && $1.isAnnual }
            }
            productLoadState = plans.isEmpty ? .failed : .loaded
        } catch {
            productLoadState = .failed
        }
    }

    // MARK: Entitlements

    func refreshEntitlements() async {
        if usesRevenueCat, let info = try? await Purchases.shared.customerInfo() {
            apply(info)
        }
        await refreshTransactionJWS()
        hasLoadedEntitlements = true
    }

    private func apply(_ info: CustomerInfo) {
        let entitlement = info.entitlements[AppConfig.insightEntitlementID]
        revenueCatEntitlementActive = entitlement?.isActive == true
        if let expiration = entitlement?.expirationDate {
            renewalDate = expiration
        }
    }

    private func refreshTransactionJWS() async {
        var jws: String?
        var expiry: Date?

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  AppConfig.insightProductIDs.contains(transaction.productID),
                  transaction.revocationDate == nil
            else { continue }

            if let expiration = transaction.expirationDate, expiration < .now { continue }
            jws = result.jwsRepresentation
            expiry = transaction.expirationDate
        }

        activeTransactionJWS = jws
        if let expiry { renewalDate = expiry }
    }

    // MARK: Purchasing

    func purchase(_ plan: Plan) async throws -> PurchaseOutcome {
        isPurchasing = true
        defer { isPurchasing = false }

        switch plan.backing {
        case .revenueCat(let package):
            do {
                let result = try await Purchases.shared.purchase(package: package)
                if result.userCancelled { return .cancelled }
                apply(result.customerInfo)
                await refreshTransactionJWS()
                return .success
            } catch let error as RevenueCat.ErrorCode where error == .paymentPendingError {
                return .pending
            }

        case .storeKit(let product):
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
    }

    func restore() async throws {
        if usesRevenueCat {
            apply(try await Purchases.shared.restorePurchases())
        } else {
            try await AppStore.sync()
        }
        await refreshEntitlements()
    }
}
