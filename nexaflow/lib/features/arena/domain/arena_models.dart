import 'dart:convert';

import 'package:flutter/material.dart';

const double arenaWorldW = 2400.0;
const double arenaWorldH = 1600.0;
const double arenaWall = 44.0;
const double arenaPlayerRadius = 18.0;

class ArenaNameCategory {
  const ArenaNameCategory({
    required this.key,
    required this.label,
    required this.names,
  });

  final String key;
  final String label;
  final List<String> names;
}

const List<ArenaNameCategory> arenaNameCategories = [
  ArenaNameCategory(
    key: 'warehouse',
    label: 'أبطال المخازن',
    names: [
      'قائد الوردية',
      'صقر الثلاجات',
      'بطل البالتات',
      'حارس المخزن',
      'برق الاستلام',
      'نجم التصدير',
      'سيد الشحن',
      'فهد التبريد',
      'عمدة الجرد',
      'رعد الكلارك',
      'خبير الباركود',
      'ذئب الرصيف',
    ],
  ),
  ArenaNameCategory(
    key: 'legends',
    label: 'أساطير وأبطال',
    names: [
      'العنقاء',
      'الشبح الذهبي',
      'الفارس الأسود',
      'صياد الظل',
      'النسر الجارح',
      'سيف النار',
      'الإعصار',
      'أسد الميدان',
      'السهم الفضي',
      'قاهر التحدي',
      'النيزك',
      'أسطورة القتال',
    ],
  ),
  ArenaNameCategory(
    key: 'funny',
    label: 'مضحك وخفيف',
    names: [
      'شاى بالنعناع',
      'قهوة سادة',
      'كشري حراق',
      'بطاطا مشوية',
      'صائد الموز',
      'كلارك طائر',
      'كرتونة فاضية',
      'فول وطعمية',
      'زعيم الاستراحة',
      'سندوتش كبده',
      'مفتاح 14',
      'ترس مكسور',
    ],
  ),
  ArenaNameCategory(
    key: 'arabic',
    label: 'أسماء عربية',
    names: [
      'طارق',
      'خالد',
      'يوسف',
      'كريم',
      'عمر',
      'مصطفى',
      'أحمد',
      'إسلام',
      'محمود',
      'وليد',
      'زياد',
      'سيف',
    ],
  ),
];

class ArenaWeapon {
  const ArenaWeapon({
    required this.id,
    required this.slot,
    required this.name,
    required this.price,
    required this.desc,
    required this.dmg,
    required this.rate,
    required this.speed,
    required this.range,
    required this.spread,
    required this.pellets,
    required this.mag,
    required this.reload,
    required this.color,
    this.armorPierce = 0.0,
    this.suppressed = false,
  });

  final String id;
  final int slot;
  final String name;
  final int price;
  final String desc;
  final double dmg;
  final double rate;
  final double speed;
  final double range;
  final double spread;
  final int pellets;
  final int mag;
  final double reload;
  final Color color;
  final double armorPierce;
  final bool suppressed;
}

const List<ArenaWeapon> arenaWeaponCatalog = [
  ArenaWeapon(
    id: 'mp5',
    slot: 0,
    name: 'رشاش MP5 التكتيكي',
    price: 0,
    desc: 'ثابت ومتوازن للمواجهات القريبة والمتوسطة.',
    dmg: 18,
    rate: 0.13,
    speed: 980,
    range: 700,
    spread: 0.055,
    pellets: 1,
    mag: 30,
    reload: 1.2,
    color: Color(0xFFFCD34D),
  ),
  ArenaWeapon(
    id: 'ak47',
    slot: 0,
    name: 'بندقية AK-74 المطورة',
    price: 350,
    desc: 'ضرر قوي وطلقة سريعة تخترق الدروع الخفيفة.',
    dmg: 25,
    rate: 0.15,
    speed: 1080,
    range: 820,
    spread: 0.045,
    pellets: 1,
    mag: 32,
    reload: 1.35,
    color: Color(0xFFFB923C),
    armorPierce: 0.2,
  ),
  ArenaWeapon(
    id: 'vector',
    slot: 0,
    name: 'سلاح Vector الخاطف',
    price: 680,
    desc: 'معدل إطلاق ناري جنوني وكاتم صوت جزئي.',
    dmg: 19,
    rate: 0.085,
    speed: 1120,
    range: 740,
    spread: 0.04,
    pellets: 1,
    mag: 40,
    reload: 1.05,
    color: Color(0xFF34D399),
    suppressed: true,
  ),
  ArenaWeapon(
    id: 'm870',
    slot: 1,
    name: 'شوتجن M870 القتالي',
    price: 0,
    desc: '6 شظايا قوية لتمشيط المستودعات.',
    dmg: 13,
    rate: 0.72,
    speed: 880,
    range: 360,
    spread: 0.22,
    pellets: 6,
    mag: 6,
    reload: 1.6,
    color: Color(0xFFF87171),
  ),
  ArenaWeapon(
    id: 'saiga',
    slot: 1,
    name: 'شوتجن Saiga-12 الآلي',
    price: 480,
    desc: 'إطلاق شبه آلي سريع بـ 7 شظايا فتاكة.',
    dmg: 14,
    rate: 0.42,
    speed: 940,
    range: 410,
    spread: 0.19,
    pellets: 7,
    mag: 10,
    reload: 1.45,
    color: Color(0xFFFB7185),
  ),
  ArenaWeapon(
    id: 'm24',
    slot: 2,
    name: 'قناصة M24 القياسية',
    price: 0,
    desc: 'مثالية للقنص من أعلى أبراج المراقبة.',
    dmg: 68,
    rate: 0.95,
    speed: 1650,
    range: 1350,
    spread: 0.008,
    pellets: 1,
    mag: 5,
    reload: 1.8,
    color: Color(0xFF38BDF8),
    armorPierce: 0.35,
  ),
  ArenaWeapon(
    id: 'awm',
    slot: 2,
    name: 'قناصة AWM كاتم الصوت',
    price: 750,
    desc: 'طلقة صامتة لا تكشف موقعك أثناء الاختباء وتخترق الدروع!',
    dmg: 92,
    rate: 0.9,
    speed: 1850,
    range: 1650,
    spread: 0.003,
    pellets: 1,
    mag: 6,
    reload: 1.65,
    color: Color(0xFFA78BFA),
    armorPierce: 0.65,
    suppressed: true,
  ),
  ArenaWeapon(
    id: 'barrett',
    slot: 2,
    name: 'مدفع القنص Barrett .50',
    price: 1200,
    desc: 'أقوى قناصة في اللعبة — طلقة واحدة مدمرة من أي برج.',
    dmg: 118,
    rate: 1.05,
    speed: 2100,
    range: 1900,
    spread: 0.002,
    pellets: 1,
    mag: 5,
    reload: 1.9,
    color: Color(0xFFF43F5E),
    armorPierce: 0.85,
  ),
];

class ArenaWarehouseItem {
  const ArenaWarehouseItem({
    required this.id,
    required this.name,
    required this.price,
    required this.keyLabel,
    required this.desc,
  });

  final String id;
  final String name;
  final int price;
  final String keyLabel;
  final String desc;
}

