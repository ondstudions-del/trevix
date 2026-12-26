/// Direcciones del servidor. Se pueden cambiar al compilar con --dart-define=TREVIX_SITE=https://…/
class AppConfig {
  static const site = String.fromEnvironment('TREVIX_SITE', defaultValue: 'https://treviix.app/');
  static const apiBase = '${site}api/v1/';

  /// Versión visible de la app (p. ej. ByCar 5.0); debe coincidir con «version» de pubspec.yaml.
  /// Historial en docs/VERSIONES.md.
  static const version = 'UNIVERSE 6.0.10';

  static String web(String path) => '$site$path';

  /// Registro con referido (@username) para contar invitaciones al verificado.
  static String registerInviteUrl(String username) {
    final u = Uri.encodeComponent(username.trim().toLowerCase());
    return '${site}register.php?ref=$u';
  }
}
