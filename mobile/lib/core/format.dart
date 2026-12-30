import 'i18n.dart';

const _monthsEs = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsPt = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const _monthNamesEs = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _monthNamesEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _monthNamesPt = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
const _daysEs = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _daysEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _daysPt = ['segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado', 'domingo'];

String get _code => Lang.instance.code;
bool get _en => _code == 'en';
bool get _pt => _code == 'pt';

/// Separador decimal: «1.5» en inglés; «1,5» en español y portugués.
String _decimal(String n) => _en ? n : n.replaceAll('.', ',');

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

List<String> get _months => _en ? _monthsEn : (_pt ? _monthsPt : _monthsEs);
List<String> get _monthNames => _en ? _monthNamesEn : (_pt ? _monthNamesPt : _monthNamesEs);
List<String> get _days => _en ? _daysEn : (_pt ? _daysPt : _daysEs);

/// Separador de fecha en el chat (hora en 12 h, no 24 h).
String chatDateDivider(DateTime? date) {
  if (date == null) return '';
  final t = chatClock12(date);
  if (_en) return '${shortMonth(date)} ${date.day}, ${date.year} · $t';
  return '${date.day} ${shortMonth(date)} ${date.year} · $t';
}

/// Hora de chat estilo WhatsApp: «3:05 PM» / «3:05 p. m.» / «15:05» pt usa a.m./p.m. corto.
String chatClock12(DateTime? date) {
  if (date == null) return '';
  final h = date.hour;
  final m = date.minute;
  final hour12 = h % 12 == 0 ? 12 : h % 12;
  final mm = m.toString().padLeft(2, '0');
  if (_en) {
    return '$hour12:$mm ${h >= 12 ? 'PM' : 'AM'}';
  }
  if (_pt) {
    return '$hour12:$mm ${h >= 12 ? 'PM' : 'AM'}';
  }
  return '$hour12:$mm ${h >= 12 ? 'p. m.' : 'a. m.'}';
}

/// «ahora», «5 min», «3 h», «2 d», «12 mar», «12 mar 2025».
String timeAgo(DateTime? date) {
  if (date == null) return '';
  final now = DateTime.now();
  final diff = now.difference(date);
  if (diff.inSeconds < 60) {
    if (_en) return 'now';
    if (_pt) return 'agora';
    return 'ahora';
  }
  if (diff.inMinutes < 60) return '${diff.inMinutes} min';
  if (diff.inHours < 24) return '${diff.inHours} h';
  if (diff.inDays < 7) return '${diff.inDays} d';
  final base = _en ? '${shortMonth(date)} ${date.day}' : '${date.day} ${shortMonth(date)}';
  if (date.year == now.year) return base;
  return _en ? '$base, ${date.year}' : '$base ${date.year}';
}

String fullDate(DateTime? date) {
  if (date == null) return '';
  return _en
      ? '${shortMonth(date)} ${date.day}, ${date.year} · ${_hm(date)}'
      : '${date.day} ${shortMonth(date)} ${date.year} · ${_hm(date)}';
}

String shortMonth(DateTime date) => _months[date.month - 1];

/// «12 mar» / «Mar 12»; con el año si no es el actual.
String shortDay(DateTime date) {
  final base = _en ? '${shortMonth(date)} ${date.day}' : '${date.day} ${shortMonth(date)}';
  if (date.year == DateTime.now().year) return base;
  return _en ? '$base, ${date.year}' : '$base ${date.year}';
}

/// Última conexión al estilo de los chats: «últ. vez hoy a las 3:45 p. m.».
String lastSeenLabel(DateTime seen, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final days = (DateTime(today.year, today.month, today.day).difference(DateTime(seen.year, seen.month, seen.day)).inHours / 24).round();
  final time = chatClock12(seen);
  if (days <= 0) return tr('últ. vez hoy a las {time}', {'time': time});
  if (days == 1) return tr('últ. vez ayer a las {time}', {'time': time});
  if (days < 7) return tr('últ. vez el {day} a las {time}', {'day': _days[seen.weekday - 1], 'time': time});
  return tr('últ. vez el {day}', {'day': shortDay(seen)});
}

/// Fecha y horario de un evento.
String eventWhen(DateTime? starts, DateTime? ends) {
  if (starts == null) return '';
  final sameDay = ends != null && ends.year == starts.year && ends.month == starts.month && ends.day == starts.day;
  String day(DateTime d) => _en ? '${shortMonth(d)} ${d.day}' : '${d.day} ${shortMonth(d)}';
  final end = ends == null ? '' : ' – ${sameDay ? _hm(ends) : '${day(ends)} ${_hm(ends)}'}';
  final weekday = _days[starts.weekday - 1];
  if (_en) {
    return '$weekday, ${day(starts)} · ${_hm(starts)}$end';
  }
  if (_pt) {
    return '$weekday, ${starts.day} de ${shortMonth(starts)} · ${_hm(starts)}$end';
  }
  return '$weekday ${starts.day} de ${shortMonth(starts)} · ${_hm(starts)}$end';
}

String monthYear(DateTime? date) {
  if (date == null) return '';
  if (_en) return '${_monthNames[date.month - 1]} ${date.year}';
  if (_pt) return '${_monthNames[date.month - 1]} de ${date.year}';
  return '${_monthNames[date.month - 1]} de ${date.year}';
}

/// Cumpleaños.
String birthday(int day, int month, [int? year]) {
  final m = (month - 1).clamp(0, 11);
  if (_en) return '${_monthNames[m]} $day${year != null ? ', $year' : ''}';
  if (_pt) return '$day de ${_monthNames[m]}${year != null ? ' de $year' : ''}';
  return '$day de ${_monthNames[m]}${year != null ? ' de $year' : ''}';
}

/// 950 · 1,2 mil · 3,4 M (en inglés 950 · 1.2K · 3.4M; pt 1,2 mil / 3,4 mi).
String compact(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) {
    final v = n / 1000;
    final s = v >= 100 ? '${v.round()}' : _decimal(v.toStringAsFixed(1).replaceAll('.0', ''));
    if (_en) return '${s}K';
    if (_pt) return '$s mil';
    return '$s mil';
  }
  final s = _decimal((n / 1000000).toStringAsFixed(1).replaceAll('.0', ''));
  if (_en) return '${s}M';
  if (_pt) return '$s mi';
  return '$s M';
}

/// 1541 → «1.541» (en inglés «1,541»).
String grouped(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(_en ? ',' : '.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Metros a kilómetros.
String km(int meters) {
  final v = meters / 1000;
  return '${_decimal(v.toStringAsFixed(v >= 100 ? 1 : 2))} km';
}

/// 185 → «3:05»
String clock(num seconds) {
  final s = seconds.round().clamp(0, 359999);
  final m = s ~/ 60;
  return '$m:${(s % 60).toString().padLeft(2, '0')}';
}

/// «1 seguidor», «12 seguidores»: [one] y [many] se escriben en español y se traducen con [tr].
String plural(int n, String one, String many) => '${compact(n)} ${tr(n == 1 ? one : many)}';

/// Enlace de perfil: dominio y ruta, sin https, www ni parámetros de seguimiento.
String prettyUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return value;
  final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
  final host = (uri?.host ?? '').replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
  if (uri == null || host.isEmpty) {
    return value.replaceFirst(RegExp(r'^https?://(www\.)?', caseSensitive: false), '');
  }
  var path = uri.path;
  if (path == '/' || path.isEmpty) {
    path = '';
  } else if (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return '$host$path';
}

String fileSize(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${_decimal((bytes / 1048576).toStringAsFixed(1))} MB';
}
