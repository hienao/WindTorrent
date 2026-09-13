import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/core/edition/app_edition.dart';
import 'package:windwalker/core/utils/external_link.dart';
import 'package:windwalker/features/licensing/domain/pro_license_status.dart';
import 'package:windwalker/features/licensing/presentation/controllers/pro_license_controller.dart';
import 'package:windwalker/l10n/app_localizations.dart';

class ProLicenseGate extends StatelessWidget {
  const ProLicenseGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ProLicenseController>();
    if (controller.allowsApp) return child;

    final l10n = AppLocalizations.of(context)!;
    final checking = controller.status == ProLicenseStatus.checking;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_outlined, size: 64),
                  const SizedBox(height: 20),
                  Text(
                    l10n.proLicenseTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _message(l10n, controller.status),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (checking)
                    const CircularProgressIndicator()
                  else
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.icon(
                          onPressed: controller.refresh,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(l10n.proLicenseRetry),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              openExternalLink(AppEdition.pro.playStoreUri),
                          icon: const Icon(Icons.storefront_outlined),
                          label: Text(l10n.openProStore),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _message(AppLocalizations l10n, ProLicenseStatus status) {
    return switch (status) {
      ProLicenseStatus.checking => l10n.proLicenseChecking,
      ProLicenseStatus.notLicensed => l10n.proLicenseNotLicensed,
      ProLicenseStatus.notMarketManaged => l10n.proLicenseNotMarketManaged,
      ProLicenseStatus.serviceUnavailable => l10n.proLicenseServiceUnavailable,
      ProLicenseStatus.misconfigured => l10n.proLicenseMisconfigured,
      _ => l10n.proLicenseChecking,
    };
  }
}
