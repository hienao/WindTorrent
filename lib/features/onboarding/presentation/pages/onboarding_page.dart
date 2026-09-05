import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:windwalker/core/theme/neo_components.dart';
import 'package:windwalker/core/theme/neo_theme_extension.dart';
import 'package:windwalker/features/onboarding/presentation/controllers/onboarding_controller.dart';
import 'package:windwalker/features/onboarding/presentation/widgets/onboarding_slide.dart';
import 'package:windwalker/l10n/app_localizations.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, this.preview = false});

  final bool preview;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const int _stepCount = 3;

  final PageController _pageController = PageController();
  int _currentStep = 0;
  int? _lastTrackedStep;
  bool _finishing = false;

  bool get _isLastStep => _currentStep == _stepCount - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _trackViewed(0);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = Theme.of(context).extension<NeoThemeTokens>()!;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _finishing) return;
        if (_currentStep > 0) {
          _goBack();
          return;
        }
        if (widget.preview) {
          context.pop();
          return;
        }
        _finish(OnboardingFinishReason.skipped);
      },
      child: Scaffold(
        backgroundColor: tokens.baseBackground,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
                child: Row(
                  children: [
                    if (widget.preview)
                      IconButton(
                        key: const ValueKey<String>('onboarding-close'),
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        onPressed: _finishing ? null : context.pop,
                        icon: const Icon(Icons.close_rounded),
                      )
                    else
                      const SizedBox(width: 48),
                    const Spacer(),
                    if (!widget.preview)
                      TextButton(
                        key: const ValueKey<String>('onboarding-skip'),
                        onPressed: _finishing
                            ? null
                            : () => _finish(OnboardingFinishReason.skipped),
                        child: Text(l10n.onboardingSkip),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  key: const ValueKey<String>('onboarding-pages'),
                  controller: _pageController,
                  onPageChanged: _onPageChanged,
                  children: _slides(l10n),
                ),
              ),
              _BottomControls(
                currentStep: _currentStep,
                stepCount: _stepCount,
                progressLabel: l10n.onboardingPageProgress(
                  _currentStep + 1,
                  _stepCount,
                ),
                primaryLabel: _isLastStep
                    ? (widget.preview
                          ? l10n.onboardingClose
                          : l10n.onboardingStart)
                    : l10n.onboardingNext,
                secondaryLabel: _isLastStep && !widget.preview
                    ? l10n.onboardingLater
                    : null,
                canGoBack: _currentStep > 0,
                backLabel: l10n.back,
                isBusy: _finishing,
                onBack: _goBack,
                onPrimary: _handlePrimary,
                onSecondary: () => _finish(OnboardingFinishReason.skipped),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _slides(AppLocalizations l10n) {
    return [
      OnboardingSlide(
        key: const ValueKey<String>('onboarding-welcome'),
        icon: Icons.hub_rounded,
        title: l10n.onboardingWelcomeTitle,
        subtitle: l10n.onboardingWelcomeSubtitle,
        badges: const ['Aria2', 'qBittorrent', 'Transmission'],
        features: [
          OnboardingFeature(
            icon: Icons.speed_rounded,
            label: l10n.onboardingWelcomeFeatureStatus,
          ),
          OnboardingFeature(
            icon: Icons.devices_rounded,
            label: l10n.onboardingWelcomeFeatureUnified,
          ),
        ],
        note: l10n.onboardingRemoteManagerNote,
      ),
      OnboardingSlide(
        key: const ValueKey<String>('onboarding-connect'),
        icon: Icons.lan_rounded,
        title: l10n.onboardingConnectTitle,
        subtitle: l10n.onboardingConnectSubtitle,
        features: [
          OnboardingFeature(
            icon: Icons.power_settings_new_rounded,
            label: l10n.onboardingConnectStepService,
          ),
          OnboardingFeature(
            icon: Icons.link_rounded,
            label: l10n.onboardingConnectStepAddress,
          ),
          OnboardingFeature(
            icon: Icons.verified_user_outlined,
            label: l10n.onboardingConnectStepTest,
          ),
        ],
        note: l10n.onboardingConnectionGateNote,
      ),
      OnboardingSlide(
        key: const ValueKey<String>('onboarding-manage'),
        icon: Icons.download_for_offline_rounded,
        title: l10n.onboardingManageTitle,
        subtitle: l10n.onboardingManageSubtitle,
        badges: [
          l10n.onboardingManageBadgeLink,
          '.torrent',
          l10n.onboardingManageBadgeDetails,
        ],
        features: [
          OnboardingFeature(
            icon: Icons.add_link_rounded,
            label: l10n.onboardingManageFeatureAdd,
          ),
          OnboardingFeature(
            icon: Icons.pause_circle_outline_rounded,
            label: l10n.onboardingManageFeatureControl,
          ),
          OnboardingFeature(
            icon: Icons.monitor_heart_outlined,
            label: l10n.onboardingManageFeatureMonitor,
          ),
        ],
      ),
    ];
  }

  void _onPageChanged(int value) {
    setState(() => _currentStep = value);
    _trackViewed(value);
  }

  void _trackViewed(int value) {
    if (_lastTrackedStep == value) return;
    _lastTrackedStep = value;
    context.read<OnboardingController>().trackViewed(value);
  }

  void _goBack() {
    _pageController.previousPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _handlePrimary() {
    if (!_isLastStep) {
      context.read<OnboardingController>().trackNext(_currentStep);
      _pageController.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (widget.preview) {
      context.pop();
      return;
    }
    _finish(OnboardingFinishReason.completed);
  }

  Future<void> _finish(OnboardingFinishReason reason) async {
    if (_finishing) return;
    setState(() => _finishing = true);
    await context.read<OnboardingController>().finish(
      reason,
      step: _currentStep,
    );
    if (!mounted) return;
    context.go('/?onboarding=1');
  }
}

class _BottomControls extends StatelessWidget {
  const _BottomControls({
    required this.currentStep,
    required this.stepCount,
    required this.progressLabel,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.canGoBack,
    required this.backLabel,
    required this.isBusy,
    required this.onBack,
    required this.onPrimary,
    required this.onSecondary,
  });

  final int currentStep;
  final int stepCount;
  final String progressLabel;
  final String primaryLabel;
  final String? secondaryLabel;
  final bool canGoBack;
  final String backLabel;
  final bool isBusy;
  final VoidCallback onBack;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NeoThemeTokens>()!;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: NeoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  label: progressLabel,
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var index = 0; index < stepCount; index++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: index == currentStep ? 24 : 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: index == currentStep
                                  ? tokens.primaryAccent
                                  : tokens.mutedForeground.withValues(
                                      alpha: 0.28,
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (canGoBack) ...[
                      TextButton.icon(
                        key: const ValueKey<String>('onboarding-back'),
                        onPressed: isBusy ? null : onBack,
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: Text(backLabel),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: FilledButton(
                        key: const ValueKey<String>('onboarding-primary'),
                        onPressed: isBusy ? null : onPrimary,
                        child: isBusy
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(primaryLabel),
                      ),
                    ),
                  ],
                ),
                if (secondaryLabel != null) ...[
                  const SizedBox(height: 4),
                  TextButton(
                    key: const ValueKey<String>('onboarding-secondary'),
                    onPressed: isBusy ? null : onSecondary,
                    child: Text(secondaryLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
