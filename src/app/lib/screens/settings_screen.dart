import 'dart:async';

import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';

import '../state/app_controller.dart';
import '../l10n/strings.dart';
import '../theme/faltcalt_theme.dart';
import '../widgets/language_button.dart';
import '../widgets/error_details_dialog.dart';

/// Material You preferences, engine diagnostics, and public-only privacy view.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final settings = controller.settings;

    return CustomScrollView(
      slivers: <Widget>[
        SliverAppBar.large(
          title: Text(s.tabSettings),
          actions: <Widget>[LanguageButton(controller: controller)],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          sliver: SliverList.list(
            children: <Widget>[
              _SectionCard(
                title: s.appearance,
                children: <Widget>[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.dynamicColor),
                    subtitle: Text(s.dynamicColorHint),
                    value: settings.useDynamicColor,
                    onChanged: (value) {
                      unawaited(
                        controller.updateSettings(
                          settings.copyWith(useDynamicColor: value),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    settings.useDynamicColor
                        ? s.colorPresetsDynamicHint
                        : s.colorPresets,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: FaltCaltTheme.presets.entries.map((preset) {
                      final selected = !settings.useDynamicColor &&
                          settings.seedColor == preset.value.toARGB32();
                      return Tooltip(
                        message: s.colorName(preset.key),
                        child: Semantics(
                          label: s.colorLabel(s.colorName(preset.key)),
                          selected: selected,
                          button: true,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => unawaited(
                              controller.updateSettings(
                                settings.copyWith(
                                  seedColor: preset.value.toARGB32(),
                                  useDynamicColor: false,
                                ),
                              ),
                            ),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: preset.value,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selected
                                      ? scheme.onSurface
                                      : scheme.outlineVariant,
                                  width: selected ? 3 : 1,
                                ),
                              ),
                              child: selected
                                  ? const Icon(Icons.check_rounded,
                                      color: Colors.white)
                                  : null,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'system',
                        label: Text(s.themeSystem),
                      ),
                      ButtonSegment<String>(
                        value: 'light',
                        label: Text(s.themeLight),
                      ),
                      ButtonSegment<String>(
                        value: 'dark',
                        label: Text(s.themeDark),
                      ),
                    ],
                    selected: <String>{settings.themeMode},
                    onSelectionChanged: (selection) {
                      unawaited(
                        controller.updateSettings(
                          settings.copyWith(themeMode: selection.first),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SectionCard(
                title: s.formatsAndQueue,
                children: <Widget>[
                  Text(
                    s.concurrentDownloads(settings.maxConcurrentDownloads),
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Slider(
                    value:
                        settings.maxConcurrentDownloads.clamp(1, 5).toDouble(),
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: '${settings.maxConcurrentDownloads}',
                    onChanged: (value) {
                      if (value.round() == settings.maxConcurrentDownloads)
                        return;
                      unawaited(
                        controller.updateSettings(
                          settings.copyWith(
                              maxConcurrentDownloads: value.round()),
                        ),
                      );
                    },
                  ),
                  Text(
                    s.concurrentHint,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.defaultPostProcess,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<PostProcessMode>(
                    segments: <ButtonSegment<PostProcessMode>>[
                      const ButtonSegment<PostProcessMode>(
                        value: PostProcessMode.remuxOnly,
                        label: Text('Remux'),
                      ),
                      const ButtonSegment<PostProcessMode>(
                        value: PostProcessMode.transcode,
                        label: Text('Transcode'),
                      ),
                      ButtonSegment<PostProcessMode>(
                        value: PostProcessMode.none,
                        label: Text(s.original),
                      ),
                    ],
                    selected: <PostProcessMode>{
                      settings.defaultPostProcessMode
                    },
                    onSelectionChanged: (selection) {
                      unawaited(
                        controller.updateSettings(
                          settings.copyWith(
                            defaultPostProcessMode: selection.first,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.autoRetry),
                    value: settings.autoRetryNetworkErrors,
                    onChanged: (value) {
                      unawaited(
                        controller.updateSettings(
                          settings.copyWith(autoRetryNetworkErrors: value),
                        ),
                      );
                    },
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.aria2),
                    subtitle: Text(s.aria2Hint),
                    value: settings.useAria2,
                    onChanged: (value) {
                      unawaited(
                        controller.updateSettings(
                          settings.copyWith(useAria2: value),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SectionCard(
                title: s.storageAndNetwork,
                children: <Widget>[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.folder_rounded, color: scheme.primary),
                    title: Text(s.downloadFolder),
                    subtitle: Text(settings.defaultOutputDir),
                  ),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      FilledButton.tonalIcon(
                        onPressed: () =>
                            unawaited(controller.pickOutputDirectory()),
                        icon: const Icon(Icons.drive_folder_upload_rounded),
                        label: Text(s.chooseFolder),
                      ),
                      if (settings.outputTreeUri != null)
                        OutlinedButton(
                          onPressed: () =>
                              unawaited(controller.resetOutputDirectory()),
                          child: Text(s.resetDefault),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.wifiOnly),
                    subtitle: Text(s.wifiOnlyHint),
                    value: settings.wifiOnly,
                    onChanged: (value) => unawaited(
                      controller
                          .updateSettings(settings.copyWith(wifiOnly: value)),
                    ),
                  ),
                  Text(
                    s.speedLimit(_rateLabel(s, settings.rateLimitKbps)),
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Slider(
                    value: _rateSteps
                        .indexOf(_nearestRate(settings.rateLimitKbps))
                        .toDouble(),
                    min: 0,
                    max: (_rateSteps.length - 1).toDouble(),
                    divisions: _rateSteps.length - 1,
                    label: _rateLabel(s, _nearestRate(settings.rateLimitKbps)),
                    onChanged: (value) {
                      final kbps = _rateSteps[value.round()];
                      if (kbps == settings.rateLimitKbps) return;
                      unawaited(
                        controller.updateSettings(
                          settings.copyWith(rateLimitKbps: kbps),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SectionCard(
                title: s.notifications,
                children: <Widget>[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.notifyOnFinish),
                    subtitle: Text(
                      controller.notificationsGranted
                          ? s.notificationsGranted
                          : s.notificationsDenied,
                    ),
                    value: settings.notificationsEnabled,
                    onChanged: (value) async {
                      await controller.updateSettings(
                        settings.copyWith(notificationsEnabled: value),
                      );
                      if (value)
                        await controller.ensureNotificationPermission();
                    },
                  ),
                  if (settings.notificationsEnabled &&
                      !controller.notificationsGranted)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.tonalIcon(
                        onPressed: () => unawaited(
                            controller.ensureNotificationPermission()),
                        icon: const Icon(Icons.notifications_active_rounded),
                        label: Text(s.grantNotifications),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _SectionCard(
                title: s.downloadEngine,
                children: <Widget>[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.memory_rounded, color: scheme.primary),
                    title: Text(
                      'yt-dlp ${controller.engineHealth.engineVersion ?? ''}'
                          .trim(),
                    ),
                    subtitle: Text(s.engineUpdateHint),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: controller.isUpdatingEngine
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              final msg =
                                  await controller.updateYtDlp(force: true);
                              messenger
                                  .showSnackBar(SnackBar(content: Text(msg)));
                            } on EngineError catch (e) {
                              final report = controller.buildErrorReport(
                                error: e,
                                url:
                                    'https://github.com/yt-dlp/yt-dlp/releases/latest',
                              );
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(s.errorOf(e)),
                                  action: SnackBarAction(
                                    label: s.details,
                                    onPressed: () {
                                      if (!context.mounted) return;
                                      showErrorDetailsDialog(context,
                                          report: report);
                                    },
                                  ),
                                ),
                              );
                            }
                          },
                    icon: controller.isUpdatingEngine
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.system_update_alt_rounded),
                    label: Text(
                      controller.isUpdatingEngine
                          ? s.updating
                          : s.updateYtDlpNow,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SectionCard(
                title: s.privacy,
                children: <Widget>[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.shield_outlined,
                      color: scheme.primary,
                    ),
                    title: Text(s.noLogin),
                    subtitle: Text(s.privacyHint),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      unawaited(controller.clearCompletedHistory());
                    },
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: Text(s.clearCompletedHistory),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Speed-limit steps in KiB/s (0 = unlimited).
const List<int> _rateSteps = <int>[0, 256, 512, 1024, 2048, 5120, 10240, 20480];

int _nearestRate(int kbps) => _rateSteps.reduce(
      (best, step) => (step - kbps).abs() < (best - kbps).abs() ? step : best,
    );

String _rateLabel(S s, int kbps) {
  if (kbps <= 0) return s.unlimited;
  if (kbps < 1024) return '$kbps KB/s';
  return '${kbps ~/ 1024} MB/s';
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}
