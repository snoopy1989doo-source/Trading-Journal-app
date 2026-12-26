import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'export_platform_stub.dart';

Future<ExportDeliveryMethod> deliverExportFile({
  required String content,
  required String fileName,
  required String mimeType,
  required String subject,
}) async {
  try {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsString(content);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: mimeType, name: fileName)],
      subject: subject,
    );
    return ExportDeliveryMethod.shared;
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: content));
    return ExportDeliveryMethod.copiedToClipboard;
  }
}
