//
//  Store.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 18.06.26.
//


import StoreKit
import Combine

@MainActor
final class Store: ObservableObject {
    // Diese ID muss exakt mit der im App Store Connect angelegten Produkt-ID übereinstimmen
    private let proID = "lemmidevpixelcraft.freizeitpass.pro"

    @Published var product: Product?
    @Published var proPriceText = "—"

    func loadProducts() async {
        do {
            let products = try await Product.products(for: [proID])
            product = products.first
            proPriceText = product?.displayPrice ?? "—"
        } catch {
            print("Produkte laden fehlgeschlagen: \(error)")
        }
    }

    func purchasePro(settings: AppSettings) async {
        guard let product else { return }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    settings.isPro = true
                }
            case .userCancelled, .pending: break
            @unknown default: break
            }
        } catch {
            print("Kauf fehlgeschlagen: \(error)")
        }
    }

    func restore(settings: AppSettings) async {
        await refreshEntitlements(settings: settings)
    }

    /// Gleicht den Pro-Status mit den echten StoreKit-Ansprüchen ab.
    /// Setzt isPro = true NUR, wenn ein gültiger Pro-Kauf existiert – sonst false.
    /// So verschwindet ein alter (Test-)Kauf zuverlässig, wenn er nicht mehr gilt.
    func refreshEntitlements(settings: AppSettings) async {
        var owns = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == proID,
               transaction.revocationDate == nil {
                owns = true
            }
        }
        if settings.isPro != owns { settings.isPro = owns }
    }

    /// Auf StoreKit-Änderungen hören (Käufe, Rückerstattungen, Familienfreigabe).
    func startTransactionListener(settings: AppSettings) {
        Task { [weak settings] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    if let settings { await refreshEntitlements(settings: settings) }
                }
            }
        }
    }
}
