import 'package:engine_api/engine_api.dart';
import 'package:flutter/material.dart';
import 'package:storage/storage.dart';

import '../state/app_controller.dart';
import 'error_details_dialog.dart';
import '../l10n/strings.dart';

/// Opens a finished download; shows the reason (with details) when it cannot.
Future<void> openTaskOutput(
  BuildContext context,
  AppController controller,
  TaskRecord task,
) async {
  try {
    await controller.openOutput(task);
  } on EngineError catch (e) {
    if (!context.mounted) return;
    final report = controller.buildErrorReport(
      error: e,
      url: task.outputFilePath ?? task.sourceUrl,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(S.of(context).errorOf(e)),
        action: SnackBarAction(
          label: S.of(context).details,
          onPressed: () => showErrorDetailsDialog(context, report: report),
        ),
      ),
    );
  }
}
