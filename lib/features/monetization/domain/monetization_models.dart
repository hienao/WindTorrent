enum MonetizationPurchaseStatus {
  pending,
  purchased,
  restored,
  error,
  canceled,
}

class MonetizationProduct {
  const MonetizationProduct({required this.id, required this.price});

  final String id;
  final String price;
}

class MonetizationPurchaseUpdate {
  const MonetizationPurchaseUpdate({
    required this.productId,
    required this.status,
    required this.verificationData,
    required this.pendingCompletePurchase,
    required this.source,
    this.errorMessage,
  });

  final String productId;
  final MonetizationPurchaseStatus status;
  final String verificationData;
  final bool pendingCompletePurchase;
  final Object source;
  final String? errorMessage;
}

abstract interface class PurchaseVerifier {
  Future<bool> verify(MonetizationPurchaseUpdate purchase);
}

/// Initial verifier for the client-only release.
///
/// Google Play has already classified the event as purchased/restored. The
/// receipt must also be present before the entitlement is delivered. This
/// interface deliberately keeps verification replaceable with a server-side
/// verifier without changing controller or UI code.
class ReceiptPresencePurchaseVerifier implements PurchaseVerifier {
  const ReceiptPresencePurchaseVerifier();

  @override
  Future<bool> verify(MonetizationPurchaseUpdate purchase) async {
    return purchase.verificationData.isNotEmpty;
  }
}
