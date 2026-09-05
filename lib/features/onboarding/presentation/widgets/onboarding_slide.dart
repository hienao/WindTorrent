import 'package:flutter/material.dart';
import 'package:windwalker/core/theme/neo_components.dart';
import 'package:windwalker/core/theme/neo_theme_extension.dart';

@immutable
class OnboardingFeature {
  const OnboardingFeature({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

class OnboardingSlide extends StatelessWidget {
  const OnboardingSlide({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.features,
    this.badges = const <String>[],
    this.note,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<OnboardingFeature> features;
  final List<String> badges;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        final visual = _Visual(icon: icon, badges: badges);
        final copy = _Copy(
          title: title,
          subtitle: subtitle,
          features: features,
          note: note,
        );

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 40 : 24,
            vertical: 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: isWide
                    ? Row(
                        children: [
                          Expanded(child: visual),
                          const SizedBox(width: 56),
                          Expanded(child: copy),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [visual, const SizedBox(height: 32), copy],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Visual extends StatelessWidget {
  const _Visual({required this.icon, required this.badges});

  final IconData icon;
  final List<String> badges;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NeoThemeTokens>()!;
    return Semantics(
      excludeSemantics: true,
      child: NeoCard(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.primaryAccent.withValues(alpha: 0.14),
              ),
              child: Icon(icon, size: 68, color: tokens.primaryAccent),
            ),
            if (badges.isNotEmpty) ...[
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: badges
                    .map(
                      (badge) => NeoBadge(
                        label: badge,
                        backgroundColor: tokens.recessedSurface,
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onSurface,
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Copy extends StatelessWidget {
  const _Copy({
    required this.title,
    required this.subtitle,
    required this.features,
    required this.note,
  });

  final String title;
  final String subtitle;
  final List<OnboardingFeature> features;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NeoThemeTokens>()!;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          subtitle,
          style: textTheme.bodyLarge?.copyWith(
            color: tokens.mutedForeground,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        for (final feature in features) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.primaryAccent.withValues(alpha: 0.12),
                ),
                child: Icon(
                  feature.icon,
                  size: 19,
                  color: tokens.primaryAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    feature.label,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (note != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.recessedSurface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: tokens.primaryAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    note!,
                    style: textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
