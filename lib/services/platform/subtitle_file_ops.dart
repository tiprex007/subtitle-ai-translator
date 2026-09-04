import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('subtitle_ai_translator/files');

/// Whether the platform exposes a native share sheet for files.
bool get supportsSystemShare => Platform.isAndroid;

/// Opens a system "save as" dialog and writes [content] to the chosen
/// location.
///
/// Returns the path (or content URI on Android) the file was saved to, or
/// `null` when the user cancelled the dialog. Throws on write failures.
Future<String?> saveSubtitleToLocation({
  required String name,
  required String content,
}) async {
  if (Platform.isAndroid) {
    return _androidSave(name, content);
  }
  return _desktopSave(name, content);
}

/// Shares [content] through the platform share sheet.
///
/// Only implemented on Android; throws [UnsupportedError] elsewhere.
Future<void> shareSubtitleFile({
  required String name,
  required String content,
}) async {
  if (!Platform.isAndroid) {
    throw UnsupportedError(
      'Native file sharing is only available on Android.',
    );
  }
  try {
    final ok = await _channel.invokeMethod<bool>('shareSrt', {
      'name': name,
      'content': content,
    });
    if (ok != true) {
      throw PlatformException(code: 'SHARE_FAILED', message: 'Share failed.');
    }
  } on MissingPluginException {
    throw UnsupportedError('Native file sharing is not available.');
  } on PlatformException {
    rethrow;
  }
}

Future<String?> _androidSave(String name, String content) async {
  try {
    return await _channel.invokeMethod<String>('saveSrt', {
      'name': name,
      'content': content,
    });
  } on MissingPluginException {
    throw UnsupportedError('Save dialog is not available on this device.');
  } on PlatformException {
    rethrow;
  }
}

Future<String?> _desktopSave(String name, String content) async {
  const typeGroup = XTypeGroup(
    label: 'SubRip subtitles',
    extensions: ['srt'],
    mimeTypes: ['application/x-subrip', 'text/plain'],
  );
  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: const [typeGroup],
  );
  if (location == null) return null;
  final file = File(location.path);
  await file.writeAsString(content);
  return file.path;
}
