import 'speaker.dart';
import 'speaker_factory_io.dart' if (dart.library.js_interop) 'speaker_factory_web.dart' as impl;

/// The phone's speaker on Android, or the browser's on the web preview.
Speaker createSpeaker() => impl.createSpeaker();