const List<ArenaWarehouseItem> arenaWarehouseCatalog = [
  ArenaWarehouseItem(
    id: 'forklift',
    name: 'كلارك التحميل القتالي',
    price: 550,
    keyLabel: 'F',
    desc: 'استدعِ كلارك لـ 10ث بسرعة فائقة وصدم المنافسين بضرر 42 نقطة!',
  ),
  ArenaWarehouseItem(
    id: 'pallet_drop',
    name: 'بالتة ساتر فورية (×3)',
    price: 300,
    keyLabel: 'B',
    desc: 'ضع بالتة خشبية فولاذية أمامك فوراً تحميك من الرصاص وتختبئ خلفها.',
  ),
  ArenaWarehouseItem(
    id: 'scanner',
    name: 'سكانر باركود كاشف',
    price: 420,
    keyLabel: 'Q',
    desc: 'موجة مسح تكشف مواقع جميع المختبئين والمموهين في المصنع لمدة 6ث!',
  ),
  ArenaWarehouseItem(
    id: 'safety_vest',
    name: 'درع سيفتي مخزني',
    price: 460,
    keyLabel: 'تلقائي',
    desc: 'يقلل ضرر الطلقات التي تصيبك بنسبة 20% طوال المعركة.',
  ),
  ArenaWarehouseItem(
    id: 'medkit',
    name: 'حقيبة إسعاف صناعي (×2)',
    price: 260,
    keyLabel: 'H',
    desc: 'تعالج +55 صحة وتضيف +20 درع فوراً في وسط الاشتباك.',
  ),
];

class ArenaGear {
  const ArenaGear({
    required this.id,
    required this.name,
    required this.price,
    required this.desc,
  });

  final String id;
  final String name;
  final int price;
  final String desc;
}

const List<ArenaGear> arenaGearCatalog = [
  ArenaGear(
    id: 'armor',
    name: 'درع تكتيكي ثقيل',
    price: 280,
    desc: 'تبدأ كل جولة وعند العودة بـ +35 درع إضافي.',
  ),
  ArenaGear(
    id: 'boots',
    name: 'حذاء العمليات السريع',
    price: 320,
    desc: '+18% سرعة حركة واندفاع في جميع المستويات.',
  ),
  ArenaGear(
    id: 'optic',
    name: 'عدسة قنص حرارية ×4',
    price: 440,
    desc: 'مدى رؤية أبعد مع المنظار + ضرر إضافي +15% من الأبراج.',
  ),
  ArenaGear(
    id: 'ghillie',
    name: 'بدلة التمويه الاحترافية',
    price: 520,
    desc: 'تختفي أسرع وتقل مسافة كشفك من الأعداء داخل المخابئ.',
  ),
];

class ArenaSkin {
  const ArenaSkin({
    required this.id,
    required this.name,
    required this.price,
    required this.body,
    required this.vest,
    required this.accent,
    required this.desc,
  });

  final String id;
  final String name;
  final int price;
  final Color body;
  final Color vest;
  final Color accent;
  final String desc;
}

const List<ArenaSkin> arenaSkinCatalog = [
  ArenaSkin(
    id: 'emerald',
    name: 'الزمرد التكتيكي',
    price: 0,
    body: Color(0xFF10B981),
    vest: Color(0xFF065F46),
    accent: Color(0xFFA7F3D0),
    desc: 'الزي القياسي لعمليات بستانا.',
  ),
  ArenaSkin(
    id: 'ghost',
    name: 'شبح الليل',
    price: 260,
    body: Color(0xFF334155),
    vest: Color(0xFF0F172A),
    accent: Color(0xFF38BDF8),
    desc: 'داكن ومثالي لثلاجات التجميد والمناورات.',
  ),
  ArenaSkin(
    id: 'crimson',
    name: 'صقر الصيانة',
    price: 340,
    body: Color(0xFFDC2626),
    vest: Color(0xFF450A0A),
    accent: Color(0xFFFCA5A5),
    desc: 'ملفت ومهيب في المواجهات.',
  ),
  ArenaSkin(
    id: 'gold',
    name: 'البطل الذهبي',
    price: 850,
    body: Color(0xFFF59E0B),
    vest: Color(0xFF451A03),
    accent: Color(0xFFFEF08A),
    desc: 'زي الأساطير الفائزين بالبطولات.',
  ),
];

const List<ArenaSkin> arenaBotSkins = [
  ArenaSkin(
    id: 'bot_red',
    name: 'منافس',
    price: 0,
    body: Color(0xFFE11D48),
    vest: Color(0xFF4C0519),
    accent: Color(0xFFFDA4AF),
    desc: '',
  ),
  ArenaSkin(
    id: 'bot_blue',
    name: 'منافس',
    price: 0,
    body: Color(0xFF0284C7),
    vest: Color(0xFF082F49),
    accent: Color(0xFF7DD3FC),
    desc: '',
  ),
  ArenaSkin(
    id: 'bot_purple',
    name: 'منافس',
    price: 0,
    body: Color(0xFF7C3AED),
    vest: Color(0xFF2E1065),
    accent: Color(0xFFC4B5FD),
    desc: '',
  ),
  ArenaSkin(
    id: 'bot_lime',
    name: 'منافس',
    price: 0,
    body: Color(0xFF65A30D),
    vest: Color(0xFF1A2E05),
    accent: Color(0xFFBEF264),
    desc: '',
  ),
  ArenaSkin(
    id: 'bot_amber',
    name: 'منافس',
    price: 0,
    body: Color(0xFFB45309),
    vest: Color(0xFF451A03),
    accent: Color(0xFFFCD34D),
    desc: '',
  ),
];

class ArenaProfile {
  const ArenaProfile({
    required this.coins,
    required this.wins,
    required this.matches,
    required this.bestScore,
    required this.ownedWeapons,
    required this.equippedSlots,
    required this.ownedWarehouse,
    required this.ownedGear,
    required this.ownedSkins,
    required this.equippedSkin,
  });

  final int coins;
  final int wins;
  final int matches;
  final int bestScore;
  final List<String> ownedWeapons;
  final List<String> equippedSlots;
  final List<String> ownedWarehouse;
  final List<String> ownedGear;
  final List<String> ownedSkins;
  final String equippedSkin;

  static const ArenaProfile defaults = ArenaProfile(
    coins: 120,
    wins: 0,
    matches: 0,
    bestScore: 0,
    ownedWeapons: ['mp5', 'm870', 'm24'],
    equippedSlots: ['mp5', 'm870', 'm24'],
    ownedWarehouse: [],
    ownedGear: [],
    ownedSkins: ['emerald'],
    equippedSkin: 'emerald',
  );

  ArenaProfile copyWith({
    int? coins,
    int? wins,
    int? matches,
    int? bestScore,
    List<String>? ownedWeapons,
    List<String>? equippedSlots,
    List<String>? ownedWarehouse,
    List<String>? ownedGear,
    List<String>? ownedSkins,
    String? equippedSkin,
  }) {
    return ArenaProfile(
      coins: coins ?? this.coins,
      wins: wins ?? this.wins,
      matches: matches ?? this.matches,
      bestScore: bestScore ?? this.bestScore,
      ownedWeapons: ownedWeapons ?? this.ownedWeapons,
      equippedSlots: equippedSlots ?? this.equippedSlots,
      ownedWarehouse: ownedWarehouse ?? this.ownedWarehouse,
      ownedGear: ownedGear ?? this.ownedGear,
      ownedSkins: ownedSkins ?? this.ownedSkins,
      equippedSkin: equippedSkin ?? this.equippedSkin,
    );
  }

  Map<String, dynamic> toJson() => {
        'coins': coins,
        'wins': wins,
        'matches': matches,
        'bestScore': bestScore,
        'ownedWeapons': ownedWeapons,
        'equippedSlots': equippedSlots,
        'ownedWarehouse': ownedWarehouse,
        'ownedGear': ownedGear,
        'ownedSkins': ownedSkins,
        'equippedSkin': equippedSkin,
      };

