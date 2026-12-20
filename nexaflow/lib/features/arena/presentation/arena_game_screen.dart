import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../core/utils/feedback_service.dart';
import '../data/arena_audio_service.dart';
import '../data/arena_service.dart';
import '../domain/arena_models.dart';
import 'arena_painter.dart';

class ArenaGameScreen extends StatefulWidget {
  const ArenaGameScreen({
    super.key,
    required this.room,
    required this.playerName,
    required this.initialProfile,
    required this.storageService,
    required this.realtimeService,
    required this.onProfileUpdated,
  });

  final ArenaOpenRoom room;
  final String playerName;
  final ArenaProfile initialProfile;
  final ArenaStorageService storageService;
  final ArenaRealtimeService realtimeService;
  final ValueChanged<ArenaProfile> onProfileUpdated;

  @override
  State<ArenaGameScreen> createState() => _ArenaGameScreenState();
}

class _ArenaGameScreenState extends State<ArenaGameScreen>
    with SingleTickerProviderStateMixin {
  final math.Random _rng = math.Random();
  late final Ticker _ticker;
  final FocusNode _focusNode = FocusNode();
  final ArenaAudioService _audio = ArenaAudioService();
  bool _muted = false;
  bool _autoRotateFallback = true;

  late ArenaProfile _profile;
  late ArenaStage _stage;
  late String _peerId;

  Duration _lastTick = Duration.zero;
  double _elapsedSec = 0;
  double _timeRemaining = 180;
  bool _paused = false;
  bool _gameOver = false;
  String _endReason = '';
  int _lastGoldEarned = 0;
  int _rankGold = 0;
  int _killGold = 0;
  int _tacticalGold = 0;
  int _myRank = 1;

  double _cameraX = arenaWorldW / 2;
  double _cameraY = arenaWorldH / 2;
  double _shakeTime = 0;
  double _shakeMag = 0;
  double _pickupTimer = 2.0;
  double _airDropTimer = 11.0;
  double _scanRevealTimer = 0;
  double _hitMarkerTimer = 0;
  bool _hitMarkerKill = false;
  bool _scopeActive = false;
  int _playerHighKills = 0;
  int _playerStealthKills = 0;
  int _streakCount = 0;
  double _streakTimer = 0;
  double _hudSyncAcc = 0;
  double _netSyncAcc = 0;

  final List<ArenaFighter> _entities = [];
  final List<ArenaBullet> _bullets = [];
  final List<ArenaPickup> _pickups = [];
  final List<ArenaAirDrop> _airDrops = [];
  final List<ArenaDeployedPallet> _deployedPallets = [];
  final List<ArenaParticle> _particles = [];
  final List<ArenaFloatText> _floatTexts = [];
  final List<ArenaScanPulse> _scanPulses = [];
  final List<String> _killFeed = [];
  final Map<String, ArenaFighter> _remotePeers = {};
  late final List<ArenaMote> _motes;

  final Set<LogicalKeyboardKey> _keys = {};
  bool _mouseDown = false;
  Offset _mouseScreenPos = const Offset(480, 300);
  Offset _moveJoy = Offset.zero;
  bool _moveJoyActive = false;
  Offset _aimJoy = Offset.zero;
  bool _aimJoyActive = false;
  Size _viewportSize = const Size(960, 600);

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
    _stage = arenaStages[widget.room.stageIdx.clamp(0, arenaStages.length - 1)];
    _peerId = 'fl_${DateTime.now().millisecondsSinceEpoch}_${_rng.nextInt(999)}';
    _motes = List.generate(
      44,
      (_) => ArenaMote(
        x: _rng.nextDouble() * 1400,
        y: _rng.nextDouble() * 900,
        vx: -14 + _rng.nextDouble() * 28,
        vy: 16 + _rng.nextDouble() * 28,
        r: 1.1 + _rng.nextDouble() * 2.1,
        alpha: 0.14 + _rng.nextDouble() * 0.25,
      ),
    );

    _setupRealtime();
    _startMatch(_stage);

    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _ticker = createTicker(_onTick)..start();
  }

  void _setupRealtime() {
    widget.realtimeService.onRemoteState = (payload) {
      if (_gameOver || !mounted) return;
      final pid = payload['peerId']?.toString();
      if (pid == null || pid == _peerId) return;

      var remote = _remotePeers[pid];
      if (remote == null) {
        final skinId = payload['skinId']?.toString() ?? 'emerald';
        final skin = arenaSkinCatalog.firstWhere(
          (s) => s.id == skinId,
          orElse: () => arenaBotSkins.first,
        );
        remote = ArenaFighter(
          id: pid,
          name: payload['name']?.toString() ?? 'زميل',
          skin: skin,
          isPlayer: false,
          isRemote: true,
          x: (payload['x'] as num?)?.toDouble() ?? arenaWorldW / 2,
          y: (payload['y'] as num?)?.toDouble() ?? arenaWorldH / 2,
          lives: widget.room.lives,
          weapons: [
            arenaWeaponCatalog[0],
            arenaWeaponCatalog[3],
            arenaWeaponCatalog[5],
          ],
        );
        _remotePeers[pid] = remote;
        _entities.add(remote);
      }

      remote.x = (payload['x'] as num?)?.toDouble() ?? remote.x;
      remote.y = (payload['y'] as num?)?.toDouble() ?? remote.y;
      remote.angle = (payload['angle'] as num?)?.toDouble() ?? remote.angle;
      remote.hp = (payload['hp'] as num?)?.toDouble() ?? remote.hp;
      remote.shield = (payload['shield'] as num?)?.toDouble() ?? remote.shield;
      remote.lives = (payload['lives'] as num?)?.toInt() ?? remote.lives;
      remote.kills = (payload['kills'] as num?)?.toInt() ?? remote.kills;
      remote.deaths = (payload['deaths'] as num?)?.toInt() ?? remote.deaths;
      remote.score = (payload['score'] as num?)?.toInt() ?? remote.score;
      remote.alive = payload['alive'] as bool? ?? true;
      remote.eliminated = payload['eliminated'] as bool? ?? false;
      remote.elevation = (payload['elevation'] as num?)?.toInt() ?? 0;
      remote.crouching = payload['crouching'] as bool? ?? false;
      remote.hidden = payload['hidden'] as bool? ?? false;
      remote.wpnIdx = ((payload['wpnIdx'] as num?)?.toInt() ?? 0).clamp(0, 2);
      remote.lastRemoteSeen = _elapsedSec;
    };

    widget.realtimeService.onRemoteFire = (payload) {
      if (_gameOver || !mounted) return;
      final pid = payload['peerId']?.toString();
      if (pid == null || pid == _peerId) return;
      final wpnId = payload['wpnId']?.toString() ?? 'mp5';
      final w = arenaWeaponCatalog.firstWhere(
        (x) => x.id == wpnId,
        orElse: () => arenaWeaponCatalog.first,
      );
      final bx = (payload['x'] as num?)?.toDouble() ?? 0;
      final by = (payload['y'] as num?)?.toDouble() ?? 0;
      final ang = (payload['angle'] as num?)?.toDouble() ?? 0;
      final elev = (payload['elevation'] as num?)?.toInt() ?? 0;
      _bullets.add(
        ArenaBullet(
          x: bx,
          y: by,
          px: bx,
          py: by,
          vx: math.cos(ang) * w.speed,
          vy: math.sin(ang) * w.speed,
          dmg: w.dmg,
          armorPierce: w.armorPierce,
          ownerId: pid,
          elevation: elev,
          color: w.color,
          maxDist: w.range,
          slot: w.slot,
        ),
      );
    };

    widget.realtimeService.connectMatch(widget.room.id);
  }

  ArenaWeapon _equippedWeapon(int slot) {
    final id = _profile.equippedSlots.length > slot
        ? _profile.equippedSlots[slot]
        : '';
    return arenaWeaponCatalog.firstWhere(
      (w) => w.id == id && w.slot == slot,
      orElse: () => arenaWeaponCatalog.firstWhere((w) => w.slot == slot),
    );
  }

  ArenaSkin _equippedSkin() {
    return arenaSkinCatalog.firstWhere(
      (s) => s.id == _profile.equippedSkin,
      orElse: () => arenaSkinCatalog.first,
    );
  }

  bool _hasGear(String id) => _profile.ownedGear.contains(id);
  bool _hasWarehouse(String id) => _profile.ownedWarehouse.contains(id);

  void _startMatch(ArenaStage stage) {
    _stage = stage;
    _paused = false;
    _gameOver = false;
    _endReason = '';
    _timeRemaining = widget.room.durationSec.toDouble();
    _pickupTimer = 2.0;
    _airDropTimer = 11.0;
    _scanRevealTimer = 0;
    _hitMarkerTimer = 0;
    _scopeActive = false;
    _playerHighKills = 0;
    _playerStealthKills = 0;
    _streakCount = 0;
    _streakTimer = 0;

    _entities.clear();
    _remotePeers.clear();
    _bullets.clear();
    _pickups.clear();
    _airDrops.clear();
    _deployedPallets.clear();
    _particles.clear();
    _floatTexts.clear();
    _scanPulses.clear();
    _killFeed.clear();

    final cat = arenaNameCategories.firstWhere(
      (c) => c.key == widget.room.categoryKey,
      orElse: () => arenaNameCategories.first,
    );
    final namesPool = [...cat.names.where((n) => n != widget.playerName)]
      ..shuffle(_rng);
    final spawns = [...arenaSpawnPoints]..shuffle(_rng);

    final playerWeapons = [
      _equippedWeapon(0),
      _equippedWeapon(1),
      _equippedWeapon(2),
    ];

    final me = ArenaFighter(
      id: _peerId,
      name: widget.playerName,
      skin: _equippedSkin(),
      isPlayer: true,
      isRemote: false,
      x: spawns.first.dx,
      y: spawns.first.dy,
      lives: widget.room.lives,
      weapons: playerWeapons,
      shield: _hasGear('armor') ? 35 : 0,
      palletCharges: _hasWarehouse('pallet_drop') ? 3 : 0,
      medkitCharges: _hasWarehouse('medkit') ? 2 : 0,
    );
    _entities.add(me);

    final botWeapons = [
      arenaWeaponCatalog[0],
      arenaWeaponCatalog[3],
      arenaWeaponCatalog[5],
    ];
    final botCount = widget.room.botCount.clamp(0, 9);
    for (int i = 0; i < botCount; i++) {
      final sp = spawns[(i + 1) % spawns.length];
      _entities.add(
        ArenaFighter(
          id: 'bot_$i',
          name: namesPool[i % namesPool.length],
          skin: arenaBotSkins[i % arenaBotSkins.length],
          isPlayer: false,
          isRemote: false,
          x: sp.dx,
          y: sp.dy,
          lives: widget.room.lives,
          weapons: botWeapons,
          strafeDir: _rng.nextBool() ? 1 : -1,
        ),
      );
    }
    if (botCount == 0) {
      _addKillFeed('غرفة بدون كمبيوتر — بانتظار دخول الزملاء...');
    }

    _spawnPickup('gold');
    _spawnPickup('gold');
    _spawnPickup('star');
    _spawnPickup('health');
    _spawnPickup('shield');
    _spawnPickup('speed');

    _cameraX = me.x;
    _cameraY = me.y;
    setState(() {});
  }

  ArenaFighter? get _player => _entities.isNotEmpty ? _entities.first : null;

  void _onTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dt = ((elapsed - _lastTick).inMicroseconds / 1000000.0).clamp(0.001, 0.05);
    _lastTick = elapsed;

    if (!_paused && !_gameOver) {
      _elapsedSec += dt;
      _updateSimulation(dt);
    }
  }

  void _updateSimulation(double dt) {
    _timeRemaining -= dt;
    if (_timeRemaining <= 0) {
      _timeRemaining = 0;
      _endMatch('انتهى وقت الجولة — الفوز للأعلى نقاطاً');
      return;
    }

    if (_streakTimer > 0) {
      _streakTimer -= dt;
      if (_streakTimer <= 0) _streakCount = 0;
    }
    if (_shakeTime > 0) _shakeTime = math.max(0.0, _shakeTime - dt);
    if (_scanRevealTimer > 0) {
      _scanRevealTimer = math.max(0.0, _scanRevealTimer - dt);
    }
    if (_hitMarkerTimer > 0) _hitMarkerTimer = math.max(0.0, _hitMarkerTimer - dt);

    // Update ambient motes
    for (final m in _motes) {
      switch (_stage.ambientKind) {
        case 'blizzard':
          m.x += -55 * dt;
          m.y += 155 * dt;
        case 'frost':
          m.x += math.sin(m.y * 0.02) * 24 * dt;
          m.y += 48 * dt;
        case 'steam':
          m.x += m.vx * 0.8 * dt;
          m.y -= (18 + m.r * 9) * dt;
          if (m.y < -20) m.y = _viewportSize.height + 15;
        case 'sparks':
          m.x += m.vx * 3.0 * dt;
          m.y += (62 + m.r * 20) * dt;
        default:
          m.x += m.vx * dt;
          m.y += m.vy * dt;
      }
      if (m.y > _viewportSize.height + 20) {
        m.y = -10;
        m.x = _rng.nextDouble() * _viewportSize.width;
      }
      if (m.x < -20) m.x = _viewportSize.width + 10;
      if (m.x > _viewportSize.width + 20) m.x = -10;
    }

    _pickupTimer -= dt;
    if (_pickupTimer <= 0) {
      _spawnPickup();
      _pickupTimer = 3.8;
    }

    _airDropTimer -= dt;
    if (_airDropTimer <= 0) {
      _spawnAirDrop();
      _airDropTimer = 22 + _rng.nextDouble() * 6;
    }

    for (int i = _airDrops.length - 1; i >= 0; i--) {
      final ad = _airDrops[i];
      ad.pulse += dt * 4.5;
      if (!ad.landed) {
        ad.altitude = math.max(0.0, ad.altitude - dt * 0.36);
        if (ad.altitude <= 0) {
          ad.landed = true;
          _spawnParticles(ad.x, ad.y, const Color(0xFFFBBF24), 14, 175);
          _shakeTime = math.max(_shakeTime, 0.14);
          _shakeMag = math.max(_shakeMag, 4.0);
        }
      } else {
        ad.life -= dt;
        if (ad.life <= 0) _airDrops.removeAt(i);
      }
    }

    for (int i = _deployedPallets.length - 1; i >= 0; i--) {
      _deployedPallets[i].life -= dt;
      if (_deployedPallets[i].life <= 0 || _deployedPallets[i].hp <= 0) {
        _deployedPallets.removeAt(i);
      }
    }

    for (int i = _scanPulses.length - 1; i >= 0; i--) {
      final sp = _scanPulses[i];
      sp.r += dt * 1500;
      sp.life -= dt;
      if (sp.life <= 0 || sp.r >= sp.maxR) _scanPulses.removeAt(i);
    }

    // Update fighters
    for (final ent in _entities) {
      if (ent.eliminated) continue;
      if (ent.isRemote) {
        if (_elapsedSec - ent.lastRemoteSeen > 6.0) {
          ent.alive = false;
        }
        continue;
      }

      if (!ent.alive) {
        ent.respawnTimer -= dt;
        if (ent.respawnTimer <= 0) {
          final sp = _findSafeSpawn();
          ent.x = sp.dx;
          ent.y = sp.dy;
          ent.hp = ent.maxHp;
          ent.shield = (ent.isPlayer && _hasGear('armor')) ? 35 : 0;
          ent.alive = true;
          ent.invulnTimer = 1.8;
          ent.crouching = false;
          ent.elevation = 0;
          ent.towerIdx = -1;
          ent.forkliftTimer = 0;
          ent.ammo = ent.weapons.map((w) => w.mag).toList();
          ent.reloadTimer = 0;
          _spawnParticles(ent.x, ent.y, const Color(0xFF6EE7B7), 10, 140);
        }
        continue;
      }

      if (ent.invulnTimer > 0) ent.invulnTimer = math.max(0.0, ent.invulnTimer - dt);
      if (ent.speedBoostTimer > 0) {
        ent.speedBoostTimer = math.max(0.0, ent.speedBoostTimer - dt);
      }
      if (ent.fireCd > 0) ent.fireCd = math.max(0.0, ent.fireCd - dt);
      if (ent.dashCd > 0) ent.dashCd = math.max(0.0, ent.dashCd - dt);
      if (ent.hitFlash > 0) ent.hitFlash = math.max(0.0, ent.hitFlash - dt);
      if (ent.muzzleFlash > 0) ent.muzzleFlash = math.max(0.0, ent.muzzleFlash - dt);
      if (ent.revealedTimer > 0) {
        ent.revealedTimer = math.max(0.0, ent.revealedTimer - dt);
      }
      if (ent.forkliftTimer > 0) {
        ent.forkliftTimer = math.max(0.0, ent.forkliftTimer - dt);
      }
      if (ent.forkliftCd > 0) ent.forkliftCd = math.max(0.0, ent.forkliftCd - dt);
      if (ent.scannerCd > 0) ent.scannerCd = math.max(0.0, ent.scannerCd - dt);
      if (ent.damageBoostTimer > 0) {
        ent.damageBoostTimer = math.max(0.0, ent.damageBoostTimer - dt);
      }
      if (ent.ramCd > 0) ent.ramCd = math.max(0.0, ent.ramCd - dt);

      if (ent.reloadTimer > 0) {
        ent.reloadTimer -= dt;
        if (ent.reloadTimer <= 0) {
          ent.reloadTimer = 0;
          ent.ammo[ent.wpnIdx] = ent.weapons[ent.wpnIdx].mag;
        }
      }

      if (ent.dashTimer > 0) {
        ent.dashTimer -= dt;
        ent.x += ent.dashVx * dt;
        ent.y += ent.dashVy * dt;
      } else if (ent.isPlayer) {
        double mx = 0;
        double my = 0;
        if (_keys.contains(LogicalKeyboardKey.keyW) ||
            _keys.contains(LogicalKeyboardKey.arrowUp)) {
          my -= 1;
        }
        if (_keys.contains(LogicalKeyboardKey.keyS) ||
            _keys.contains(LogicalKeyboardKey.arrowDown)) {
          my += 1;
        }
        if (_keys.contains(LogicalKeyboardKey.keyA) ||
            _keys.contains(LogicalKeyboardKey.arrowLeft)) {
          mx -= 1;
        }
        if (_keys.contains(LogicalKeyboardKey.keyD) ||
            _keys.contains(LogicalKeyboardKey.arrowRight)) {
          mx += 1;
        }
        if (_moveJoyActive) {
          mx = _moveJoy.dx;
          my = _moveJoy.dy;
        }

        final mag = math.sqrt(mx * mx + my * my);
        final gearBoost = _hasGear('boots') ? 1.18 : 1.0;
        final crouchSlow = ent.crouching ? 0.65 : 1.0;
        final forkMult = ent.forkliftTimer > 0 ? 1.52 : 1.0;
        final spd = 285 *
            gearBoost *
            crouchSlow *
            forkMult *
            (ent.speedBoostTimer > 0 ? 1.35 : 1.0);
        final targetVx = mag > 0.05 ? (mx / math.max(1.0, mag)) * spd : 0.0;
        final targetVy = mag > 0.05 ? (my / math.max(1.0, mag)) * spd : 0.0;

        final ice = _stage.iceFactor * (ent.elevation == 0 ? 1.0 : 0.0);
        if (ice > 0) {
          final glide = 1 - math.exp(-(6.8 - ice * 3.4) * dt);
          ent.vx += (targetVx - ent.vx) * glide;
          ent.vy += (targetVy - ent.vy) * glide;
        } else {
          ent.vx = targetVx;
          ent.vy = targetVy;
        }
        ent.x += ent.vx * dt;
        ent.y += ent.vy * dt;

        if (_aimJoyActive && _aimJoy.distance > 0.25) {
          ent.angle = math.atan2(_aimJoy.dy, _aimJoy.dx);
          _fireWeapon(ent);
        } else {
          final wmx = _cameraX - _viewportSize.width / 2 + _mouseScreenPos.dx;
          final wmy = _cameraY - _viewportSize.height / 2 + _mouseScreenPos.dy;
          ent.angle = math.atan2(wmy - ent.y, wmx - ent.x);
          if (_mouseDown || _keys.contains(LogicalKeyboardKey.space)) {
            _fireWeapon(ent);
          }
        }
      } else {
        _updateBot(ent, dt);
      }

      // Conveyor belt push on ground
      if (ent.elevation == 0 && _stage.belts.isNotEmpty) {
        for (final bt in _stage.belts) {
          if (bt.rect.contains(Offset(ent.x, ent.y))) {
            ent.x += bt.vx * dt;
            ent.y += bt.vy * dt;
          }
        }
      }

      // Forklift ramming
      if (ent.forkliftTimer > 0 && ent.ramCd <= 0) {
        for (final other in _entities) {
          if (other.id == ent.id ||
              !other.alive ||
              other.eliminated ||
              other.elevation == 1) {
            continue;
          }
          if (_dist(ent.x, ent.y, other.x, other.y) < ent.r + other.r + 18) {
            final ang = math.atan2(other.y - ent.y, other.x - ent.x);
            other.x += math.cos(ang) * 44;
            other.y += math.sin(ang) * 44;
            _resolveBounds(other);
            _applyDamage(other, 42, ent.id, 0, 0.5, 99);
            _spawnParticles(other.x, other.y, const Color(0xFFFBBF24), 12, 200);
            ent.ramCd = 0.65;
            break;
          }
        }
      }

      _resolveBounds(ent);

      final inBush = _isInsideStealthZone(ent.x, ent.y);
      final nearCov = ent.crouching && _isNearCover(ent.x, ent.y);
      ent.hidden = (inBush || nearCov) && ent.elevation == 0 && ent.revealedTimer <= 0;

      // Air-drop pickup
      if (ent.elevation == 0) {
        for (int i = _airDrops.length - 1; i >= 0; i--) {
          final ad = _airDrops[i];
          if (ad.landed && _dist(ent.x, ent.y, ad.x, ad.y) < ent.r + 28) {
            _openAirDropGift(ent);
            _airDrops.removeAt(i);
          }
        }
      }

      // Ground pickups
      if (ent.elevation == 0) {
        for (int i = _pickups.length - 1; i >= 0; i--) {
          final pk = _pickups[i];
          if (_dist(ent.x, ent.y, pk.x, pk.y) < ent.r + 18) {
            if (pk.type == 'health') {
              if (ent.hp >= ent.maxHp) continue;
              ent.hp = math.min(ent.maxHp, ent.hp + 45);
              if (ent.isPlayer) {
                _addFloatText(pk.x, pk.y - 12, '+45 صحة', const Color(0xFF6EE7B7));
              }
            } else if (pk.type == 'shield') {
              ent.shield = math.min(90.0, ent.shield + 60);
              if (ent.isPlayer) {
                _addFloatText(pk.x, pk.y - 12, '+60 درع', const Color(0xFF7DD3FC));
              }
            } else if (pk.type == 'gold') {
              if (ent.isPlayer) {
                _profile = _profile.copyWith(coins: _profile.coins + 20);
                _saveProfile();
                _addFloatText(pk.x, pk.y - 12, '+20 ذهب', const Color(0xFFFBBF24));
              }
              ent.score += 40;
            } else if (pk.type == 'star') {
              ent.score += 55;
              if (ent.isPlayer) {
                _addFloatText(pk.x, pk.y - 12, '+55 نقطة', const Color(0xFFFCD34D));
              }
            } else if (pk.type == 'speed') {
              ent.speedBoostTimer = 5.0;
              if (ent.isPlayer) {
                _addFloatText(pk.x, pk.y - 12, 'سرعة خارقة!', const Color(0xFFC4B5FD));
              }
            }
            _spawnParticles(pk.x, pk.y, const Color(0xFFFDE047), 6, 100);
            if (ent.isPlayer) _audio.playPickup();
            _pickups.removeAt(i);
          }
        }
      }
    }

    // Bullets update
    for (int i = _bullets.length - 1; i >= 0; i--) {
      final b = _bullets[i];
      b.px = b.x;
      b.py = b.y;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      b.traveled += math.sqrt(b.vx * b.vx + b.vy * b.vy) * dt;

      if (b.traveled > b.maxDist ||
          b.x < arenaWall ||
          b.x > arenaWorldW - arenaWall ||
          b.y < arenaWall ||
          b.y > arenaWorldH - arenaWall) {
        _bullets.removeAt(i);
        continue;
      }

      bool hitObs = false;
      for (final o in _stage.obstacles) {
        if (b.elevation == 1 && o.low) continue;
        if (o.rect.contains(Offset(b.x, b.y))) {
          _spawnParticles(b.x, b.y, const Color(0xFFCBD5E1), 4, 100);
          hitObs = true;
          break;
        }
      }
      if (!hitObs && b.elevation == 0) {
        for (final pCover in _deployedPallets) {
          if (pCover.rect.contains(Offset(b.x, b.y))) {
            pCover.hp -= b.dmg * 0.6;
            _spawnParticles(b.x, b.y, const Color(0xFF93C5FD), 4, 100);
            hitObs = true;
            break;
          }
        }
      }
      if (hitObs) {
        _bullets.removeAt(i);
        continue;
      }

      bool hit = false;
      for (final ent in _entities) {
        if (ent.id == b.ownerId || !ent.alive || ent.eliminated) continue;
        if (_dist(b.x, b.y, ent.x, ent.y) < ent.r + 5) {
          _applyDamage(ent, b.dmg, b.ownerId, b.elevation, b.armorPierce, b.slot);
          hit = true;
          break;
        }
      }
      if (hit) _bullets.removeAt(i);
    }

    for (int i = _particles.length - 1; i >= 0; i--) {
      final pt = _particles[i];
      pt.x += pt.vx * dt;
      pt.y += pt.vy * dt;
      pt.vx *= 0.92;
      pt.vy *= 0.92;
      pt.life -= dt;
      if (pt.life <= 0) _particles.removeAt(i);
    }
    for (int i = _floatTexts.length - 1; i >= 0; i--) {
      final ft = _floatTexts[i];
      ft.y -= 40 * dt;
      ft.life -= dt;
      if (ft.life <= 0) _floatTexts.removeAt(i);
    }
    for (final pk in _pickups) {
      pk.bob += dt * 3.4;
    }

    final me = _player;
    if (me != null) {
      final camTarget = (!me.eliminated && me.alive)
          ? me
          : (_entities.firstWhere((e) => e.alive && !e.eliminated, orElse: () => me));
      double tx = camTarget.x;
      double ty = camTarget.y;
      if (camTarget.isPlayer && (_scopeActive || camTarget.elevation == 1)) {
        final reach = _scopeActive ? (_hasGear('optic') ? 420.0 : 300.0) : 130.0;
        tx += math.cos(camTarget.angle) * reach;
        ty += math.sin(camTarget.angle) * reach;
      }
      final lerp = 1 - math.exp(-7 * dt);
      _cameraX += (tx - _cameraX) * lerp;
      _cameraY += (ty - _cameraY) * lerp;
      _cameraX = _cameraX.clamp(
        math.min(arenaWorldW / 2, _viewportSize.width / 2),
        math.max(arenaWorldW / 2, arenaWorldW - _viewportSize.width / 2),
      );
      _cameraY = _cameraY.clamp(
        math.min(arenaWorldH / 2, _viewportSize.height / 2),
        math.max(arenaWorldH / 2, arenaWorldH - _viewportSize.height / 2),
      );

      // Sync state across teammates via Supabase Realtime Broadcast
      _netSyncAcc += dt;
      if (_netSyncAcc >= 0.1) {
        _netSyncAcc = 0;
        widget.realtimeService.sendMatchBroadcast('state', {
          'peerId': _peerId,
          'name': me.name,
          'skinId': me.skin.id,
          'x': me.x,
          'y': me.y,
          'angle': me.angle,
          'hp': me.hp,
          'shield': me.shield,
          'lives': me.lives,
          'kills': me.kills,
          'deaths': me.deaths,
          'score': me.score,
          'alive': me.alive,
          'eliminated': me.eliminated,
          'elevation': me.elevation,
          'crouching': me.crouching,
          'hidden': me.hidden,
          'wpnIdx': me.wpnIdx,
        });
      }
    }

    _hudSyncAcc += dt;
    if (_hudSyncAcc >= 0.03) {
      _hudSyncAcc = 0;
      if (mounted) setState(() {});
    }
  }

  void _updateBot(ArenaFighter bot, double dt) {
    final speedMult = widget.room.difficulty == 'hard'
        ? 1.0
        : (widget.room.difficulty == 'easy' ? 0.58 : 0.80);
    final aimNoise = widget.room.difficulty == 'hard'
        ? 0.05
        : (widget.room.difficulty == 'easy' ? 0.30 : 0.14);
    final reactRate = widget.room.difficulty == 'hard'
        ? 0.65
        : (widget.room.difficulty == 'easy' ? 0.06 : 0.20);
    final extraBotDelay = widget.room.difficulty == 'hard'
        ? 0.0
        : (widget.room.difficulty == 'easy' ? 0.28 : 0.10);

    ArenaFighter? nearestEnemy;
    double nearestDist = 99999;
    for (final other in _entities) {
      if (other.id == bot.id || !other.alive || other.eliminated) continue;
      final d = _dist(bot.x, bot.y, other.x, other.y);
      final maxSee = other.hidden ? 110.0 : 99999.0;
      if (d < nearestDist && d < maxSee) {
        nearestDist = d;
        nearestEnemy = other;
      }
    }

    double moveX = 0;
    double moveY = 0;
    if (nearestEnemy != null) {
      final toX = (nearestEnemy.x - bot.x) / math.max(1.0, nearestDist);
      final toY = (nearestEnemy.y - bot.y) / math.max(1.0, nearestDist);
      bot.angle = math.atan2(toY, toX) + (_rng.nextDouble() - 0.5) * aimNoise;

      bot.strafeTimer -= dt;
      if (bot.strafeTimer <= 0) {
        bot.strafeDir = -bot.strafeDir;
        bot.strafeTimer = 0.8 + _rng.nextDouble() * 1.4;
      }

      if (nearestDist < 720 &&
          !_lineBlocked(bot.x, bot.y, nearestEnemy.x, nearestEnemy.y, bot.elevation == 1)) {
        final perpX = -toY * bot.strafeDir;
        final perpY = toX * bot.strafeDir;
        if (nearestDist > 340) {
          moveX = toX * 0.65 + perpX * 0.5;
          moveY = toY * 0.65 + perpY * 0.5;
        } else if (nearestDist < 160) {
          moveX = -toX * 0.6 + perpX * 0.6;
          moveY = -toY * 0.6 + perpY * 0.6;
        } else {
          moveX = perpX;
          moveY = perpY;
        }
        if (bot.ammo[bot.wpnIdx] == 0) {
          _startReload(bot);
        } else if (bot.fireCd <= 0 && _rng.nextDouble() < reactRate) {
          _fireWeapon(bot);
          bot.fireCd += extraBotDelay;
        }
      } else {
        bot.wanderTimer -= dt;
        if (bot.wanderTimer <= 0) {
          bot.wanderAngle =
              math.atan2(toY, toX) + (_rng.nextDouble() - 0.5) * 1.1;
          bot.wanderTimer = 0.6 + _rng.nextDouble() * 0.5;
        }
        moveX = math.cos(bot.wanderAngle);
        moveY = math.sin(bot.wanderAngle);
      }
    } else {
      bot.wanderTimer -= dt;
      if (bot.wanderTimer <= 0) {
        bot.wanderAngle = _rng.nextDouble() * math.pi * 2;
        bot.wanderTimer = 1.4;
      }
      moveX = math.cos(bot.wanderAngle);
      moveY = math.sin(bot.wanderAngle);
    }

    final mag = math.max(1.0, math.sqrt(moveX * moveX + moveY * moveY));
    final spd = 248 * speedMult * (bot.speedBoostTimer > 0 ? 1.32 : 1.0);
    bot.x += (moveX / mag) * spd * dt;
    bot.y += (moveY / mag) * spd * dt;
  }

  void _fireWeapon(ArenaFighter ent) {
    if (!ent.alive || ent.eliminated || ent.fireCd > 0 || ent.reloadTimer > 0) {
      return;
    }
    final w = ent.weapons[ent.wpnIdx];
    if (ent.ammo[ent.wpnIdx] <= 0) {
      _startReload(ent);
      return;
    }
    ent.ammo[ent.wpnIdx]--;
    ent.fireCd = w.rate;
    ent.muzzleFlash = 0.08;
    if (!w.suppressed) ent.revealedTimer = 1.8;

    double dmg = w.dmg;
    if (ent.elevation == 1) {
      dmg *= 1.25;
      if (ent.isPlayer && _hasGear('optic')) dmg *= 1.15;
    }
    if (ent.damageBoostTimer > 0) dmg *= 1.45;

    final muzzleX = ent.x + math.cos(ent.angle) * (ent.r + 14);
    final muzzleY = ent.y + math.sin(ent.angle) * (ent.r + 14);

    for (int i = 0; i < w.pellets; i++) {
      final a = ent.angle + (_rng.nextDouble() - 0.5) * w.spread;
      _bullets.add(
        ArenaBullet(
          x: muzzleX,
          y: muzzleY,
          px: muzzleX,
          py: muzzleY,
          vx: math.cos(a) * w.speed,
          vy: math.sin(a) * w.speed,
          dmg: dmg,
          armorPierce: w.armorPierce,
          ownerId: ent.id,
          elevation: ent.elevation,
          color: w.color,
          maxDist: w.range,
          slot: w.slot,
        ),
      );
    }

    if (ent.isPlayer) {
      _audio.playShot(w.slot, suppressed: w.suppressed);
      widget.realtimeService.sendMatchBroadcast('fire', {
        'peerId': _peerId,
        'wpnId': w.id,
        'x': muzzleX,
        'y': muzzleY,
        'angle': ent.angle,
        'elevation': ent.elevation,
      });
    }

    if (ent.ammo[ent.wpnIdx] == 0) _startReload(ent);
  }

  void _startReload(ArenaFighter ent) {
    final w = ent.weapons[ent.wpnIdx];
    if (ent.reloadTimer > 0 || ent.ammo[ent.wpnIdx] >= w.mag) return;
    ent.reloadTimer = w.reload;
    if (ent.isPlayer) {
      _audio.playReload();
      _addFloatText(ent.x, ent.y - 26, 'جاري التعبئة...', const Color(0xFFCBD5E1));
    }
  }

  void _applyDamage(
    ArenaFighter target,
    double dmg,
    String attackerId,
    int shooterElevation,
    double armorPierce,
    int slot,
  ) {
    if (!target.alive || target.eliminated || target.invulnTimer > 0) return;

    double effectiveDmg = dmg;
    if (target.isPlayer && _hasWarehouse('safety_vest')) effectiveDmg *= 0.8;

    if (target.shield > 0) {
      final shieldUse = math.min(target.shield, effectiveDmg * (1 - armorPierce));
      target.shield -= shieldUse;
      effectiveDmg -= shieldUse;
    }

    target.hp -= effectiveDmg;
    target.hitFlash = 0.14;
    _spawnParticles(target.x, target.y, const Color(0xFFF87171), 5, 130);

    if (attackerId == _peerId) {
      _hitMarkerTimer = 0.14;
      _hitMarkerKill = target.hp <= 0;
      _audio.playHit(isKill: target.hp <= 0);
    }

    if (target.hp <= 0) {
      target.hp = 0;
      target.alive = false;
      target.deaths++;
      target.lives--;
      target.crouching = false;
      target.elevation = 0;
      target.towerIdx = -1;
      target.forkliftTimer = 0;

      ArenaFighter? attacker;
      for (final e in _entities) {
        if (e.id == attackerId) {
          attacker = e;
          break;
        }
      }
      if (attacker != null && attacker.id != target.id) {
        attacker.kills++;
        attacker.score += 100;
        if (attacker.isPlayer) {
          FeedbackService.onSuccess();
          if (shooterElevation == 1) _playerHighKills++;
          if (attacker.hidden) _playerStealthKills++;
          _streakCount++;
          _streakTimer = 5.0;
          if (_streakCount >= 2) attacker.score += _streakCount * 25;
        }
        _addKillFeed('${attacker.name} أقصى ${target.name}');
      }

      if (target.lives <= 0) {
        target.eliminated = true;
        _addKillFeed('${target.name} خرج نهائياً!');
      } else {
        target.respawnTimer = 2.8;
      }

      final active = _entities.where((e) => !e.eliminated).toList();
      if (_entities.length >= 2 && active.length <= 1) {
        _endMatch(
          active.length == 1
              ? 'الصامد الأخير في الساحة: ${active.first.name}'
              : 'انتهت المواجهة',
        );
      }
    }
  }

  void _endMatch(String reason) {
    if (_gameOver) return;
    _gameOver = true;
    _endReason = reason;
    _scopeActive = false;
    _mouseDown = false;

    final sorted = [..._entities]..sort((a, b) {
        if (a.eliminated != b.eliminated) return a.eliminated ? 1 : -1;
        if (b.score != a.score) return b.score.compareTo(a.score);
        if (b.kills != a.kills) return b.kills.compareTo(a.kills);
        return a.deaths.compareTo(b.deaths);
      });

    final me = _player;
    _myRank = me != null ? (sorted.indexOf(me) + 1) : 1;
    _rankGold = _myRank == 1
        ? 250
        : (_myRank == 2 ? 140 : (_myRank == 3 ? 90 : 50));
    _killGold = (me?.kills ?? 0) * 25;
    _tacticalGold = (_playerHighKills + _playerStealthKills) * 15;
    _lastGoldEarned = _rankGold + _killGold + _tacticalGold;

    _profile = _profile.copyWith(
      coins: _profile.coins + _lastGoldEarned,
      wins: _myRank == 1 ? _profile.wins + 1 : _profile.wins,
      matches: _profile.matches + 1,
      bestScore: math.max(_profile.bestScore, me?.score ?? 0),
    );
    _saveProfile();
    FeedbackService.onCelebration();
    if (mounted) setState(() {});
  }

  void _saveProfile() {
    widget.storageService.saveProfile(_profile);
    widget.onProfileUpdated(_profile);
  }

  void _resolveBounds(ArenaFighter ent) {
    ent.x = ent.x.clamp(arenaWall + ent.r, arenaWorldW - arenaWall - ent.r);
    ent.y = ent.y.clamp(arenaWall + ent.r, arenaWorldH - arenaWall - ent.r);

    if (ent.elevation == 1 && ent.towerIdx >= 0 && ent.towerIdx < _stage.towers.length) {
      final t = _stage.towers[ent.towerIdx];
      ent.x = ent.x.clamp(t.x + ent.r, t.x + t.w - ent.r);
      ent.y = ent.y.clamp(t.y + ent.r, t.y + t.h - ent.r);
      return;
    }

    final blockers = [
      ..._stage.obstacles.map((o) => o.rect),
      ..._deployedPallets.map((p) => p.rect),
      ..._stage.towers.map((t) => t.rect),
    ];
    for (final rect in blockers) {
      final nx = ent.x.clamp(rect.left, rect.right);
      final ny = ent.y.clamp(rect.top, rect.bottom);
      final dx = ent.x - nx;
      final dy = ent.y - ny;
      final dSq = dx * dx + dy * dy;
      if (dSq < ent.r * ent.r) {
        if (dSq > 0.0001) {
          final d = math.sqrt(dSq);
          ent.x += (dx / d) * (ent.r - d);
          ent.y += (dy / d) * (ent.r - d);
        } else {
          ent.x = rect.left - ent.r;
        }
      }
    }
  }

  Offset _findSafeSpawn() {
    Offset best = arenaSpawnPoints.first;
    double bestScore = -1;
    for (final sp in arenaSpawnPoints) {
      double minD = 99999;
      for (final e in _entities) {
        if (e.alive && !e.eliminated) {
          minD = math.min(minD, _dist(sp.dx, sp.dy, e.x, e.y));
        }
      }
      final sc = minD + _rng.nextDouble() * 60;
      if (sc > bestScore) {
        bestScore = sc;
        best = sp;
      }
    }
    return best;
  }

  bool _pointBlocked(double x, double y, double pad) {
    if (x < arenaWall + pad ||
        x > arenaWorldW - arenaWall - pad ||
        y < arenaWall + pad ||
        y > arenaWorldH - arenaWall - pad) {
      return true;
    }
    for (final o in _stage.obstacles) {
      if (o.rect.inflate(pad).contains(Offset(x, y))) return true;
    }
    for (final t in _stage.towers) {
      if (t.rect.inflate(pad).contains(Offset(x, y))) return true;
    }
    return false;
  }

  bool _lineBlocked(double x1, double y1, double x2, double y2, bool highShooter) {
    final steps = (_dist(x1, y1, x2, y2) / 36).ceil().clamp(1, 50);
    for (int i = 1; i < steps; i++) {
      final t = i / steps;
      final pt = Offset(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t);
      for (final o in _stage.obstacles) {
        if (highShooter && o.low) continue;
        if (o.rect.contains(pt)) return true;
      }
    }
    return false;
  }

  bool _isInsideStealthZone(double x, double y) {
    for (final z in _stage.stealthZones) {
      if (_dist(x, y, z.x, z.y) <= z.r) return true;
    }
    return false;
  }

  bool _isNearCover(double x, double y) {
    for (final o in _stage.obstacles) {
      if (o.rect.inflate(36).contains(Offset(x, y))) return true;
    }
    return false;
  }

  void _tryToggleClimb() {
    final me = _player;
    if (me == null || !me.alive || me.eliminated) return;
    if (me.elevation == 1) {
      final t = _stage.towers[me.towerIdx];
      final ld = t.ladders.first;
      me.elevation = 0;
      me.towerIdx = -1;
      const off = 32.0;
      if (ld.side == 'top') {
        me.x = ld.x;
        me.y = ld.y - off;
      } else if (ld.side == 'bottom') {
        me.x = ld.x;
        me.y = ld.y + off;
      } else if (ld.side == 'left') {
        me.x = ld.x - off;
        me.y = ld.y;
      } else {
        me.x = ld.x + off;
        me.y = ld.y;
      }
      _addFloatText(me.x, me.y - 24, 'نزلت للأرض', const Color(0xFFCBD5E1));
    } else {
      for (int ti = 0; ti < _stage.towers.length; ti++) {
        final t = _stage.towers[ti];
        for (final ld in t.ladders) {
          if (_dist(me.x, me.y, ld.x, ld.y) < 76) {
            me.elevation = 1;
            me.towerIdx = ti;
            me.x = ld.x.clamp(t.x + 26, t.x + t.w - 26);
            me.y = ld.y.clamp(t.y + 26, t.y + t.h - 26);
            _addFloatText(me.x, me.y - 26, 'أفضلية ارتفاع +25%!', const Color(0xFFFCD34D));
            return;
          }
        }
      }
      _addFloatText(me.x, me.y - 24, 'اقترب من سلم البرج', const Color(0xFFFCD34D));
    }
  }

  void _toggleCrouch() {
    final me = _player;
    if (me == null || !me.alive || me.eliminated) return;
    me.crouching = !me.crouching;
    if (me.crouching && (_isNearCover(me.x, me.y) || _isInsideStealthZone(me.x, me.y))) {
      _addFloatText(me.x, me.y - 24, 'تم الاختباء', const Color(0xFF6EE7B7));
    }
  }

  void _triggerDash() {
    final me = _player;
    if (me == null || !me.alive || me.eliminated || me.dashCd > 0) return;
    final dx = _moveJoyActive ? _moveJoy.dx : math.cos(me.angle);
    final dy = _moveJoyActive ? _moveJoy.dy : math.sin(me.angle);
    final mag = math.max(0.001, math.sqrt(dx * dx + dy * dy));
    final mult = _hasGear('boots') ? 1.18 : 1.0;
    me.dashVx = (dx / mag) * 700 * mult;
    me.dashVy = (dy / mag) * 700 * mult;
    me.dashTimer = 0.15;
    me.dashCd = 1.9;
    _spawnParticles(me.x, me.y, const Color(0xFF7DD3FC), 8, 120);
  }

  void _activateForklift() {
    final me = _player;
    if (me == null || !me.alive || me.eliminated) return;
    if (!_hasWarehouse('forklift') && me.forkliftTimer <= 0) return;
    if (me.elevation == 1) {
      _addFloatText(me.x, me.y - 24, 'انزل من البرج أولاً', const Color(0xFFFCD34D));
      return;
    }
    if (me.forkliftTimer > 0 || me.forkliftCd > 0) return;
    me.forkliftTimer = 10;
    me.forkliftCd = 28;
    me.crouching = false;
    _addFloatText(me.x, me.y - 28, 'الكلارك جاهز!', const Color(0xFFFCD34D));
  }

  void _deployPallet() {
    final me = _player;
    if (me == null || !me.alive || me.eliminated || me.palletCharges <= 0) return;
    if (me.elevation == 1) return;
    final px = (me.x + math.cos(me.angle) * 56).clamp(arenaWall + 36, arenaWorldW - arenaWall - 36);
    final py = (me.y + math.sin(me.angle) * 56).clamp(arenaWall + 36, arenaWorldH - arenaWall - 36);
    final isHoriz = math.sin(me.angle).abs() > math.cos(me.angle).abs();
    final w = isHoriz ? 92.0 : 28.0;
    final h = isHoriz ? 28.0 : 92.0;
    _deployedPallets.add(ArenaDeployedPallet(x: px - w / 2, y: py - h / 2, w: w, h: h));
    me.palletCharges--;
    _addFloatText(px, py - 18, 'تم وضع ساتر بالتة', const Color(0xFFBFDBFE));
  }

  void _activateScanner() {
    final me = _player;
    if (me == null || !me.alive || me.eliminated || !_hasWarehouse('scanner')) return;
    if (me.scannerCd > 0) return;
    me.scannerCd = 18;
    _scanRevealTimer = 6.0;
    _scanPulses.add(ArenaScanPulse(x: me.x, y: me.y));
    _addFloatText(me.x, me.y - 26, 'تم كشف المختبئين!', const Color(0xFF7DD3FC));
  }

  void _activateMedkit() {
    final me = _player;
    if (me == null || !me.alive || me.eliminated || me.medkitCharges <= 0) return;
    if (me.hp >= me.maxHp && me.shield >= 90) return;
    me.medkitCharges--;
    me.hp = math.min(me.maxHp, me.hp + 55);
    me.shield = math.min(90.0, me.shield + 20);
    _addFloatText(me.x, me.y - 26, '+55 صحة · +20 درع', const Color(0xFF6EE7B7));
  }

  void _spawnPickup([String? forced]) {
    if (_pickups.length >= 10) return;
    double x = arenaWorldW / 2;
    double y = arenaWorldH / 2;
    for (int t = 0; t < 30; t++) {
      final tx = arenaWall + 80 + _rng.nextDouble() * (arenaWorldW - (arenaWall + 80) * 2);
      final ty = arenaWall + 80 + _rng.nextDouble() * (arenaWorldH - (arenaWall + 80) * 2);
      if (!_pointBlocked(tx, ty, 36)) {
        x = tx;
        y = ty;
        break;
      }
    }
    const types = ['health', 'shield', 'star', 'star', 'speed', 'gold'];
    _pickups.add(
      ArenaPickup(
        x: x,
        y: y,
        type: forced ?? types[_rng.nextInt(types.length)],
        bob: _rng.nextDouble() * 6,
      ),
    );
  }

  void _spawnAirDrop() {
    if (_airDrops.length >= 2) return;
    double x = arenaWorldW / 2;
    double y = arenaWorldH / 2;
    for (int t = 0; t < 35; t++) {
      final tx = arenaWorldW / 2 + (_rng.nextDouble() - 0.5) * 1000;
      final ty = arenaWorldH / 2 + (_rng.nextDouble() - 0.5) * 700;
      if (!_pointBlocked(tx, ty, 54)) {
        x = tx;
        y = ty;
        break;
      }
    }
    _airDrops.add(ArenaAirDrop(x: x, y: y));
    _audio.playAirDrop();
    _addKillFeed('🎁 إنزال جوي: هدية تهبط وسط الساحة!');
  }

  void _openAirDropGift(ArenaFighter ent) {
    final roll = _rng.nextDouble();
    String label;
    if (roll < 0.25) {
      ent.forkliftTimer = 10;
      ent.score += 75;
      label = 'هدية: كلارك قتالي فوري!';
    } else if (roll < 0.48) {
      ent.hp = ent.maxHp;
      ent.shield = 90;
      ent.score += 70;
      label = 'هدية: صحة ودرع كامل!';
    } else if (roll < 0.7) {
      ent.damageBoostTimer = 10;
      ent.ammo = ent.weapons.map((w) => w.mag).toList();
      ent.score += 80;
      label = 'هدية: ضرر مضاعف!';
    } else if (roll < 0.88) {
      if (ent.isPlayer) {
        _profile = _profile.copyWith(coins: _profile.coins + 65);
        _saveProfile();
      }
      ent.score += 90;
      label = 'هدية: +65 ذهب فوري!';
    } else {
      ent.palletCharges += 2;
      ent.medkitCharges += 1;
      ent.speedBoostTimer = 6;
      ent.score += 70;
      label = 'هدية: إمداد مخازن (+2 بالتة +إسعاف)!';
    }
    _spawnParticles(ent.x, ent.y, const Color(0xFFFBBF24), 18, 220);
    if (ent.isPlayer) {
      _audio.playPickup();
      _addFloatText(ent.x, ent.y - 30, label, const Color(0xFFFDE047));
    }
    _addKillFeed('${ent.name} التقط هدية الإنزال الجوي!');
  }

  void _spawnParticles(double x, double y, Color col, int count, double speed) {
    for (int i = 0; i < count; i++) {
      final a = _rng.nextDouble() * math.pi * 2;
      final sp = speed * (0.3 + _rng.nextDouble() * 0.8);
      _particles.add(
        ArenaParticle(
          x: x,
          y: y,
          vx: math.cos(a) * sp,
          vy: math.sin(a) * sp,
          r: 2 + _rng.nextDouble() * 3.2,
          color: col,
          life: 0.25 + _rng.nextDouble() * 0.3,
          maxLife: 0.55,
        ),
      );
    }
  }

  void _addFloatText(double x, double y, String text, Color color) {
    _floatTexts.add(ArenaFloatText(x: x, y: y, text: text, color: color));
  }

  void _addKillFeed(String msg) {
    _killFeed.insert(0, msg);
    if (_killFeed.length > 3) _killFeed.length = 3;
  }

  double _dist(double ax, double ay, double bx, double by) {
    final dx = bx - ax;
    final dy = by - ay;
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focusNode.dispose();
    _audio.dispose();
    widget.realtimeService.onRemoteState = null;
    widget.realtimeService.onRemoteFire = null;
    widget.realtimeService.disconnectMatch();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = _player;
    final aliveCount = _entities.where((e) => !e.eliminated).length;
    final mins = (_timeRemaining / 60).floor().toString().padLeft(2, '0');
    final secs = (_timeRemaining % 60).floor().toString().padLeft(2, '0');

    return Scaffold(
      backgroundColor: const Color(0xFF060A11),
      body: KeyboardListener(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: (event) {
          if (event is KeyDownEvent) {
            _keys.add(event.logicalKey);
            if (event.logicalKey == LogicalKeyboardKey.digit1 && me != null) {
              setState(() { me.wpnIdx = 0; me.reloadTimer = 0; _scopeActive = false; });
            } else if (event.logicalKey == LogicalKeyboardKey.digit2 && me != null) {
              setState(() { me.wpnIdx = 1; me.reloadTimer = 0; _scopeActive = false; });
            } else if (event.logicalKey == LogicalKeyboardKey.digit3 && me != null) {
              setState(() { me.wpnIdx = 2; me.reloadTimer = 0; });
            } else if (event.logicalKey == LogicalKeyboardKey.keyE) {
              _tryToggleClimb();
            } else if (event.logicalKey == LogicalKeyboardKey.keyC) {
              _toggleCrouch();
            } else if (event.logicalKey == LogicalKeyboardKey.keyZ) {
              if (me != null && me.wpnIdx != 2) me.wpnIdx = 2;
              setState(() => _scopeActive = !_scopeActive);
            } else if (event.logicalKey == LogicalKeyboardKey.keyR && me != null) {
              _startReload(me);
            } else if (event.logicalKey == LogicalKeyboardKey.keyF) {
              _activateForklift();
            } else if (event.logicalKey == LogicalKeyboardKey.keyB) {
              _deployPallet();
            } else if (event.logicalKey == LogicalKeyboardKey.keyQ) {
              _activateScanner();
            } else if (event.logicalKey == LogicalKeyboardKey.keyH) {
              _activateMedkit();
            } else if (event.logicalKey == LogicalKeyboardKey.shiftLeft ||
                event.logicalKey == LogicalKeyboardKey.shiftRight) {
              _triggerDash();
            } else if (event.logicalKey == LogicalKeyboardKey.escape) {
              setState(() => _paused = !_paused);
            }
          } else if (event is KeyUpEvent) {
            _keys.remove(event.logicalKey);
          }
        },
        child: LayoutBuilder(
          builder: (context, outerConstraints) {
            final isPortrait = outerConstraints.maxHeight > outerConstraints.maxWidth;
            final rotateFallback = isPortrait && _autoRotateFallback;
            return RotatedBox(
              quarterTurns: rotateFallback ? 1 : 0,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
                  final topPad = rotateFallback
                      ? 8.0
                      : (MediaQuery.paddingOf(context).top + 6);
                  final shakeOff = _shakeTime > 0
                      ? Offset(
                          (_rng.nextDouble() - 0.5) * _shakeMag * 2,
                          (_rng.nextDouble() - 0.5) * _shakeMag * 2,
                        )
                      : Offset.zero;

                  return Stack(
                    children: [
                // Canvas + Mouse Aiming
                Positioned.fill(
                  child: MouseRegion(
                    onHover: (ev) => _mouseScreenPos = ev.localPosition,
                    child: Listener(
                      onPointerDown: (ev) {
                        _mouseScreenPos = ev.localPosition;
                        if (ev.kind == PointerDeviceKind.mouse) {
                          if (ev.buttons == kSecondaryMouseButton) {
                            if (me != null && me.wpnIdx != 2) me.wpnIdx = 2;
                            setState(() => _scopeActive = !_scopeActive);
                          } else {
                            _mouseDown = true;
                          }
                        }
                      },
                      onPointerMove: (ev) => _mouseScreenPos = ev.localPosition,
                      onPointerUp: (_) => _mouseDown = false,
                      child: SizedBox.expand(
                        child: CustomPaint(
                          painter: ArenaWorldPainter(
                            stage: _stage,
                            entities: _entities,
                            bullets: _bullets,
                            pickups: _pickups,
                            airDrops: _airDrops,
                            deployedPallets: _deployedPallets,
                            particles: _particles,
                            floatTexts: _floatTexts,
                            scanPulses: _scanPulses,
                            motes: _motes,
                            cameraX: _cameraX,
                            cameraY: _cameraY,
                            shakeOffset: shakeOff,
                            playerId: _peerId,
                            scopeActive: _scopeActive,
                            scanRevealActive: _scanRevealTimer > 0,
                            elapsedSec: _elapsedSec,
                            hitMarkerTimer: _hitMarkerTimer,
                            hitMarkerKill: _hitMarkerKill,
                            aimPointScreen: _mouseScreenPos,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Top HUD
                Positioned(
                  top: topPad,
                  left: 10,
                  right: 10,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _hudChip('♥ ${me?.lives ?? 0}/${widget.room.lives}', const Color(0xFFFCA5A5)),
                          const SizedBox(width: 5),
                          _hudChip('صحة ${me?.hp.ceil() ?? 0}', const Color(0xFF6EE7B7)),
                          if ((me?.shield ?? 0) > 0) ...[
                            const SizedBox(width: 5),
                            _hudChip('درع ${me!.shield.ceil()}', const Color(0xFF7DD3FC)),
                          ],
                          const SizedBox(width: 5),
                          _hudChip('ذهب ${_profile.coins}', const Color(0xFFFDE047)),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _hudChip('${_stage.shortTitle} · $mins:$secs', Colors.white),
                          const SizedBox(width: 5),
                          _hudChip('نقاط ${me?.score ?? 0} · صامد $aliveCount', const Color(0xFFA7F3D0)),
                          const SizedBox(width: 5),
                          IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xCC0F172A),
                              minimumSize: const Size(36, 36),
                            ),
                            tooltip: _muted ? 'تفعيل الصوت' : 'كتم الصوت',
                            onPressed: () {
                              setState(() {
                                _muted = !_muted;
                                _audio.muted = _muted;
                              });
                            },
                            icon: Icon(
                              _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                              size: 18,
                              color: _muted ? const Color(0xFFF87171) : const Color(0xFF6EE7B7),
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xCC0F172A),
                              minimumSize: const Size(36, 36),
                            ),
                            tooltip: 'تدوير الشاشة',
                            onPressed: () {
                              SystemChrome.setPreferredOrientations(const [
                                DeviceOrientation.landscapeLeft,
                                DeviceOrientation.landscapeRight,
                              ]);
                              setState(() => _autoRotateFallback = !_autoRotateFallback);
                            },
                            icon: Icon(
                              Icons.screen_rotation_rounded,
                              size: 18,
                              color: rotateFallback ? const Color(0xFF38BDF8) : Colors.white,
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xCC0F172A),
                              minimumSize: const Size(36, 36),
                            ),
                            onPressed: () => setState(() => _paused = !_paused),
                            icon: const Icon(Icons.pause_rounded, size: 18, color: Colors.white),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Kill feed
                if (_killFeed.isNotEmpty)
                  Positioned(
                    top: topPad + 48,
                    left: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: _killFeed
                          .map(
                            (k) => Container(
                              margin: const EdgeInsets.only(bottom: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xB80F172A),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                k,
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),

                // Dual Virtual Joysticks + Tactical Action Bar
                Positioned(
                  bottom: 14,
                  left: 12,
                  right: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Tactical & Weapon Buttons Row
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (int i = 0; i < 3; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: _actBtn(
                                  '${i + 1}·${(me?.weapons[i].name.split(' ').first ?? '')}',
                                  me?.wpnIdx == i ? const Color(0xFF10B981) : const Color(0xFF1E293B),
                                  () {
                                    if (me == null) return;
                                    setState(() {
                                      me.wpnIdx = i;
                                      me.reloadTimer = 0;
                                      if (i != 2) _scopeActive = false;
                                    });
                                  },
                                ),
                              ),
                            _actBtn(
                              me?.elevation == 1 ? 'نزول (E)' : 'تسلق (E)',
                              me?.elevation == 1 ? const Color(0xFFD97706) : const Color(0xFF334155),
                              _tryToggleClimb,
                            ),
                            const SizedBox(width: 4),
                            _actBtn(
                              'اختباء (C)',
                              (me?.crouching ?? false) ? const Color(0xFF059669) : const Color(0xFF334155),
                              _toggleCrouch,
                            ),
                            const SizedBox(width: 4),
                            _actBtn(
                              'منظار (Z)',
                              _scopeActive ? const Color(0xFF0284C7) : const Color(0xFF334155),
                              () {
                                if (me != null && me.wpnIdx != 2) me.wpnIdx = 2;
                                setState(() => _scopeActive = !_scopeActive);
                              },
                            ),
                            const SizedBox(width: 4),
                            _actBtn('اندفاع', const Color(0xFF1D4ED8), _triggerDash),
                            if (_hasWarehouse('forklift') || (me?.forkliftTimer ?? 0) > 0) ...[
                              const SizedBox(width: 4),
                              _actBtn('كلارك', const Color(0xFFB45309), _activateForklift),
                            ],
                            if (_hasWarehouse('pallet_drop') || (me?.palletCharges ?? 0) > 0) ...[
                              const SizedBox(width: 4),
                              _actBtn('بالتة ×${me?.palletCharges ?? 0}', const Color(0xFF1E40AF), _deployPallet),
                            ],
                            if (_hasWarehouse('scanner')) ...[
                              const SizedBox(width: 4),
                              _actBtn('سكانر', const Color(0xFF0369A1), _activateScanner),
                            ],
                            if (_hasWarehouse('medkit') || (me?.medkitCharges ?? 0) > 0) ...[
                              const SizedBox(width: 4),
                              _actBtn('إسعاف ×${me?.medkitCharges ?? 0}', const Color(0xFF047857), _activateMedkit),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _VirtualJoystick(
                            label: 'تحريك',
                            accent: const Color(0xFF38BDF8),
                            onChanged: (v, active) {
                              _moveJoy = v;
                              _moveJoyActive = active;
                            },
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0F172A),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              me != null
                                  ? (me.reloadTimer > 0
                                      ? 'تعبئة...'
                                      : '${me.ammo[me.wpnIdx]} / ${me.weapons[me.wpnIdx].mag}')
                                  : '',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                            ),
                          ),
                          _VirtualJoystick(
                            label: 'إطلاق',
                            accent: const Color(0xFFF43F5E),
                            onChanged: (v, active) {
                              _aimJoy = v;
                              _aimJoyActive = active;
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Pause overlay
                if (_paused && !_gameOver)
                  Positioned.fill(
                    child: Container(
                      color: const Color(0xCC060A11),
                      alignment: Alignment.center,
                      child: Card(
                        color: const Color(0xFF111827),
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'اللعبة متوقفة مؤقتاً',
                                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: () => setState(() => _paused = false),
                                child: const Text('استئناف القتال'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                onPressed: () => _startMatch(_stage),
                                child: const Text('إعادة الجولة'),
                              ),
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('العودة لصالة الغرف'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // Game Over overlay
                if (_gameOver)
                  Positioned.fill(
                    child: Container(
                      color: const Color(0xDE060A11),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Card(
                          color: const Color(0xFF111827),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_stage.shortTitle} · المركز #$_myRank',
                                  style: const TextStyle(color: Color(0xFF6EE7B7), fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'نتائج الجولة',
                                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _endReason,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    _rewardTile('المركز', '+$_rankGold'),
                                    _rewardTile('الإقصاءات', '+$_killGold'),
                                    _rewardTile('تكتيك', '+$_tacticalGold'),
                                    _rewardTile('الإجمالي', '+$_lastGoldEarned ذهب'),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.black),
                                        onPressed: () {
                                          final nextIdx = (_stage.id + 1) % arenaStages.length;
                                          _startMatch(arenaStages[nextIdx]);
                                        },
                                        child: Text('التالي: ${arenaStages[(_stage.id + 1) % arenaStages.length].shortTitle}'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () => Navigator.of(context).pop(),
                                        child: const Text('الغرف والمتجر'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _hudChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xCC0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x3394A3B8)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _actBtn(String label, Color bg, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0x44FFFFFF)),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _rewardTile(String label, String val) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
          Text(val, style: const TextStyle(color: Color(0xFFFDE047), fontWeight: FontWeight.w900, fontSize: 14)),
        ],
      ),
    );
  }
}

class _VirtualJoystick extends StatefulWidget {
  const _VirtualJoystick({
    required this.label,
    required this.accent,
    required this.onChanged,
  });

  final String label;
  final Color accent;
  final void Function(Offset vec, bool active) onChanged;

  @override
  State<_VirtualJoystick> createState() => _VirtualJoystickState();
}

class _VirtualJoystickState extends State<_VirtualJoystick> {
  Offset _knob = Offset.zero;

  void _update(Offset local) {
    const center = Offset(46, 46);
    var delta = local - center;
    const maxR = 34.0;
    if (delta.distance > maxR) {
      delta = delta / delta.distance * maxR;
    }
    setState(() => _knob = delta);
    widget.onChanged(delta / maxR, true);
  }

  void _reset() {
    setState(() => _knob = Offset.zero);
    widget.onChanged(Offset.zero, false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (d) => _update(d.localPosition),
      onPanUpdate: (d) => _update(d.localPosition),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x660F172A),
          border: Border.all(color: widget.accent.withValues(alpha: 0.55), width: 2),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: _knob,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.accent.withValues(alpha: 0.8),
                ),
                alignment: Alignment.center,
                child: Text(
                  widget.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
