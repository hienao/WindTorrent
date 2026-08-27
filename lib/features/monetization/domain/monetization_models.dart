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

enum PurchaseVerificationState { active, inactive, unknown }

class PurchaseVerificationResult {
  const PurchaseVerificationResult({required this.state, required this.reason});

  final PurchaseVerificationState state;
  final String reason;
}

abstract interface class PurchaseVerifier {
  Future<PurchaseVerificationResult> verify(
    MonetizationPurchaseUpdate purchase,
  );
}

/// Local verifier used by debug and test builds without a server endpoint.
class ReceiptPresencePurchaseVerifier implements PurchaseVerifier {
  const ReceiptPresencePurchaseVerifier();

  @override
  Future<PurchaseVerificationResult> verify(
    MonetizationPurchaseUpdate purchase,
  ) async {
    return purchase.verificationData.isNotEmpty
        ? const PurchaseVerificationResult(
            state: PurchaseVerificationState.active,
            reason: 'receipt_present',
          )
        : const PurchaseVerificationResult(
            state: PurchaseVerificationState.inactive,
            reason: 'missing_purchase_token',
          );
  }
}
