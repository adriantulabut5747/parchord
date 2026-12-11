import 'mic.dart';
import 'mic_factory_io.dart' if (dart.library.js_interop) 'mic_factory_web.dart' as impl;

/// The phone's microphone on Android, or the browser's on the web preview.
SampleSource createMic() => impl.createMic();
