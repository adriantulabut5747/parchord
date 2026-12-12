import 'splitter_engine.dart';
import 'splitter_factory_io.dart' if (dart.library.js_interop) 'splitter_factory_web.dart' as impl;

/// The splitter on Android, or null on the web preview, where it can't run.
SplitterEngine? createSplitter() => impl.createSplitter();
