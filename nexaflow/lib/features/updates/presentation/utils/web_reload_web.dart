import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('window')
external JSObject get _window;

@JS('window.location.href')
external String get _currentHref;

@JS('window.location.replace')
external void _replaceLocation(String url);

@JS('window.location.reload')
external void _reloadWindow();

void reloadWebApp() {
  try {
    if (_window.hasProperty('__nexaflowHardReload'.toJS).toDart) {
      _window.callMethod('__nexaflowHardReload'.toJS);
      return;
    }
  } catch (_) {}

  try {
    final uri = Uri.parse(_currentHref);
    final updatedParams = Map<String, String>.from(uri.queryParameters);
    updatedParams['_v'] = DateTime.now().millisecondsSinceEpoch.toString();
    _replaceLocation(uri.replace(queryParameters: updatedParams).toString());
  } catch (_) {
    _reloadWindow();
  }
}
