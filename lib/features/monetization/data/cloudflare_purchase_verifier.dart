import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:windwalker/features/monetization/domain/monetization_models.dart';

typedef PurchaseVerificationPost =
    Future<http.Response> Function(
      Uri url, {
      Map<String, String>? headers,
      Object? body,
    });

class CloudflarePurchaseVerifier implements PurchaseVerifier {
  CloudflarePurchaseVerifier({
    required Uri endpoint,
    PurchaseVerificationPost? post,
  }) : _endpoint = endpoint,
       _post = post ?? http.post {
    if (endpoint.scheme != 'https' || endpoint.host.isEmpty) {
      throw ArgumentError.value(
        endpoint,
        'endpoint',
        'Purchase verification endpoint must use HTTPS.',
      );
    }
  }

  final Uri _endpoint;
  final PurchaseVerificationPost _post;
  static const _requestTimeout = Duration(seconds: 10);

  @override
  Future<PurchaseVerificationResult> verify(
    MonetizationPurchaseUpdate purchase,
  ) async {
    if (purchase.verificationData.isEmpty) {
      return const PurchaseVerificationResult(
        state: PurchaseVerificationState.inactive,
        reason: 'missing_purchase_token',
      );
    }

    final response = await _post(
      _endpoint,
      headers: const {'content-type': 'application/json'},
      body: jsonEncode({'purchaseToken': purchase.verificationData}),
    ).timeout(_requestTimeout);
    if (response.statusCode != 200 && response.statusCode != 503) {
      return PurchaseVerificationResult(
        state: PurchaseVerificationState.unknown,
        reason: 'verification_http_${response.statusCode}',
      );
    }

    final payload = jsonDecode(response.body);
    if (payload is! Map<String, dynamic>) {
      throw const FormatException(
        'Purchase verification response is not JSON.',
      );
    }
    final state = payload['state'];
    final reason = payload['reason'];
    if (state is! String || reason is! String) {
      throw const FormatException(
        'Purchase verification response is incomplete.',
      );
    }

    return PurchaseVerificationResult(
      state: switch (state) {
        'active' => PurchaseVerificationState.active,
        'inactive' => PurchaseVerificationState.inactive,
        'unknown' => PurchaseVerificationState.unknown,
        _ => throw FormatException(
          'Unsupported purchase verification state: $state.',
        ),
      },
      reason: reason,
    );
  }
}
