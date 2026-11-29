import 'config.dart';

/// Dominios que apuntan a la web pública de TREVIX (mismo contenido, mismos enlaces de compartir).
bool isTrevixSiteHost(String? host) {
  if (host == null || host.isEmpty) return false;
  final h = host.toLowerCase();
  if (h == 'treviix.app' || h == 'www.treviix.app' || h == 'trevix.ond-s.com' || h == 'www.trevix.ond-s.com') {
    return true;
  }
  return h == Uri.parse(AppConfig.site).host.toLowerCase();
}

bool isTrevixLink(Uri uri) => uri.scheme == 'trevix' || ((uri.scheme == 'http' || uri.scheme == 'https') && isTrevixSiteHost(uri.host));