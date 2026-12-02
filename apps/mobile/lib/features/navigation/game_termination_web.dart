import 'dart:js_interop';

@JS('window.close')
external void _closeWindow();

Future<bool> requestGameTermination() {
  _closeWindow();
  return Future<bool>.delayed(const Duration(milliseconds: 300), () => false);
}
