import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:windwalker/features/monetization/data/cloudflare_purchase_verifier.dart';
import 'package:windwalker/features/monetization/domain/monetization_models.dart';

void main() {
  final endpoint = Uri.parse(
    'https://purchase.example.com/v1/purchases/remove-ads/verify',
  );

  const purchase = MonetizationPurchaseUpdate(
    productId: 'remove_ads',
    status: MonetizationPurchaseStatus.purchased,
    verificationData: 'play-purchase-token',
    pendingCompletePurchase: false,
    source: 'test',
  );

  test('posts the purchase token and returns active', () async {
    final verifier = CloudflarePurchaseVerifier(
      endpoint: endpoint,
      post: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url, endpoint);
        expect(request.headers['content-type'], 'application/json');
        expect(jsonDecode(request.body), {
          'purchaseToken': 'play-purchase-token',
        });
        return http.Response(
          jsonEncode({'state': 'active', 'reason': 'purchased'}),
          200,
        );
      }).post,
    );

    final result = await verifier.verify(purchase);

    expect(result.state, PurchaseVerificationState.active);
    expect(result.reason, 'purchased');
  });

  test('returns inactive when Worker reports revoked purchase', () async {
    final verifier = CloudflarePurchaseVerifier(
      endpoint: endpoint,
      post: MockClient(
        (_) async => http.Response(
          jsonEncode({'state': 'inactive', 'reason': 'cancelled'}),
          200,
        ),
      ).post,
    );

    final result = await verifier.verify(purchase);

    expect(result.state, PurchaseVerificationState.inactive);
    expect(result.reason, 'cancelled');
  });

  test('preserves an unknown result on upstream outage', () async {
    final verifier = CloudflarePurchaseVerifier(
      endpoint: endpoint,
      post: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'state': 'unknown',
            'reason': 'verification_unavailable',
          }),
          503,
        ),
      ).post,
    );

    final result = await verifier.verify(purchase);

    expect(result.state, PurchaseVerificationState.unknown);
    expect(result.reason, 'verification_unavailable');
  });

  test('does not call Worker when purchase token is missing', () async {
    var requests = 0;
    final verifier = CloudflarePurchaseVerifier(
      endpoint: endpoint,
      post: MockClient((_) async {
        requests++;
        return http.Response('', 500);
      }).post,
    );

    final result = await verifier.verify(
      const MonetizationPurchaseUpdate(
        productId: 'remove_ads',
        status: MonetizationPurchaseStatus.purchased,
        verificationData: '',
        pendingCompletePurchase: false,
        source: 'test',
      ),
    );

    expect(requests, 0);
    expect(result.state, PurchaseVerificationState.inactive);
    expect(result.reason, 'missing_purchase_token');
  });

  test('rejects a non-HTTPS endpoint', () {
    expect(
      () => CloudflarePurchaseVerifier(
        endpoint: Uri.parse('http://purchase.example.com/verify'),
      ),
      throwsArgumentError,
    );
  });

  test('fails fast for a malformed successful response', () async {
    final verifier = CloudflarePurchaseVerifier(
      endpoint: endpoint,
      post: MockClient((_) async => http.Response('{}', 200)).post,
    );

    await expectLater(verifier.verify(purchase), throwsFormatException);
  });
}
