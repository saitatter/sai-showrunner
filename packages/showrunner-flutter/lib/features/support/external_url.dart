import 'dart:io';

Future<void> openSupportExternalUrl(Uri url) async {
  if (Platform.isWindows) {
    await Process.start('cmd.exe', ['/c', 'start', '', url.toString()]);
  } else if (Platform.isMacOS) {
    await Process.start('open', [url.toString()]);
  } else if (Platform.isLinux) {
    await Process.start('xdg-open', [url.toString()]);
  } else {
    throw UnsupportedError('Opening external links is not supported.');
  }
}
