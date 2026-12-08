import Flutter
import StoreKit

/// The App Store side of `zigdash/billing` (ProBilling.kt on Play), with
/// StoreKit 2: the same methods and answers, so lib/features/pro/pro.dart
/// doesn't know which store it talks to.
///
/// status → "unlocked" | "locked" | "unavailable" | "error"
/// buy → "unlocked" | "pending" | "cancelled" | "error" | "unavailable"
/// restore → the status after syncing with the App Store
/// settle → nothing to do: a verified purchase is finished in buy
/// price → the localized price, or nil
/// token → the signed transaction (JWS) of the owned Pro, for the relay
/// and, unasked, statusChanged("unlocked" | "locked") when Apple approves
/// or takes back a purchase outside the sheet.
///
/// "unavailable" means only that this device may not make payments: the
/// Dart side hides Pro and remote control on it. A product that didn't
/// load (offline, the store busy) is "error", which Dart asks again.
final class ProBilling {
  static let product = "zigdash_pro"

  private let channel: FlutterMethodChannel
  private var updates: Task<Void, Never>?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "zigdash/billing", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      Task { @MainActor in result(await self.handle(call.method)) }
    }
    // Purchases finished outside the sheet (Ask to Buy, another device).
    updates = Task { [weak self] in
      for await update in Transaction.updates {
        guard case .verified(let t) = update else { continue }
        await t.finish()
        guard t.productID == Self.product, let self else { continue }
        let word = await self.owned() != nil ? "unlocked" : "locked"
        await MainActor.run { self.channel.invokeMethod("statusChanged", arguments: word) }
      }
    }
  }

  deinit { updates?.cancel() }

  private func handle(_ method: String) async -> Any? {
    switch method {
    case "status": return await status()
    case "buy": return await buy()
    case "restore":
      try? await AppStore.sync()
      return await status()
    case "settle": return nil
    case "price": return try? await Product.products(for: [Self.product]).first?.displayPrice
    // 3.4.4: the Dart side asks for the whole offer (Play also sends sale
    // fields); the App Store build sells at the plain price only.
    case "offer":
      guard let p = try? await Product.products(for: [Self.product]).first else { return nil }
      return [
        "price": p.displayPrice,
        "priceMicros": NSDecimalNumber(decimal: p.price * 1_000_000).int64Value,
        "currency": p.priceFormatStyle.currencyCode,
      ] as [String: Any]
    case "token": return await owned()?.jws
    default: return FlutterMethodNotImplemented
    }
  }

  private func owned() async -> (transaction: Transaction, jws: String)? {
    guard let result = await Transaction.currentEntitlement(for: Self.product),
      case .verified(let t) = result, t.revocationDate == nil
    else { return nil }
    return (t, result.jwsRepresentation)
  }

  private func status() async -> String {
    if await owned() != nil { return "unlocked" }
    guard AppStore.canMakePayments else { return "unavailable" }
    guard (try? await Product.products(for: [Self.product]).first) != nil else { return "error" }
    return "locked"
  }

  private func buy() async -> String {
    guard AppStore.canMakePayments else { return "unavailable" }
    guard let product = try? await Product.products(for: [Self.product]).first else {
      return "error"
    }
    do {
      switch try await product.purchase() {
      case .success(.verified(let t)):
        await t.finish()
        return "unlocked"
      case .success(.unverified):
        return "error"
      case .pending:
        return "pending"
      case .userCancelled:
        return "cancelled"
      @unknown default:
        return "error"
      }
    } catch {
      return "error"
    }
  }
}
