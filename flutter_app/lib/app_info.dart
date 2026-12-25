/// Which build this is.
///
/// Filled in by the build itself (`--dart-define`), so the numbers on the About screen are the
/// numbers of the binary the player is holding. Without them he cannot tell me which build has the
/// bug, and every report costs a round trip.
class AppInfo {
  const AppInfo._();

  static const version = String.fromEnvironment('AWTAR_VERSION', defaultValue: '0.1.0');
  static const commit = String.fromEnvironment('AWTAR_COMMIT', defaultValue: 'dev');
  static const builtAt = String.fromEnvironment('AWTAR_BUILT_AT', defaultValue: '');

  /// Seven characters is what a person can read out over a message.
  static String get shortCommit => commit.length > 7 ? commit.substring(0, 7) : commit;

  /// The build time, or empty when this binary was built locally rather than by CI. The words for
  /// that case belong to the screen, not here: this file has no language.
  static String get builtLabel => builtAt;
  static bool get isLocalBuild => builtAt.isEmpty;

  /// One line to quote in a bug report.
  static String get line => '$version+$shortCommit';
}
