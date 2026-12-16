import 'dart:js_interop';

@JS('window.location.reload')
external void _reloadWindow();

void reloadWebApp() {
  _reloadWindow();
}
