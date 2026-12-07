/// Sangmorse LAN exam server (spike).
///
/// The server keeps every answer on this machine, streams only synthesized
/// audio to candidates and signs results with an Ed25519 key.
library;

export 'src/server.dart';
export 'src/sqlite_store.dart';
