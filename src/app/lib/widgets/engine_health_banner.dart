import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';
import '../l10n/strings.dart';

/// Expressive Material You pill card summarizing Android engine readiness.
class EngineHealthBanner extends StatelessWidget {
  const EngineHealthBanner({
    super.key,
    required this.health,
    required this.onRefresh,
  });

  final EngineHealth health;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isReady = health.isReady;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isReady
            ? scheme.secondaryContainer.withValues(alpha: 0.65)
            : scheme.errorContainer.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isReady ? scheme.secondary : scheme.error,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isReady ? Icons.verified_rounded : Icons.build_circle_outlined,
              color: isReady ? scheme.onSecondary : scheme.onError,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  isReady
                      ? s.engineReady(health.engineVersion ?? 'yt-dlp')
                      : s.engineNotReady,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isReady
                            ? scheme.onSecondaryContainer
                            : scheme.onErrorContainer,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  isReady
                      ? 'FFmpeg: ${health.ffmpegAvailable ? s.yes : s.no} · QuickJS: ${health.quickJsAvailable ? s.yes : s.no}'
                      : (health.message ?? s.engineNeedsDevice),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: isReady
                            ? scheme.onSecondaryContainer
                                .withValues(alpha: 0.85)
                            : scheme.onErrorContainer.withValues(alpha: 0.88),
                      ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: s.recheck,
            onPressed: onRefresh,
            icon: Icon(
              Icons.refresh_rounded,
              color: isReady
                  ? scheme.onSecondaryContainer
                  : scheme.onErrorContainer,
            ),
          ),
        ],
      ),
    );
  }
}