  factory ArenaProfile.fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return defaults;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return ArenaProfile(
        coins: (map['coins'] as num?)?.toInt() ?? 120,
        wins: (map['wins'] as num?)?.toInt() ?? 0,
        matches: (map['matches'] as num?)?.toInt() ?? 0,
        bestScore: (map['bestScore'] as num?)?.toInt() ?? 0,
        ownedWeapons: (map['ownedWeapons'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            List<String>.from(defaults.ownedWeapons),
        equippedSlots: (map['equippedSlots'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            List<String>.from(defaults.equippedSlots),
        ownedWarehouse: (map['ownedWarehouse'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        ownedGear: (map['ownedGear'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        ownedSkins: (map['ownedSkins'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            List<String>.from(defaults.ownedSkins),
        equippedSkin: map['equippedSkin']?.toString() ?? 'emerald',
      );
    } catch (_) {
      return defaults;
    }
  }
}

class ArenaObstacle {
  const ArenaObstacle({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.type,
    required this.low,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  final String type;
  final bool low;

  Rect get rect => Rect.fromLTWH(x, y, w, h);
}

class ArenaLadder {
  const ArenaLadder({
    required this.x,
    required this.y,
    required this.side,
  });

  final double x;
  final double y;
  final String side;
}

class ArenaTower {
  const ArenaTower({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.ladders,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  final List<ArenaLadder> ladders;

  Rect get rect => Rect.fromLTWH(x, y, w, h);
}

class ArenaStealthZone {
  const ArenaStealthZone({
    required this.x,
    required this.y,
    required this.r,
    required this.kind,
  });

  final double x;
  final double y;
  final double r;
  final String kind;
}

class ArenaBelt {
  const ArenaBelt({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.vx,
    required this.vy,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  final double vx;
  final double vy;

  Rect get rect => Rect.fromLTWH(x, y, w, h);
}

class ArenaLevelInfo {
  const ArenaLevelInfo({
    required this.id,
    required this.theme,
    required this.name,
  });

  final int id;
  final String theme;
  final String name;
}

const List<ArenaLevelInfo> arenaLevels = [
  ArenaLevelInfo(id: 0, theme: 'production', name: '1 · صالة التصنيع'),
  ArenaLevelInfo(id: 1, theme: 'freezers', name: '2 · الثلاجات (-25° إلى -40°)'),
  ArenaLevelInfo(id: 2, theme: 'supplies', name: '3 · مخزن المستلزمات'),
  ArenaLevelInfo(id: 3, theme: 'spare_parts', name: '4 · مخزن قطع الغيار'),
  ArenaLevelInfo(id: 4, theme: 'packaging', name: '5 · صالة التعبئة'),
  ArenaLevelInfo(id: 5, theme: 'maintenance', name: '6 · ورشة الصيانة'),
  ArenaLevelInfo(id: 6, theme: 'cooling_station', name: '7 · محطة التبريد'),
];

class ArenaStage {
  const ArenaStage({
    required this.id,
    required this.levelIndex,
    required this.subIndex,
    required this.theme,
    required this.name,
    required this.shortTitle,
    required this.desc,
    required this.floorBase,
    required this.floorTint,
    required this.laneColor,
    required this.wallColor,
    required this.wallAccent,
    required this.watermark,
    required this.ambientKind,
    this.iceFactor = 0.0,
    this.belts = const [],
    required this.obstacles,
    required this.towers,
    required this.stealthZones,
  });

  final int id;
  final int levelIndex;
  final int subIndex;
  final String theme;
  final String name;
  final String shortTitle;
  final String desc;
  final Color floorBase;
  final Color floorTint;
  final Color laneColor;
  final Color wallColor;
  final Color wallAccent;
  final String watermark;
  final String ambientKind;
  final double iceFactor;
  final List<ArenaBelt> belts;
  final List<ArenaObstacle> obstacles;
  final List<ArenaTower> towers;
  final List<ArenaStealthZone> stealthZones;
}

const List<Offset> arenaSpawnPoints = [
  Offset(170, 170),
  Offset(arenaWorldW - 170, 170),
  Offset(170, arenaWorldH - 170),
  Offset(arenaWorldW - 170, arenaWorldH - 170),
  Offset(arenaWorldW / 2, 115),
  Offset(arenaWorldW / 2, arenaWorldH - 115),
  Offset(150, arenaWorldH / 2),
  Offset(arenaWorldW - 150, arenaWorldH / 2),
  Offset(660, 145),
  Offset(arenaWorldW - 660, arenaWorldH - 145),
];

const List<ArenaStage> arenaStages = [
  // Level 1: صالة التصنيع
  ArenaStage(
    id: 0,
    levelIndex: 0,
    subIndex: 0,
    theme: 'production',
    name: 'صالة التصنيع — خط الغسيل والفرز الأولي',
    shortTitle: 'م1-أ · خط الفرز',
    desc: 'ماكينات استانلس، سيور حركة دافعة، بخار تصنيع، وستائر عازلة للاختباء.',
    floorBase: Color(0xFF222B36),
    floorTint: Color(0xFF1C242E),
    laneColor: Color(0x4038BDF8),
    wallColor: Color(0xFF0D1520),
    wallAccent: Color(0xFF38BDF8),
    watermark: 'صالة التصنيع',
    ambientKind: 'steam',
    belts: [
      ArenaBelt(x: 420, y: 400, w: 600, h: 68, vx: 115, vy: 0),
      ArenaBelt(x: 1380, y: 1132, w: 600, h: 68, vx: -115, vy: 0),
    ],
    obstacles: [
      ArenaObstacle(x: 380, y: 250, w: 220, h: 88, type: 'machine', low: true),
      ArenaObstacle(x: 1800, y: 250, w: 220, h: 88, type: 'machine', low: true),
      ArenaObstacle(x: 380, y: 1262, w: 220, h: 88, type: 'machine', low: true),
      ArenaObstacle(x: 1800, y: 1262, w: 220, h: 88, type: 'machine', low: true),
      ArenaObstacle(x: 720, y: 600, w: 70, h: 190, type: 'steel', low: false),
      ArenaObstacle(x: 1610, y: 810, w: 70, h: 190, type: 'steel', low: false),
      ArenaObstacle(x: 1080, y: 740, w: 240, h: 120, type: 'conveyor', low: true),
      ArenaObstacle(x: 260, y: 730, w: 110, h: 140, type: 'pallet', low: true),
      ArenaObstacle(x: 2030, y: 730, w: 110, h: 140, type: 'pallet', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1110,
        y: 220,
        w: 180,
        h: 115,
        ladders: [ArenaLadder(x: 1200, y: 335, side: 'bottom')],
      ),
      ArenaTower(
        x: 1110,
        y: 1265,
        w: 180,
        h: 115,
        ladders: [ArenaLadder(x: 1200, y: 1265, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 600, y: 520, r: 68, kind: 'curtain'),
      ArenaStealthZone(x: 1800, y: 520, r: 68, kind: 'curtain'),
      ArenaStealthZone(x: 600, y: 1080, r: 68, kind: 'curtain'),
      ArenaStealthZone(x: 1800, y: 1080, r: 68, kind: 'curtain'),
    ],
  ),
  ArenaStage(
    id: 1,
    levelIndex: 0,
    subIndex: 1,
    theme: 'production',
    name: 'صالة التصنيع — نفق التجهيز والتجميد الأولي (IQF)',
    shortTitle: 'م1-ب · نفق IQF',
    desc: 'أنفاق تجهيز متوازية بسيور سريعة وبرج تفتيش مركزي مزدوج.',
    floorBase: Color(0xFF1E2A38),
    floorTint: Color(0xFF18222E),
    laneColor: Color(0x450EA5E9),
    wallColor: Color(0xFF0A131E),
    wallAccent: Color(0xFF0EA5E9),
    watermark: 'نفق IQF',
    ambientKind: 'steam',
    belts: [
      ArenaBelt(x: 800, y: 490, w: 800, h: 66, vx: 135, vy: 0),
      ArenaBelt(x: 800, y: 1044, w: 800, h: 66, vx: -135, vy: 0),
    ],
    obstacles: [
      ArenaObstacle(x: 340, y: 290, w: 260, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 1800, y: 290, w: 260, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 340, y: 1220, w: 260, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 1800, y: 1220, w: 260, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 700, y: 700, w: 140, h: 200, type: 'machine', low: false),
      ArenaObstacle(x: 1560, y: 700, w: 140, h: 200, type: 'machine', low: false),
      ArenaObstacle(x: 310, y: 735, w: 110, h: 130, type: 'crate', low: true),
      ArenaObstacle(x: 1980, y: 735, w: 110, h: 130, type: 'crate', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1100,
        y: 720,
        w: 200,
        h: 160,
        ladders: [
          ArenaLadder(x: 1200, y: 720, side: 'top'),
          ArenaLadder(x: 1200, y: 880, side: 'bottom'),
        ],
      ),
      ArenaTower(
        x: 900,
        y: 260,
        w: 120,
        h: 130,
        ladders: [ArenaLadder(x: 960, y: 390, side: 'bottom')],
      ),
      ArenaTower(
        x: 1380,
        y: 1210,
        w: 120,
        h: 130,
        ladders: [ArenaLadder(x: 1440, y: 1210, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 540, y: 800, r: 72, kind: 'curtain'),
      ArenaStealthZone(x: 1860, y: 800, r: 72, kind: 'curtain'),
      ArenaStealthZone(x: 1200, y: 290, r: 70, kind: 'curtain'),
      ArenaStealthZone(x: 1200, y: 1310, r: 70, kind: 'curtain'),
    ],
  ),

  // Level 2: الثلاجات
  ArenaStage(
    id: 2,
    levelIndex: 1,
    subIndex: 0,
    theme: 'freezers',
    name: 'الثلاجات — ثلاجة التجميد السريع (-25°م)',
    shortTitle: 'م2-أ · ثلاجة -25°',
    desc: 'ألواح عزل جليدية، ستائر PVC للاختباء، وتساقط بلّورات الصقيع.',
    floorBase: Color(0xFF132436),
    floorTint: Color(0xFF0E1C2B),
    laneColor: Color(0x4D7DD3FC),
    wallColor: Color(0xFF07111C),
    wallAccent: Color(0xFF7DD3FC),
    watermark: 'ثلاجة -25°',
    ambientKind: 'frost',
    iceFactor: 0.4,
    obstacles: [
      ArenaObstacle(x: 340, y: 280, w: 190, h: 110, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 1870, y: 280, w: 190, h: 110, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 340, y: 1210, w: 190, h: 110, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 1870, y: 1210, w: 190, h: 110, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 1080, y: 380, w: 240, h: 100, type: 'pallet', low: true),
      ArenaObstacle(x: 1080, y: 1120, w: 240, h: 100, type: 'pallet', low: true),
      ArenaObstacle(x: 700, y: 700, w: 90, h: 200, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 1610, y: 700, w: 90, h: 200, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 1100, y: 740, w: 200, h: 120, type: 'pallet', low: true),
    ],
    towers: [
      ArenaTower(
        x: 880,
        y: 490,
        w: 130,
        h: 140,
        ladders: [ArenaLadder(x: 945, y: 630, side: 'bottom')],
      ),
      ArenaTower(
        x: 1390,
        y: 970,
        w: 130,
        h: 140,
        ladders: [ArenaLadder(x: 1455, y: 970, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 560, y: 800, r: 74, kind: 'curtain'),
      ArenaStealthZone(x: 1840, y: 800, r: 74, kind: 'curtain'),
      ArenaStealthZone(x: 780, y: 330, r: 70, kind: 'curtain'),
      ArenaStealthZone(x: 1620, y: 330, r: 70, kind: 'curtain'),
    ],
  ),
  ArenaStage(
    id: 3,
    levelIndex: 1,
    subIndex: 1,
    theme: 'freezers',
    name: 'الثلاجات — نفق التخزين العميق (-40°م)',
    shortTitle: 'م2-ب · تخزين -40°',
    desc: 'برودة قارسة بأرضية زلقة تضيف انزلاقاً حقيقياً في الحركة.',
    floorBase: Color(0xFF0F1F30),
    floorTint: Color(0xFF0B1725),
    laneColor: Color(0x5538BDF8),
    wallColor: Color(0xFF050C16),
    wallAccent: Color(0xFF38BDF8),
    watermark: '-40°م عميق',
    ambientKind: 'blizzard',
    iceFactor: 0.85,
    obstacles: [
      ArenaObstacle(x: 390, y: 310, w: 130, h: 180, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 1880, y: 310, w: 130, h: 180, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 390, y: 1110, w: 130, h: 180, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 1880, y: 1110, w: 130, h: 180, type: 'freezer_wall', low: false),
      ArenaObstacle(x: 940, y: 300, w: 200, h: 90, type: 'pallet', low: true),
      ArenaObstacle(x: 1260, y: 1210, w: 200, h: 90, type: 'pallet', low: true),
      ArenaObstacle(x: 940, y: 1210, w: 200, h: 90, type: 'pallet', low: true),
      ArenaObstacle(x: 1260, y: 300, w: 200, h: 90, type: 'pallet', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1100,
        y: 710,
        w: 200,
        h: 180,
        ladders: [
          ArenaLadder(x: 1100, y: 800, side: 'left'),
          ArenaLadder(x: 1300, y: 800, side: 'right'),
        ],
      ),
      ArenaTower(
        x: 660,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 660, y: 800, side: 'left')],
      ),
      ArenaTower(
        x: 1625,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 1740, y: 800, side: 'right')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 880, y: 580, r: 70, kind: 'curtain'),
      ArenaStealthZone(x: 1520, y: 580, r: 70, kind: 'curtain'),
      ArenaStealthZone(x: 880, y: 1020, r: 70, kind: 'curtain'),
      ArenaStealthZone(x: 1520, y: 1020, r: 70, kind: 'curtain'),
    ],
  ),

  // Level 3: مخزن المستلزمات
  ArenaStage(
    id: 4,
    levelIndex: 2,
    subIndex: 0,
    theme: 'supplies',
    name: 'مخزن المستلزمات — جناح الكراتين والأكياس',
    shortTitle: 'م3-أ · الكراتين',
    desc: 'رفوف مخازن مرتفعة، طبالي كراتين بباركود، وأبراج جرد عالية.',
    floorBase: Color(0xFF23262E),
    floorTint: Color(0xFF1D2028),
    laneColor: Color(0x47F59E0B),
    wallColor: Color(0xFF111318),
    wallAccent: Color(0xFFF59E0B),
    watermark: 'المستلزمات',
    ambientKind: 'dust',
    obstacles: [
      ArenaObstacle(x: 390, y: 290, w: 300, h: 82, type: 'rack', low: false),
      ArenaObstacle(x: 1710, y: 290, w: 300, h: 82, type: 'rack', low: false),
      ArenaObstacle(x: 390, y: 1228, w: 300, h: 82, type: 'rack', low: false),
      ArenaObstacle(x: 1710, y: 1228, w: 300, h: 82, type: 'rack', low: false),
      ArenaObstacle(x: 780, y: 540, w: 200, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 1420, y: 540, w: 200, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 780, y: 970, w: 200, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 1420, y: 970, w: 200, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 1110, y: 740, w: 180, h: 120, type: 'pallet', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1100,
        y: 230,
        w: 200,
        h: 115,
        ladders: [ArenaLadder(x: 1200, y: 345, side: 'bottom')],
      ),
      ArenaTower(
        x: 1100,
        y: 1255,
        w: 200,
        h: 115,
        ladders: [ArenaLadder(x: 1200, y: 1255, side: 'top')],
      ),
      ArenaTower(
        x: 420,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 535, y: 800, side: 'right')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 1920, y: 800, r: 74, kind: 'tarp'),
      ArenaStealthZone(x: 580, y: 510, r: 66, kind: 'tarp'),
      ArenaStealthZone(x: 1820, y: 510, r: 66, kind: 'tarp'),
      ArenaStealthZone(x: 580, y: 1090, r: 66, kind: 'bush'),
    ],
  ),
  ArenaStage(
    id: 5,
    levelIndex: 2,
    subIndex: 1,
    theme: 'supplies',
    name: 'مخزن المستلزمات — ساحة الرولات والـ Stretch Film',
    shortTitle: 'م3-ب · الرولات',
    desc: 'أسطوانات رولات بلاستيك وفويل عملاقة تحجب النيران وممرات ملتوية.',
    floorBase: Color(0xFF21252C),
    floorTint: Color(0xFF1B1F26),
    laneColor: Color(0x47FBBF24),
    wallColor: Color(0xFF101216),
    wallAccent: Color(0xFFFBBF24),
    watermark: 'الرولات',
    ambientKind: 'dust',
    obstacles: [
      ArenaObstacle(x: 410, y: 310, w: 140, h: 140, type: 'roll', low: true),
      ArenaObstacle(x: 1850, y: 310, w: 140, h: 140, type: 'roll', low: true),
      ArenaObstacle(x: 410, y: 1150, w: 140, h: 140, type: 'roll', low: true),
      ArenaObstacle(x: 1850, y: 1150, w: 140, h: 140, type: 'roll', low: true),
      ArenaObstacle(x: 1050, y: 400, w: 300, h: 82, type: 'rack', low: false),
      ArenaObstacle(x: 1050, y: 1118, w: 300, h: 82, type: 'rack', low: false),
      ArenaObstacle(x: 700, y: 730, w: 140, h: 140, type: 'roll', low: true),
      ArenaObstacle(x: 1560, y: 730, w: 140, h: 140, type: 'roll', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1120,
        y: 725,
        w: 160,
        h: 150,
        ladders: [
          ArenaLadder(x: 1120, y: 800, side: 'left'),
          ArenaLadder(x: 1280, y: 800, side: 'right'),
        ],
      ),
      ArenaTower(
        x: 700,
        y: 280,
        w: 120,
        h: 120,
        ladders: [ArenaLadder(x: 760, y: 400, side: 'bottom')],
      ),
      ArenaTower(
        x: 1580,
        y: 1200,
        w: 120,
        h: 120,
        ladders: [ArenaLadder(x: 1640, y: 1200, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 290, y: 800, r: 72, kind: 'tarp'),
      ArenaStealthZone(x: 2110, y: 800, r: 72, kind: 'tarp'),
      ArenaStealthZone(x: 960, y: 800, r: 64, kind: 'tarp'),
      ArenaStealthZone(x: 1440, y: 800, r: 64, kind: 'tarp'),
    ],
  ),

  // Level 4: مخزن قطع الغيار
  ArenaStage(
    id: 6,
    levelIndex: 3,
    subIndex: 0,
    theme: 'spare_parts',
    name: 'مخزن قطع الغيار — رفوف التروس والمحركات الثقيلة',
    shortTitle: 'م4-أ · المحركات',
    desc: 'رفوف حديدية ثقيلة وبراميل زيوت هيدروليك وصناديق عدة.',
    floorBase: Color(0xFF1C2026),
    floorTint: Color(0xFF161A1F),
    laneColor: Color(0x47F97316),
    wallColor: Color(0xFF0C0F13),
    wallAccent: Color(0xFFF97316),
    watermark: 'قطع الغيار',
    ambientKind: 'dust',
    obstacles: [
      ArenaObstacle(x: 360, y: 290, w: 280, h: 84, type: 'rack', low: false),
      ArenaObstacle(x: 1760, y: 290, w: 280, h: 84, type: 'rack', low: false),
      ArenaObstacle(x: 360, y: 1226, w: 280, h: 84, type: 'rack', low: false),
      ArenaObstacle(x: 1760, y: 1226, w: 280, h: 84, type: 'rack', low: false),
      ArenaObstacle(x: 780, y: 480, w: 130, h: 130, type: 'barrel', low: true),
      ArenaObstacle(x: 1490, y: 480, w: 130, h: 130, type: 'barrel', low: true),
      ArenaObstacle(x: 780, y: 990, w: 130, h: 130, type: 'barrel', low: true),
      ArenaObstacle(x: 1490, y: 990, w: 130, h: 130, type: 'barrel', low: true),
      ArenaObstacle(x: 1090, y: 730, w: 220, h: 140, type: 'crate', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1120,
        y: 220,
        w: 160,
        h: 125,
        ladders: [ArenaLadder(x: 1200, y: 345, side: 'bottom')],
      ),
      ArenaTower(
        x: 1120,
        y: 1255,
        w: 160,
        h: 125,
        ladders: [ArenaLadder(x: 1200, y: 1255, side: 'top')],
      ),
      ArenaTower(
        x: 490,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 605, y: 800, side: 'right')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 1860, y: 800, r: 74, kind: 'tarp'),
      ArenaStealthZone(x: 300, y: 800, r: 70, kind: 'tarp'),
      ArenaStealthZone(x: 1200, y: 520, r: 68, kind: 'tarp'),
      ArenaStealthZone(x: 1200, y: 1080, r: 68, kind: 'tarp'),
    ],
  ),
  ArenaStage(
    id: 7,
    levelIndex: 3,
    subIndex: 1,
    theme: 'spare_parts',
    name: 'مخزن قطع الغيار — قسم المحابس واللوحات الكهربائية',
    shortTitle: 'م4-ب · اللوحات',
    desc: 'لوحات تحكم كهربائية بأضواء تحذير وكابينات محابس.',
    floorBase: Color(0xFF181E27),
    floorTint: Color(0xFF131820),
    laneColor: Color(0x4DEAB308),
    wallColor: Color(0xFF0A0D12),
    wallAccent: Color(0xFFEAB308),
    watermark: 'اللوحات',
    ambientKind: 'sparks',
    obstacles: [
      ArenaObstacle(x: 400, y: 290, w: 200, h: 95, type: 'panel', low: false),
      ArenaObstacle(x: 1800, y: 290, w: 200, h: 95, type: 'panel', low: false),
      ArenaObstacle(x: 400, y: 1215, w: 200, h: 95, type: 'panel', low: false),
      ArenaObstacle(x: 1800, y: 1215, w: 200, h: 95, type: 'panel', low: false),
      ArenaObstacle(x: 720, y: 700, w: 92, h: 200, type: 'panel', low: false),
      ArenaObstacle(x: 1588, y: 700, w: 92, h: 200, type: 'panel', low: false),
      ArenaObstacle(x: 1080, y: 400, w: 240, h: 86, type: 'crate', low: true),
      ArenaObstacle(x: 1080, y: 1114, w: 240, h: 86, type: 'crate', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1110,
        y: 720,
        w: 180,
        h: 160,
        ladders: [
          ArenaLadder(x: 1200, y: 720, side: 'top'),
          ArenaLadder(x: 1200, y: 880, side: 'bottom'),
        ],
      ),
      ArenaTower(
        x: 860,
        y: 260,
        w: 120,
        h: 125,
        ladders: [ArenaLadder(x: 920, y: 385, side: 'bottom')],
      ),
      ArenaTower(
        x: 1420,
        y: 1215,
        w: 120,
        h: 125,
        ladders: [ArenaLadder(x: 1480, y: 1215, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 520, y: 800, r: 72, kind: 'tarp'),
      ArenaStealthZone(x: 1880, y: 800, r: 72, kind: 'tarp'),
      ArenaStealthZone(x: 960, y: 580, r: 66, kind: 'tarp'),
      ArenaStealthZone(x: 1440, y: 1020, r: 66, kind: 'tarp'),
    ],
  ),

  // Level 5: صالة التعبئة
  ArenaStage(
    id: 8,
    levelIndex: 4,
    subIndex: 0,
    theme: 'packaging',
    name: 'صالة التعبئة — خطوط الموازين والتغليف الحراري',
    shortTitle: 'م5-أ · الموازين',
    desc: 'أرضية إيبوكسي نظيفة، سيور تعبئة متقابلة، وماكينات لحام حراري.',
    floorBase: Color(0xFF18282B),
    floorTint: Color(0xFF132124),
    laneColor: Color(0x4710B981),
    wallColor: Color(0xFF0A1517),
    wallAccent: Color(0xFF10B981),
    watermark: 'صالة التعبئة',
    ambientKind: 'dust',
    belts: [
      ArenaBelt(x: 460, y: 410, w: 580, h: 64, vx: 125, vy: 0),
      ArenaBelt(x: 1360, y: 410, w: 580, h: 64, vx: -125, vy: 0),
      ArenaBelt(x: 460, y: 1126, w: 580, h: 64, vx: 125, vy: 0),
      ArenaBelt(x: 1360, y: 1126, w: 580, h: 64, vx: -125, vy: 0),
    ],
    obstacles: [
      ArenaObstacle(x: 380, y: 260, w: 200, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 1820, y: 260, w: 200, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 380, y: 1250, w: 200, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 1820, y: 1250, w: 200, h: 90, type: 'conveyor', low: true),
      ArenaObstacle(x: 1070, y: 730, w: 260, h: 140, type: 'machine', low: false),
      ArenaObstacle(x: 690, y: 725, w: 115, h: 150, type: 'pallet', low: true),
      ArenaObstacle(x: 1595, y: 725, w: 115, h: 150, type: 'pallet', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1110,
        y: 230,
        w: 180,
        h: 115,
        ladders: [ArenaLadder(x: 1200, y: 345, side: 'bottom')],
      ),
      ArenaTower(
        x: 1110,
        y: 1255,
        w: 180,
        h: 115,
        ladders: [ArenaLadder(x: 1200, y: 1255, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 490, y: 800, r: 72, kind: 'curtain'),
      ArenaStealthZone(x: 1910, y: 800, r: 72, kind: 'curtain'),
      ArenaStealthZone(x: 940, y: 550, r: 64, kind: 'tarp'),
      ArenaStealthZone(x: 1460, y: 1050, r: 64, kind: 'tarp'),
    ],
  ),
  ArenaStage(
    id: 9,
    levelIndex: 4,
    subIndex: 1,
    theme: 'packaging',
    name: 'صالة التعبئة — ساحة التحزيم والتسليم النهائي',
    shortTitle: 'م5-ب · التحزيم',
    desc: 'طبالي تصدير جاهزة للشحن ورولات تحزيم وبرج مراقبة جودة.',
    floorBase: Color(0xFF1B2A2B),
    floorTint: Color(0xFF152224),
    laneColor: Color(0x4734D399),
    wallColor: Color(0xFF0B1718),
    wallAccent: Color(0xFF34D399),
    watermark: 'التحزيم',
    ambientKind: 'dust',
    belts: [
      ArenaBelt(x: 860, y: 500, w: 680, h: 64, vx: 130, vy: 0),
    ],
    obstacles: [
      ArenaObstacle(x: 340, y: 290, w: 240, h: 95, type: 'pallet', low: true),
      ArenaObstacle(x: 1820, y: 290, w: 240, h: 95, type: 'pallet', low: true),
      ArenaObstacle(x: 340, y: 1215, w: 240, h: 95, type: 'pallet', low: true),
      ArenaObstacle(x: 1820, y: 1215, w: 240, h: 95, type: 'pallet', low: true),
      ArenaObstacle(x: 700, y: 720, w: 135, h: 135, type: 'roll', low: true),
      ArenaObstacle(x: 1565, y: 720, w: 135, h: 135, type: 'roll', low: true),
      ArenaObstacle(x: 1040, y: 1030, w: 320, h: 86, type: 'conveyor', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1100,
        y: 715,
        w: 200,
        h: 165,
        ladders: [
          ArenaLadder(x: 1100, y: 798, side: 'left'),
          ArenaLadder(x: 1300, y: 798, side: 'right'),
        ],
      ),
      ArenaTower(
        x: 780,
        y: 260,
        w: 125,
        h: 125,
        ladders: [ArenaLadder(x: 842, y: 385, side: 'bottom')],
      ),
      ArenaTower(
        x: 1495,
        y: 1215,
        w: 125,
        h: 125,
        ladders: [ArenaLadder(x: 1557, y: 1215, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 450, y: 800, r: 74, kind: 'curtain'),
      ArenaStealthZone(x: 1950, y: 800, r: 74, kind: 'curtain'),
      ArenaStealthZone(x: 1200, y: 300, r: 68, kind: 'tarp'),
      ArenaStealthZone(x: 1200, y: 1300, r: 68, kind: 'tarp'),
    ],
  ),

  // Level 6: ورشة الصيانة
  ArenaStage(
    id: 10,
    levelIndex: 5,
    subIndex: 0,
    theme: 'maintenance',
    name: 'ورشة الصيانة — قسم اللحام والمخارط',
    shortTitle: 'م6-أ · اللحام',
    desc: 'أرضية زيتية، مخارط CNC، شرارات لحام متطايرة، وأسطوانات غاز.',
    floorBase: Color(0xFF241F1D),
    floorTint: Color(0xFF1D1816),
    laneColor: Color(0x4DF97316),
    wallColor: Color(0xFF130F0D),
    wallAccent: Color(0xFFFB923C),
    watermark: 'ورشة الصيانة',
    ambientKind: 'sparks',
    obstacles: [
      ArenaObstacle(x: 360, y: 280, w: 220, h: 105, type: 'machine', low: false),
      ArenaObstacle(x: 1820, y: 280, w: 220, h: 105, type: 'machine', low: false),
      ArenaObstacle(x: 360, y: 1215, w: 220, h: 105, type: 'machine', low: false),
      ArenaObstacle(x: 1820, y: 1215, w: 220, h: 105, type: 'machine', low: false),
      ArenaObstacle(x: 700, y: 650, w: 125, h: 125, type: 'barrel', low: true),
      ArenaObstacle(x: 1575, y: 825, w: 125, h: 125, type: 'barrel', low: true),
      ArenaObstacle(x: 1090, y: 730, w: 220, h: 140, type: 'steel', low: false),
      ArenaObstacle(x: 1110, y: 400, w: 180, h: 82, type: 'crate', low: true),
      ArenaObstacle(x: 1110, y: 1118, w: 180, h: 82, type: 'crate', low: true),
    ],
    towers: [
      ArenaTower(
        x: 880,
        y: 240,
        w: 140,
        h: 125,
        ladders: [ArenaLadder(x: 950, y: 365, side: 'bottom')],
      ),
      ArenaTower(
        x: 1380,
        y: 1235,
        w: 140,
        h: 125,
        ladders: [ArenaLadder(x: 1450, y: 1235, side: 'top')],
      ),
      ArenaTower(
        x: 430,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 545, y: 800, side: 'right')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 1890, y: 800, r: 74, kind: 'tarp'),
      ArenaStealthZone(x: 880, y: 1050, r: 68, kind: 'tarp'),
      ArenaStealthZone(x: 1520, y: 550, r: 68, kind: 'tarp'),
    ],
  ),
  ArenaStage(
    id: 11,
    levelIndex: 5,
    subIndex: 1,
    theme: 'maintenance',
    name: 'ورشة الصيانة — حوض عمرة الكلاركات والضواغط',
    shortTitle: 'م6-ب · العمرة',
    desc: 'منصات صيانة الكلاركات وشرارات صيانة في اشتباك تكتيكي.',
    floorBase: Color(0xFF201D1B),
    floorTint: Color(0xFF191614),
    laneColor: Color(0x4DEAB308),
    wallColor: Color(0xFF100E0C),
    wallAccent: Color(0xFFF59E0B),
    watermark: 'العمرة',
    ambientKind: 'sparks',
    obstacles: [
      ArenaObstacle(x: 390, y: 310, w: 240, h: 90, type: 'steel', low: false),
      ArenaObstacle(x: 1770, y: 310, w: 240, h: 90, type: 'steel', low: false),
      ArenaObstacle(x: 390, y: 1200, w: 240, h: 90, type: 'steel', low: false),
      ArenaObstacle(x: 1770, y: 1200, w: 240, h: 90, type: 'steel', low: false),
      ArenaObstacle(x: 780, y: 490, w: 170, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 1450, y: 490, w: 170, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 780, y: 1020, w: 170, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 1450, y: 1020, w: 170, h: 90, type: 'crate', low: true),
      ArenaObstacle(x: 320, y: 730, w: 125, h: 140, type: 'barrel', low: true),
      ArenaObstacle(x: 1955, y: 730, w: 125, h: 140, type: 'barrel', low: true),
    ],
    towers: [
      ArenaTower(
        x: 1090,
        y: 710,
        w: 220,
        h: 180,
        ladders: [
          ArenaLadder(x: 1200, y: 710, side: 'top'),
          ArenaLadder(x: 1200, y: 890, side: 'bottom'),
        ],
      ),
      ArenaTower(
        x: 680,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 680, y: 800, side: 'left')],
      ),
      ArenaTower(
        x: 1605,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 1720, y: 800, side: 'right')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 1200, y: 310, r: 74, kind: 'tarp'),
      ArenaStealthZone(x: 1200, y: 1290, r: 74, kind: 'tarp'),
      ArenaStealthZone(x: 590, y: 550, r: 66, kind: 'tarp'),
      ArenaStealthZone(x: 1810, y: 1050, r: 66, kind: 'tarp'),
    ],
  ),

  // Level 7: محطة التبريد
  ArenaStage(
    id: 12,
    levelIndex: 6,
    subIndex: 0,
    theme: 'cooling_station',
    name: 'محطة التبريد — قاعة الكمبريسرات والمكثفات',
    shortTitle: 'م7-أ · الكمبريسرات',
    desc: 'ضواغط عملاقة بمراوح تبريد دوّارة وخزانات أمونيا وبخار متصاعد.',
    floorBase: Color(0xFF121B26),
    floorTint: Color(0xFF0D151F),
    laneColor: Color(0x4D22D3EE),
    wallColor: Color(0xFF070C12),
    wallAccent: Color(0xFF22D3EE),
    watermark: 'محطة التبريد',
    ambientKind: 'steam',
    obstacles: [
      ArenaObstacle(x: 360, y: 280, w: 210, h: 120, type: 'tank', low: false),
      ArenaObstacle(x: 1830, y: 280, w: 210, h: 120, type: 'tank', low: false),
      ArenaObstacle(x: 360, y: 1200, w: 210, h: 120, type: 'tank', low: false),
      ArenaObstacle(x: 1830, y: 1200, w: 210, h: 120, type: 'tank', low: false),
      ArenaObstacle(x: 770, y: 490, w: 180, h: 110, type: 'machine', low: true),
      ArenaObstacle(x: 1450, y: 490, w: 180, h: 110, type: 'machine', low: true),
      ArenaObstacle(x: 770, y: 1000, w: 180, h: 110, type: 'machine', low: true),
      ArenaObstacle(x: 1450, y: 1000, w: 180, h: 110, type: 'machine', low: true),
      ArenaObstacle(x: 1090, y: 740, w: 220, h: 120, type: 'panel', low: false),
    ],
    towers: [
      ArenaTower(
        x: 1110,
        y: 230,
        w: 180,
        h: 120,
        ladders: [ArenaLadder(x: 1200, y: 350, side: 'bottom')],
      ),
      ArenaTower(
        x: 1110,
        y: 1250,
        w: 180,
        h: 120,
        ladders: [ArenaLadder(x: 1200, y: 1250, side: 'top')],
      ),
      ArenaTower(
        x: 490,
        y: 730,
        w: 115,
        h: 140,
        ladders: [ArenaLadder(x: 490, y: 800, side: 'left')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 1880, y: 800, r: 74, kind: 'curtain'),
      ArenaStealthZone(x: 940, y: 800, r: 66, kind: 'curtain'),
      ArenaStealthZone(x: 1460, y: 800, r: 66, kind: 'curtain'),
    ],
  ),
  ArenaStage(
    id: 13,
    levelIndex: 6,
    subIndex: 1,
    theme: 'cooling_station',
    name: 'محطة التبريد — شبكة المواسير والغلايات العلوية',
    shortTitle: 'م7-ب · المواسير',
    desc: 'المواجهة النهائية بين خزانات الضغط وجسور المراقبة العالية.',
    floorBase: Color(0xFF101822),
    floorTint: Color(0xFF0B121A),
    laneColor: Color(0x4DFACC15),
    wallColor: Color(0xFF050A10),
    wallAccent: Color(0xFFFACC15),
    watermark: 'المواسير',
    ambientKind: 'steam',
    obstacles: [
      ArenaObstacle(x: 340, y: 280, w: 260, h: 105, type: 'tank', low: false),
      ArenaObstacle(x: 1800, y: 280, w: 260, h: 105, type: 'tank', low: false),
      ArenaObstacle(x: 340, y: 1215, w: 260, h: 105, type: 'tank', low: false),
      ArenaObstacle(x: 1800, y: 1215, w: 260, h: 105, type: 'tank', low: false),
      ArenaObstacle(x: 720, y: 700, w: 125, h: 200, type: 'tank', low: false),
      ArenaObstacle(x: 1555, y: 700, w: 125, h: 200, type: 'tank', low: false),
      ArenaObstacle(x: 1080, y: 380, w: 240, h: 90, type: 'panel', low: false),
      ArenaObstacle(x: 1080, y: 1130, w: 240, h: 90, type: 'panel', low: false),
    ],
    towers: [
      ArenaTower(
        x: 1090,
        y: 710,
        w: 220,
        h: 180,
        ladders: [
          ArenaLadder(x: 1200, y: 710, side: 'top'),
          ArenaLadder(x: 1200, y: 890, side: 'bottom'),
          ArenaLadder(x: 1090, y: 800, side: 'left'),
          ArenaLadder(x: 1310, y: 800, side: 'right'),
        ],
      ),
      ArenaTower(
        x: 800,
        y: 250,
        w: 125,
        h: 125,
        ladders: [ArenaLadder(x: 862, y: 375, side: 'bottom')],
      ),
      ArenaTower(
        x: 1475,
        y: 1225,
        w: 125,
        h: 125,
        ladders: [ArenaLadder(x: 1537, y: 1225, side: 'top')],
      ),
    ],
    stealthZones: [
      ArenaStealthZone(x: 430, y: 800, r: 74, kind: 'curtain'),
      ArenaStealthZone(x: 1970, y: 800, r: 74, kind: 'curtain'),
      ArenaStealthZone(x: 940, y: 550, r: 66, kind: 'tarp'),
      ArenaStealthZone(x: 1460, y: 1050, r: 66, kind: 'tarp'),
    ],
  ),
];

class ArenaOpenRoom {
  const ArenaOpenRoom({
    required this.id,
    required this.title,
    required this.hostName,
    required this.hostPeerId,
    required this.stageIdx,
    required this.categoryKey,
    required this.lives,
    required this.maxPlayers,
    required this.durationSec,
    required this.difficulty,
    required this.status,
    required this.playersCount,
    required this.updatedAtMs,
    this.botCount = 0,
  });

  final String id;
  final String title;
  final String hostName;
  final String hostPeerId;
  final int stageIdx;
  final String categoryKey;
  final int lives;
  final int maxPlayers;
  final int durationSec;
  final String difficulty;
  final String status;
  final int playersCount;
  final int updatedAtMs;
  final int botCount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'hostName': hostName,
        'hostPeerId': hostPeerId,
        'stageIdx': stageIdx,
        'categoryKey': categoryKey,
        'lives': lives,
        'maxPlayers': maxPlayers,
        'durationSec': durationSec,
        'difficulty': difficulty,
        'status': status,
        'playersCount': playersCount,
        'updatedAtMs': updatedAtMs,
        'botCount': botCount,
      };

  factory ArenaOpenRoom.fromJson(Map<String, dynamic> map) {
    return ArenaOpenRoom(
      id: map['id']?.toString() ?? 'quick',
      title: map['title']?.toString() ?? 'غرفة بستانا',
      hostName: map['hostName']?.toString() ?? 'لاعب',
      hostPeerId: map['hostPeerId']?.toString() ?? '',
      stageIdx: ((map['stageIdx'] as num?)?.toInt() ?? 0).clamp(0, arenaStages.length - 1),
      categoryKey: map['categoryKey']?.toString() ?? 'warehouse',
      lives: (map['lives'] as num?)?.toInt() ?? 3,
      maxPlayers: (map['maxPlayers'] as num?)?.toInt() ?? 8,
      durationSec: (map['durationSec'] as num?)?.toInt() ?? 180,
      difficulty: map['difficulty']?.toString() ?? 'medium',
      status: map['status']?.toString() ?? 'waiting',
      playersCount: (map['playersCount'] as num?)?.toInt() ?? 1,
      updatedAtMs: (map['updatedAtMs'] as num?)?.toInt() ?? 0,
      botCount: ((map['botCount'] as num?)?.toInt() ?? 0).clamp(0, 9),
    );
  }
}

class ArenaFighter {
  ArenaFighter({
    required this.id,
    required this.name,
    required this.skin,
    required this.isPlayer,
    required this.isRemote,
    required this.x,
    required this.y,
    required this.lives,
    required this.weapons,
    this.shield = 0,
    this.palletCharges = 0,
    this.medkitCharges = 0,
    this.strafeDir = 1,
  }) : ammo = weapons.map((w) => w.mag).toList();

  final String id;
  final String name;
  final ArenaSkin skin;
  final bool isPlayer;
  final bool isRemote;
  double x;
  double y;
  double r = arenaPlayerRadius;
  double angle = 0;
  double hp = 100;
  double maxHp = 100;
  double shield;
  int lives;
  int deaths = 0;
  int kills = 0;
  int score = 0;
  bool alive = true;
  bool eliminated = false;
  double respawnTimer = 0;
  double invulnTimer = 1.6;
  double speedBoostTimer = 0;
  int elevation = 0;
  int towerIdx = -1;
  bool crouching = false;
  bool hidden = false;
  double revealedTimer = 0;
  double forkliftTimer = 0;
  double forkliftCd = 0;
  double ramCd = 0;
  double scannerCd = 0;
  double damageBoostTimer = 0;
  int palletCharges;
  int medkitCharges;
  final List<ArenaWeapon> weapons;
  int wpnIdx = 0;
  List<int> ammo;
  double fireCd = 0;
  double reloadTimer = 0;
  double dashCd = 0;
  double dashTimer = 0;
  double dashVx = 0;
  double dashVy = 0;
  double vx = 0;
  double vy = 0;
  double hitFlash = 0;
  double muzzleFlash = 0;
  double walkPhase = 0;
  double strafeDir;
  double strafeTimer = 1.2;
  double wanderAngle = 0;
  double wanderTimer = 0.6;
  double lastRemoteSeen = 0;
}

class ArenaBullet {
  ArenaBullet({
    required this.x,
    required this.y,
    required this.px,
    required this.py,
    required this.vx,
    required this.vy,
    required this.dmg,
    required this.armorPierce,
    required this.ownerId,
    required this.elevation,
    required this.color,
    required this.maxDist,
    this.slot = 0,
  });

  double x;
  double y;
  double px;
  double py;
  final double vx;
  final double vy;
  final double dmg;
  final double armorPierce;
  final String ownerId;
  final int elevation;
  final Color color;
  final double maxDist;
  final int slot;
  double traveled = 0;
}

class ArenaPickup {
  ArenaPickup({
    required this.x,
    required this.y,
    required this.type,
    this.bob = 0,
  });

  final double x;
  final double y;
  final String type;
  double bob;
}

class ArenaAirDrop {
  ArenaAirDrop({
    required this.x,
    required this.y,
  });

  final double x;
  final double y;
  double altitude = 1.0;
  bool landed = false;
  double pulse = 0;
  double life = 45.0;
}

class ArenaDeployedPallet {
  ArenaDeployedPallet({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  double hp = 180;
  double life = 32;

  Rect get rect => Rect.fromLTWH(x, y, w, h);
}

class ArenaParticle {
  ArenaParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.r,
    required this.color,
    required this.life,
    required this.maxLife,
  });

  double x;
  double y;
  double vx;
  double vy;
  final double r;
  final Color color;
  double life;
  final double maxLife;
}

class ArenaFloatText {
  ArenaFloatText({
    required this.x,
    required this.y,
    required this.text,
    required this.color,
    this.size = 13,
  });

  double x;
  double y;
  final String text;
  final Color color;
  final double size;
  double life = 0.9;
  final double maxLife = 0.9;
}

class ArenaScanPulse {
  ArenaScanPulse({
    required this.x,
    required this.y,
  });

  final double x;
  final double y;
  double r = 20;
  final double maxR = 1250;
  double life = 0.9;
}
