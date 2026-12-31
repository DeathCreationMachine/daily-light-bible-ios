import Foundation
import StoreKit

/// StoreKit 2 handling. Product IDs must match App Store Connect:
/// a subscription group with monthly + yearly, 3-day introductory free trial
/// configured on both products, plus a one-time consumable "Bless the
/// Developer" support tip that unlocks nothing (see PUBLISHING.md).
@MainActor
final class Monetization: ObservableObject {
    static let monthlyId = "com.abdulrahman.dailylightbible.pro.monthly"
    static let yearlyId = "com.abdulrahman.dailylightbible.pro.yearly"
    static let supportId = "com.abdulrahman.dailylightbible.support.blessing"

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published var thankYouMessage: String?

    private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    deinit { updatesTask?.cancel() }

    var monthly: Product? { products.first { $0.id == Self.monthlyId } }
    var yearly: Product? { products.first { $0.id == Self.yearlyId } }
    var supportProduct: Product? { products.first { $0.id == Self.supportId } }

    func loadProducts() async {
        do {
            products = try await Product.products(for: [Self.monthlyId, Self.yearlyId, Self.supportId])
                .sorted { $0.price < $1.price }
        } catch {
            // Prices fall back to the documented $5.99 / $39.99 display until
            // StoreKit returns live products (e.g. before ASC setup).
            products = []
        }
    }

    func refreshEntitlements() async {
        var entitled = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.monthlyId || transaction.productID == Self.yearlyId,
               transaction.revocationDate == nil {
                entitled = true
            }
        }
        isPro = entitled
    }

    func purchase(_ product: Product) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                }
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = L10n.current.t("Purchase could not be completed. Please try again.")
        }
    }

    /// One-time consumable tip. Grants no entitlement and never affects
    /// isPro; the transaction is finished so it can be given again.
    func purchaseSupport() async {
        guard let product = supportProduct else {
            errorMessage = L10n.current.t("Support is not available yet. Please try again later.")
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    thankYouMessage = L10n.current.t("God bless you. Thank you for supporting Daily Light Bible.")
                }
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = L10n.current.t("Purchase could not be completed. Please try again.")
        }
    }

    func restore() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await StoreKit.AppStore.sync()
            await refreshEntitlements()
            if !isPro {
                errorMessage = L10n.current.t("No active Pro subscription was found for this Apple ID.")
            }
        } catch {
            errorMessage = L10n.current.t("Restore could not be completed. Please try again.")
        }
    }
}
