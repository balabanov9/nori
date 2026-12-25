import 'mihomo_engine_stub.dart'
    if (dart.library.io) 'mihomo_engine_io.dart' as impl;

export 'mihomo_models.dart';

class MihomoEngine extends impl.MihomoEngineImpl {}
