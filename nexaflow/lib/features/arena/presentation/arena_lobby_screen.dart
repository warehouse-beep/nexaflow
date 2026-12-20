import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';
import '../data/arena_service.dart';
import '../domain/arena_models.dart';
import 'arena_game_screen.dart';

class ArenaLobbyScreen extends ConsumerStatefulWidget {
  const ArenaLobbyScreen({super.key});

  @override
  ConsumerState<ArenaLobbyScreen> createState() => _ArenaLobbyScreenState();
}

class _ArenaLobbyScreenState extends ConsumerState<ArenaLobbyScreen>
    with SingleTickerProviderStateMixin {
  final ArenaStorageService _storage = ArenaStorageService();
  final ArenaRealtimeService _realtime = ArenaRealtimeService();

  late final TabController _tabController;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _roomTitleController = TextEditingController();

  ArenaProfile _profile = ArenaProfile.defaults;
  bool _loadingProfile = true;
  bool _seededEmployeeName = false;
  bool _autoRotateFallback = true;

  String _categoryKey = arenaNameCategories.first.key;
  int _selectedLevelIndex = 0;
  int _selectedStageIdx = 0;
  int _lives = 3;
  int _maxPlayers = 8;
  int _botCount = 0;
  int _durationSec = 180;
  String _difficulty = 'easy';

  List<ArenaOpenRoom> _openRooms = const [];
  StreamSubscription<List<ArenaOpenRoom>>? _roomsSub;

  @override
  void initState() {
    super.initState();
    _enterLandscapeMode();
    _tabController = TabController(length: 3, vsync: this);
    _roomTitleController.text = 'بطولة وردية مصنع بستانا';
    _initArena();
  }

  void _enterLandscapeMode() {
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _restorePortraitMode() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _initArena() async {
    final loaded = await _storage.loadProfile();
    if (!mounted) return;
    setState(() {
      _profile = loaded;
      _loadingProfile = false;
    });

    _roomsSub = _realtime.roomsStream.listen((rooms) {
      if (!mounted) return;
      setState(() => _openRooms = rooms);
    });
    await _realtime.connectLobby();
  }

  @override
  void dispose() {
    _restorePortraitMode();
    _roomsSub?.cancel();
    _realtime.dispose();
    _tabController.dispose();
    _nameController.dispose();
    _roomTitleController.dispose();
    super.dispose();
  }

  String _effectivePlayerName() {
    final typed = _nameController.text.trim();
    if (typed.isNotEmpty) return typed;
    return ArenaStorageService.pickRandomName(_categoryKey);
  }

  void _pickRandomName() {
    setState(() {
      _nameController.text = ArenaStorageService.pickRandomName(_categoryKey);
    });
  }

  List<ArenaStage> _stagesForLevel(int levelIndex) {
    return arenaStages.where((s) => s.levelIndex == levelIndex).toList();
  }

  Future<void> _launchMatch(ArenaOpenRoom room, {bool asHost = false}) async {
    _enterLandscapeMode();
    final playerName = _effectivePlayerName();
    if (_nameController.text.trim().isEmpty) {
      _nameController.text = playerName;
    }

    if (asHost) {
      await _realtime.publishHostedRoom(room);
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArenaGameScreen(
          room: room,
          playerName: playerName,
          initialProfile: _profile,
          storageService: _storage,
          realtimeService: _realtime,
          onProfileUpdated: (updated) {
            if (mounted) {
              setState(() => _profile = updated);
            }
          },
        ),
      ),
    );

    if (asHost) {
      await _realtime.unpublishHostedRoom();
    }
    final refreshed = await _storage.loadProfile();
    if (mounted) {
      setState(() => _profile = refreshed);
    }
  }

  Future<void> _createAndHostRoom({bool quick = false}) async {
    final playerName = _effectivePlayerName();
    final stage = arenaStages[_selectedStageIdx.clamp(0, arenaStages.length - 1)];
    final room = ArenaOpenRoom(
      id: 'room_${DateTime.now().millisecondsSinceEpoch}',
      title: quick
          ? 'غرفة سريعة — ${stage.shortTitle}'
          : (_roomTitleController.text.trim().isEmpty
              ? 'غرفة $playerName'
              : _roomTitleController.text.trim()),
      hostName: playerName,
      hostPeerId: 'host_${DateTime.now().millisecondsSinceEpoch}',
      stageIdx: _selectedStageIdx,
      categoryKey: _categoryKey,
      lives: _lives,
      maxPlayers: _maxPlayers,
      durationSec: _durationSec,
      difficulty: _difficulty,
      status: 'playing',
      playersCount: 1,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      botCount: _botCount,
    );
    await _launchMatch(room, asHost: true);
  }

  Future<void> _joinRoom(ArenaOpenRoom room) async {
    await _launchMatch(room, asHost: false);
  }

  Future<void> _buyOrEquipWeapon(ArenaWeapon w) async {
    final owned = _profile.ownedWeapons.contains(w.id);
    if (!owned) {
      if (_profile.coins < w.price) {
        _showSnack('رصيد الذهب غير كافٍ (${w.price} ذهب مطلوب)');
        return;
      }
      final nextOwned = [..._profile.ownedWeapons, w.id];
      final nextSlots = [..._profile.equippedSlots];
      while (nextSlots.length < 3) {
        nextSlots.add(arenaWeaponCatalog.first.id);
      }
      nextSlots[w.slot] = w.id;
      final updated = _profile.copyWith(
        coins: _profile.coins - w.price,
        ownedWeapons: nextOwned,
        equippedSlots: nextSlots,
      );
      await _storage.saveProfile(updated);
      setState(() => _profile = updated);
      _showSnack('تم شراء وتجهيز ${w.name}');
    } else {
      final nextSlots = [..._profile.equippedSlots];
      while (nextSlots.length < 3) {
        nextSlots.add(arenaWeaponCatalog.first.id);
      }
      nextSlots[w.slot] = w.id;
      final updated = _profile.copyWith(equippedSlots: nextSlots);
      await _storage.saveProfile(updated);
      setState(() => _profile = updated);
      _showSnack('تم تجهيز ${w.name}');
    }
  }

  Future<void> _buyWarehouseItem(ArenaWarehouseItem item) async {
    if (_profile.ownedWarehouse.contains(item.id)) return;
    if (_profile.coins < item.price) {
      _showSnack('رصيد الذهب غير كافٍ (${item.price} ذهب مطلوب)');
      return;
    }
    final updated = _profile.copyWith(
      coins: _profile.coins - item.price,
      ownedWarehouse: [..._profile.ownedWarehouse, item.id],
    );
    await _storage.saveProfile(updated);
    setState(() => _profile = updated);
    _showSnack('تم تجهيز ${item.name}');
  }

  Future<void> _buyGear(ArenaGear gear) async {
    if (_profile.ownedGear.contains(gear.id)) return;
    if (_profile.coins < gear.price) {
      _showSnack('رصيد الذهب غير كافٍ (${gear.price} ذهب مطلوب)');
      return;
    }
    final updated = _profile.copyWith(
      coins: _profile.coins - gear.price,
      ownedGear: [..._profile.ownedGear, gear.id],
    );
    await _storage.saveProfile(updated);
    setState(() => _profile = updated);
    _showSnack('تم شراء ${gear.name}');
  }

  Future<void> _buyOrEquipSkin(ArenaSkin skin) async {
    final owned = _profile.ownedSkins.contains(skin.id);
    if (!owned) {
      if (_profile.coins < skin.price) {
        _showSnack('رصيد الذهب غير كافٍ (${skin.price} ذهب مطلوب)');
        return;
      }
      final updated = _profile.copyWith(
        coins: _profile.coins - skin.price,
        ownedSkins: [..._profile.ownedSkins, skin.id],
        equippedSkin: skin.id,
      );
      await _storage.saveProfile(updated);
      setState(() => _profile = updated);
      _showSnack('تم شراء وارتداء ${skin.name}');
    } else {
      final updated = _profile.copyWith(equippedSkin: skin.id);
      await _storage.saveProfile(updated);
      setState(() => _profile = updated);
      _showSnack('تم ارتداء ${skin.name}');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final employeeProfile = ref.watch(currentUserProfileProvider);
    if (!_seededEmployeeName &&
        employeeProfile != null &&
        employeeProfile.fullName.trim().isNotEmpty &&
        _nameController.text.trim().isEmpty) {
      _seededEmployeeName = true;
      _nameController.text = employeeProfile.fullName.trim();
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
        data: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: const Color(0xFF070D17),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF10B981),
            secondary: Color(0xFF38BDF8),
            surface: Color(0xFF0F172A),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, outerConstraints) {
            final isPortrait =
                outerConstraints.maxHeight > outerConstraints.maxWidth;
            final rotateFallback = isPortrait && _autoRotateFallback;
            return RotatedBox(
              quarterTurns: rotateFallback ? 1 : 0,
              child: Scaffold(
                appBar: AppBar(
                  primary: !rotateFallback,
                  toolbarHeight: 46,
                  backgroundColor: const Color(0xFF0B1322),
                  title: const Text(
                    'ساحة الإقصاء — مصنع بستانا المجمد',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Chip(
                        backgroundColor: const Color(0xFF1E293B),
                        side: const BorderSide(color: Color(0xFFF59E0B)),
                        label: Text(
                          '🪙 ${_profile.coins} · 🏆 ${_profile.wins}',
                          style: const TextStyle(
                            color: Color(0xFFFDE047),
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تدوير الشاشة أفقياً',
                      onPressed: () {
                        _enterLandscapeMode();
                        setState(
                          () => _autoRotateFallback = !_autoRotateFallback,
                        );
                      },
                      icon: Icon(
                        Icons.screen_rotation_rounded,
                        color: rotateFallback
                            ? const Color(0xFF38BDF8)
                            : Colors.white,
                      ),
                    ),
                    IconButton(
                      tooltip: 'فتح نسخة المتصفح الكاملة',
                      onPressed: () async {
                        final ok = await ArenaRealtimeService.launchWebArena(
                          playerName: _effectivePlayerName(),
                          stageIdx: _selectedStageIdx,
                        );
                        if (!ok) {
                          _showSnack('تعذر فتح رابط المتصفح الخارجي');
                        }
                      },
                      icon: const Icon(Icons.open_in_browser_rounded),
                    ),
                  ],
                  bottom: TabBar(
                    controller: _tabController,
                    indicatorColor: const Color(0xFF10B981),
                    labelStyle: const TextStyle(fontWeight: FontWeight.w800),
                    tabs: const [
                      Tab(text: 'الغرف المفتوحة'),
                      Tab(text: 'إنشاء غرفة'),
                      Tab(text: 'المتجر والترسانة'),
                    ],
                  ),
                ),
                body: _loadingProfile
                    ? const Center(child: CircularProgressIndicator())
                    : Column(
                        children: [
                          _buildIdentityBar(),
                          Expanded(
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                _buildOpenRoomsTab(),
                                _buildCreateRoomTab(),
                                _buildShopTab(),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildIdentityBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: Color(0xFF0B1322),
        border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 680;
          if (isWide) {
            return Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: 'اسمك داخل المعركة',
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFF111C31),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('cat_w_$_categoryKey'),
                    initialValue: _categoryKey,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'تصنيف الأسماء العشوائية',
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFF111C31),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    items: arenaNameCategories
                        .map(
                          (c) => DropdownMenuItem<String>(
                            value: c.key,
                            child: Text(c.label),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() => _categoryKey = val);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _pickRandomName,
                  icon: const Icon(Icons.casino_rounded, size: 18),
                  label: const Text('عشوائي'),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: () => _createAndHostRoom(quick: true),
                  icon: const Icon(Icons.flash_on_rounded, size: 18),
                  label: const Text(
                    'لعب سريع الآن',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'اسمك داخل المعركة',
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFF111C31),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('cat_n_$_categoryKey'),
                      initialValue: _categoryKey,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'تصنيف الأسماء',
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF111C31),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: arenaNameCategories
                          .map(
                            (c) => DropdownMenuItem<String>(
                              value: c.key,
                              child: Text(c.label),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _categoryKey = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _pickRandomName,
                    child: const Text('عشوائي'),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => _createAndHostRoom(quick: true),
                    child: const Text(
                      'لعب سريع',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildOpenRoomsTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Row(
            children: [
              const Icon(Icons.radar_rounded, color: Color(0xFF38BDF8)),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الغرف المفتوحة — دخول مباشر بدون كود',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'أي غرفة ينشئها زميل في المصنع تظهر هنا لحظياً. ادخل بضغطة واحدة أو أنشئ غرفتك الخاصة.',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _tabController.animateTo(1),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('غرفة جديدة'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_openRooms.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.sports_esports_outlined,
                  size: 46,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(height: 10),
                const Text(
                  'لا توجد غرف زملاء نشطة حالياً',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 6),
                const Text(
                  'أنشئ غرفة الآن وسيتم بثها تلقائياً لكل زملائك في التطبيق والمتصفح، ويمكنك اختيار اللعب بدون كمبيوتر أو تحديد عدد مقاتلي الجهاز.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  onPressed: () => _createAndHostRoom(quick: false),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    'إنشاء وبدء: ${arenaStages[_selectedStageIdx].shortTitle}',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          )
        else
          ..._openRooms.map((room) {
            final st = arenaStages[room.stageIdx.clamp(0, arenaStages.length - 1)];
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: st.wallAccent.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          room.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'المضيف: ${room.hostName} · ${st.name}',
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _tagChip('♥ ${room.lives} أرواح', const Color(0xFFFCA5A5)),
                            _tagChip(
                              room.botCount == 0
                                  ? 'بدون كمبيوتر'
                                  : '${room.botCount} كمبيوتر',
                              const Color(0xFF7DD3FC),
                            ),
                            _tagChip('${room.durationSec ~/ 60} د', const Color(0xFFA7F3D0)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => _joinRoom(room),
                    child: const Text(
                      'دخول مباشر',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildCreateRoomTab() {
    final levelStages = _stagesForLevel(_selectedLevelIndex);
    final currentStage = arenaStages[_selectedStageIdx.clamp(0, arenaStages.length - 1)];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextField(
          controller: _roomTitleController,
          decoration: InputDecoration(
            labelText: 'اسم الغرفة المفتوحة',
            filled: true,
            fillColor: const Color(0xFF0F172A),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'اختر قسم المصنع (7 مستويات حقيقية)',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: arenaLevels.map((lvl) {
            final selected = lvl.id == _selectedLevelIndex;
            return ChoiceChip(
              label: Text(
                lvl.name,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.black : Colors.white,
                ),
              ),
              selected: selected,
              selectedColor: const Color(0xFF10B981),
              backgroundColor: const Color(0xFF111C31),
              onSelected: (_) {
                final stages = _stagesForLevel(lvl.id);
                setState(() {
                  _selectedLevelIndex = lvl.id;
                  if (stages.isNotEmpty) {
                    _selectedStageIdx = stages.first.id;
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        const Text(
          'المرحلة الفرعية داخل القسم',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Row(
          children: levelStages.map((st) {
            final selected = st.id == _selectedStageIdx;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  onTap: () => setState(() => _selectedStageIdx = st.id),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: selected
                          ? st.wallAccent.withValues(alpha: 0.18)
                          : const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? st.wallAccent : const Color(0xFF1E293B),
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          st.shortTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: selected ? st.wallAccent : Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          st.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: currentStage.wallAccent.withValues(alpha: 0.45)),
          ),
          child: Text(
            currentStage.desc,
            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('lives_$_lives'),
                initialValue: _lives,
                decoration: InputDecoration(
                  labelText: 'الأرواح',
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: const [
                  DropdownMenuItem(value: 3, child: Text('3 موتتات')),
                  DropdownMenuItem(value: 5, child: Text('5 موتتات')),
                  DropdownMenuItem(value: 7, child: Text('7 موتتات')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _lives = v);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('bots_$_botCount'),
                initialValue: _botCount,
                decoration: InputDecoration(
                  labelText: 'الكمبيوتر (البوتات)',
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('بدون كمبيوتر (زملاء فقط)')),
                  DropdownMenuItem(value: 1, child: Text('1 كمبيوتر')),
                  DropdownMenuItem(value: 2, child: Text('2 كمبيوتر')),
                  DropdownMenuItem(value: 4, child: Text('4 كمبيوتر')),
                  DropdownMenuItem(value: 6, child: Text('6 كمبيوتر')),
                  DropdownMenuItem(value: 8, child: Text('8 كمبيوتر')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() {
                      _botCount = v;
                      if (v + 1 > _maxPlayers) _maxPlayers = (v + 1).clamp(2, 10);
                    });
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('dur_$_durationSec'),
                initialValue: _durationSec,
                decoration: InputDecoration(
                  labelText: 'مدة الجولة',
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: const [
                  DropdownMenuItem(value: 120, child: Text('دقيقتان')),
                  DropdownMenuItem(value: 180, child: Text('3 دقائق')),
                  DropdownMenuItem(value: 300, child: Text('5 دقائق')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _durationSec = v);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('diff_$_difficulty'),
                initialValue: _difficulty,
                decoration: InputDecoration(
                  labelText: 'مهارة الكمبيوتر',
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: const [
                  DropdownMenuItem(value: 'easy', child: Text('سهل (مناسب للجميع)')),
                  DropdownMenuItem(value: 'medium', child: Text('متوسط')),
                  DropdownMenuItem(value: 'hard', child: Text('محترف')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _difficulty = v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.black,
            minimumSize: const Size(double.infinity, 50),
          ),
          onPressed: () => _createAndHostRoom(quick: false),
          icon: const Icon(Icons.campaign_rounded),
          label: const Text(
            'نشر الغرفة للزملاء وبدء المعركة',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
        ),
      ],
    );
  }

  Widget _buildShopTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'الأسلحة المتطورة (رشاش / شوتجن / قناصة)',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
        ),
        const SizedBox(height: 8),
        ...arenaWeaponCatalog.map((w) {
          final owned = _profile.ownedWeapons.contains(w.id);
          final equipped = _profile.equippedSlots.contains(w.id);
          return Card(
            color: const Color(0xFF0F172A),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                '${w.desc}\nضرر ${w.dmg.round()} · مخزن ${w.mag}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              trailing: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: equipped
                      ? const Color(0xFF065F46)
                      : (owned ? const Color(0xFF1D4ED8) : const Color(0xFFF59E0B)),
                  foregroundColor: owned ? Colors.white : Colors.black,
                ),
                onPressed: equipped ? null : () => _buyOrEquipWeapon(w),
                child: Text(
                  equipped ? 'مجهّز' : (owned ? 'تجهيز' : '${w.price} 🪙'),
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        const Text(
          'معدات المخازن القتالية (تُستخدم داخل الساحة)',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
        ),
        const SizedBox(height: 8),
        ...arenaWarehouseCatalog.map((item) {
          final owned = _profile.ownedWarehouse.contains(item.id);
          return Card(
            color: const Color(0xFF0F172A),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(
                '${item.name} [${item.keyLabel}]',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                item.desc,
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              trailing: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      owned ? const Color(0xFF065F46) : const Color(0xFFF59E0B),
                  foregroundColor: owned ? Colors.white : Colors.black,
                ),
                onPressed: owned ? null : () => _buyWarehouseItem(item),
                child: Text(
                  owned ? 'مملوك' : '${item.price} 🪙',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        const Text(
          'تجهيزات العمليات الخاصة',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
        ),
        const SizedBox(height: 8),
        ...arenaGearCatalog.map((g) {
          final owned = _profile.ownedGear.contains(g.id);
          return Card(
            color: const Color(0xFF0F172A),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                g.desc,
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              trailing: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      owned ? const Color(0xFF065F46) : const Color(0xFFF59E0B),
                  foregroundColor: owned ? Colors.white : Colors.black,
                ),
                onPressed: owned ? null : () => _buyGear(g),
                child: Text(
                  owned ? 'مملوك' : '${g.price} 🪙',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
        const Text(
          'أطقم وبدلات القتال',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
        ),
        const SizedBox(height: 8),
        ...arenaSkinCatalog.map((s) {
          final owned = _profile.ownedSkins.contains(s.id);
          final equipped = _profile.equippedSkin == s.id;
          return Card(
            color: const Color(0xFF0F172A),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: s.body, radius: 16),
              title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                s.desc,
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              trailing: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: equipped
                      ? const Color(0xFF065F46)
                      : (owned ? const Color(0xFF1D4ED8) : const Color(0xFFF59E0B)),
                  foregroundColor: owned ? Colors.white : Colors.black,
                ),
                onPressed: equipped ? null : () => _buyOrEquipSkin(s),
                child: Text(
                  equipped ? 'مرتدى' : (owned ? 'ارتداء' : '${s.price} 🪙'),
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _tagChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}
