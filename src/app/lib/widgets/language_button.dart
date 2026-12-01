import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../state/app_controller.dart';

/// App-bar flag button that switches the UI between Vietnamese and English.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final current = AppLanguage.fromCode(controller.settings.language);
    return PopupMenuButton<AppLanguage>(
      tooltip: s.language,
      initialValue: current,
      onSelected: (lang) => unawaited(
        controller.updateSettings(
          controller.settings.copyWith(language: lang.code),
        ),
      ),
      itemBuilder: (context) => AppLanguage.values
          .map(
            (lang) => CheckedPopupMenuItem<AppLanguage>(
              value: lang,
              checked: lang == current,
              child: Text('${lang.flag}  ${lang.nativeName}'),
            ),
          )
          .toList(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(current.flag, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 4),
            Text(
              current.code.toUpperCase(),
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Icon(Icons.arrow_drop_down_rounded),
          ],
        ),
      ),
    );
  }
}
