import 'package:flutter/services.dart';

enum ExportDeliveryMethod { shared, copiedToClipboard }

Future<ExportDeliveryMethod> deliverExportFile({
  required String content,
  required String fileName,
  required String mimeType,
  required String subject,
}) async {
  await Clipboard.setData(ClipboardData(text: content));
  return ExportDeliveryMethod.copiedToClipboard;
}
