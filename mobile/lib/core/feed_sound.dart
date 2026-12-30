import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'audio.dart';

/// Música de las fotos y textos con canción en el feed: suena sola, en bucle, la de la última publicación que quedó a
/// la vista, y se calla al salir de la pantalla, al abrir otra pantalla o al pasar la app a segundo plano.
/// Arranca en silencio (el fragmento sigue sonando a volumen 0 para que el disco gire). El botón de sonido quita o
/// vuelve a poner el silencio en todas las publicaciones (se guarda en el teléfono).
class FeedSound extends ChangeNotifier with WidgetsBindingObserver {
  FeedSound._() {
    WidgetsBinding.instance.addObserver(this);
    SharedPreferences.getInstance().then((prefs) {
      _muted = prefs.getBool(_prefKey) ?? true;
      _prefsReady = true;
      notifyListeners();
      _sync();
    }).catchError((_) {
      _prefsReady = true;
      _sync();
    });
  }

  static final FeedSound instance = FeedSound._();
  static const _prefKey = 'feed_sound_muted_v2';

  bool _muted = true;
  bool _prefsReady = false;
  bool _foreground = true;

  /// Publicaciones a la vista con canción, de la que apareció antes a la última.
  final List<String> _visible = [];
  final Map<String, Song> _songs = {};

  bool get muted => _muted;

  double get _volume => _muted ? 0 : 1;

  void show(String key, Song song) {
    if (!song.available || song.audioUrl.isEmpty) return;
    songPlayer.prefetch(song);
    _songs[key] = song;
    if (_visible.isNotEmpty && _visible.last == key) {
      if (!_prefsReady) return;
      _sync();
      return;
    }
    _visible
      ..remove(key)
      ..add(key);
    _sync();
  }

  void hide(String key) {
    if (!_visible.remove(key)) return;
    _songs.remove(key);
    songPlayer.stop(key);
    _sync();
  }

  Future<void> toggleMute() async {
    _muted = !_muted;
    notifyListeners();
    if (_visible.isEmpty) {
      await _persist();
      return;
    }
    if (songPlayer.currentKey == _visible.last && songPlayer.playing) {
      await songPlayer.setVolume(_volume);
    } else {
      _sync();
    }
    await _persist();
  }

  /// Control de una publicación concreta: la hace sonar o silencia la música del feed.
  Future<void> toggleFor(String key, Song song) async {
    if (songPlayer.isPlaying(key) && !_muted) {
      await toggleMute();
      return;
    }
    if (!song.available || song.audioUrl.isEmpty) return;
    _songs[key] = song;
    _visible
      ..remove(key)
      ..add(key);
    if (_muted) {
      await toggleMute();
    } else {
      _sync();
    }
  }

  void _sync() {
    if (!_prefsReady || !_foreground || _visible.isEmpty) return;
    final key = _visible.last;
    final song = _songs[key];
    if (song == null) return;
    if (songPlayer.currentKey == key && songPlayer.playing) {
      songPlayer.setVolume(_volume);
      return;
    }
    songPlayer.play(key, song, clip: true, loop: true, volume: _volume);
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, _muted);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (!foreground) {
      for (final key in _visible) {
        songPlayer.stop(key);
      }
    } else {
      _sync();
    }
  }
}

final feedSound = FeedSound.instance;
