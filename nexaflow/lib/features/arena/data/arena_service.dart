import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/supabase_config.dart';
import '../domain/arena_models.dart';

class ArenaStorageService {
  static const String _profileKey = 'bostana_arena_profile_v1';

  Future<ArenaProfile> loadProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_profileKey);
      return ArenaProfile.fromJsonString(raw);
    } catch (_) {
      return ArenaProfile.defaults;
    }
  }

  Future<void> saveProfile(ArenaProfile profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileKey, jsonEncode(profile.toJson()));
    } catch (_) {}
  }

  static String pickRandomName(String catKey) {
    final cat = arenaNameCategories.firstWhere(
      (c) => c.key == catKey,
      orElse: () => arenaNameCategories.first,
    );
    return cat.names[Random().nextInt(cat.names.length)];
  }
}

class ArenaRealtimeService {
  RealtimeChannel? _lobbyChannel;
  RealtimeChannel? _matchChannel;
  bool _lobbySubscribed = false;
  bool _matchSubscribed = false;
  ArenaOpenRoom? _hostedRoom;

  final StreamController<List<ArenaOpenRoom>> _roomsController =
      StreamController<List<ArenaOpenRoom>>.broadcast();

  Stream<List<ArenaOpenRoom>> get roomsStream => _roomsController.stream;

  void Function(Map<String, dynamic> payload)? onRemoteState;
  void Function(Map<String, dynamic> payload)? onRemoteFire;

  Future<void> connectLobby() async {
    await disconnectLobby();
    try {
      final client = SupabaseConfig.client;
      _lobbyChannel = client.channel('bostana_arena_lobby_rt');
      _lobbyChannel!
          .onPresenceSync((_) {
            _emitPresenceRooms();
          })
          .subscribe((status, error) async {
            if (status == RealtimeSubscribeStatus.subscribed) {
              _lobbySubscribed = true;
              if (_hostedRoom != null) {
                await _lobbyChannel?.track(_hostedRoom!.toJson());
              }
              _emitPresenceRooms();
            }
          });
    } catch (_) {
      if (!_roomsController.isClosed) {
        _roomsController.add(const []);
      }
    }
  }

  void _emitPresenceRooms() {
    final ch = _lobbyChannel;
    if (ch == null || _roomsController.isClosed) return;
    final states = ch.presenceState();
    final map = <String, ArenaOpenRoom>{};
    for (final s in states) {
      for (final p in s.presences) {
        final raw = p.payload;
        if (raw['id'] != null) {
          final room = ArenaOpenRoom.fromJson(raw);
          map[room.id] = room;
        }
      }
    }
    if (_hostedRoom != null) {
      map[_hostedRoom!.id] = _hostedRoom!;
    }
    final list = map.values.toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    _roomsController.add(list);
  }

  Future<void> publishHostedRoom(ArenaOpenRoom room) async {
    _hostedRoom = room;
    if (_lobbyChannel != null && _lobbySubscribed) {
      try {
        await _lobbyChannel!.track(room.toJson());
      } catch (_) {}
    }
    _emitPresenceRooms();
  }

  Future<void> unpublishHostedRoom() async {
    _hostedRoom = null;
    if (_lobbyChannel != null && _lobbySubscribed) {
      try {
        await _lobbyChannel!.untrack();
      } catch (_) {}
    }
    _emitPresenceRooms();
  }

  Future<void> disconnectLobby() async {
    _lobbySubscribed = false;
    final ch = _lobbyChannel;
    _lobbyChannel = null;
    if (ch != null) {
      try {
        await SupabaseConfig.client.removeChannel(ch);
      } catch (_) {}
    }
  }

  Future<void> connectMatch(String roomId) async {
    await disconnectMatch();
    try {
      final client = SupabaseConfig.client;
      _matchChannel = client.channel('bostana_arena_match_$roomId');
      _matchChannel!
          .onBroadcast(
            event: 'state',
            callback: (payload) {
              onRemoteState?.call(payload);
            },
          )
          .onBroadcast(
            event: 'fire',
            callback: (payload) {
              onRemoteFire?.call(payload);
            },
          )
          .subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              _matchSubscribed = true;
            }
          });
    } catch (_) {}
  }

  Future<void> sendMatchBroadcast(
    String event,
    Map<String, dynamic> payload,
  ) async {
    final ch = _matchChannel;
    if (ch == null || !_matchSubscribed) return;
    try {
      await ch.sendBroadcastMessage(event: event, payload: payload);
    } catch (_) {}
  }

  Future<void> disconnectMatch() async {
    _matchSubscribed = false;
    final ch = _matchChannel;
    _matchChannel = null;
    if (ch != null) {
      try {
        await SupabaseConfig.client.removeChannel(ch);
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    await disconnectMatch();
    await disconnectLobby();
    if (!_roomsController.isClosed) {
      await _roomsController.close();
    }
  }

  static Future<bool> launchWebArena({
    required String playerName,
    int? stageIdx,
  }) async {
    final Uri uri;
    if (kIsWeb) {
      uri = Uri.base.resolve(
        'arena.html?name=${Uri.encodeComponent(playerName)}${stageIdx != null ? '&stage=$stageIdx' : ''}',
      );
    } else {
      uri = Uri.https('warehouse-beep.github.io', '/nexaflow/arena.html', {
        'name': playerName,
        if (stageIdx != null) 'stage': '$stageIdx',
      });
    }
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
