import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/arena_models.dart';

class ArenaMote {
  ArenaMote({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.r,
    required this.alpha,
  });

  double x;
  double y;
  double vx;
  double vy;
  final double r;
  final double alpha;
}

class ArenaWorldPainter extends CustomPainter {
  const ArenaWorldPainter({
    required this.stage,
    required this.entities,
    required this.bullets,
    required this.pickups,
    required this.airDrops,
    required this.deployedPallets,
    required this.particles,
    required this.floatTexts,
    required this.scanPulses,
    required this.motes,
    required this.cameraX,
    required this.cameraY,
    required this.shakeOffset,
    required this.playerId,
    required this.scopeActive,
    required this.scanRevealActive,
    required this.elapsedSec,
    required this.hitMarkerTimer,
    required this.hitMarkerKill,
    required this.aimPointScreen,
  });

  final ArenaStage stage;
  final List<ArenaFighter> entities;
  final List<ArenaBullet> bullets;
  final List<ArenaPickup> pickups;
  final List<ArenaAirDrop> airDrops;
  final List<ArenaDeployedPallet> deployedPallets;
  final List<ArenaParticle> particles;
  final List<ArenaFloatText> floatTexts;
  final List<ArenaScanPulse> scanPulses;
  final List<ArenaMote> motes;
  final double cameraX;
  final double cameraY;
  final Offset shakeOffset;
  final String playerId;
  final bool scopeActive;
  final bool scanRevealActive;
  final double elapsedSec;
  final double hitMarkerTimer;
  final bool hitMarkerKill;
  final Offset aimPointScreen;

  @override
  void paint(Canvas canvas, Size size) {
    final me = entities.isNotEmpty ? entities.first : null;

    canvas.save();
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF060A11),
    );

    final dx = size.width / 2 - cameraX + shakeOffset.dx;
    final dy = size.height / 2 - cameraY + shakeOffset.dy;
    canvas.translate(dx, dy);

    _drawFloor(canvas);
    _drawStealthZones(canvas);
    _drawScanPulses(canvas);
    _drawPickups(canvas);
    _drawAirDrops(canvas);
    _drawObstacles(canvas);
    _drawDeployedPallets(canvas);
    _drawTowers(canvas);
    _drawBullets(canvas);
    _drawFighters(canvas);
    _drawParticles(canvas);
    _drawFloatTexts(canvas);
    if (me != null && me.alive && !me.eliminated) {
      _drawFlashlightAndPrompt(canvas, me);
    }

    canvas.restore();

    _drawAmbientOverlay(canvas, size, me);
    if (scopeActive) {
      _drawScopeOverlay(canvas, size);
    }
    if (hitMarkerTimer > 0) {
      _drawHitMarker(canvas);
    }
    _drawMinimap(canvas, size);
  }

  void _drawFloor(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, arenaWorldW, arenaWorldH),
      Paint()..color = stage.floorBase,
    );

    // Tiled slab pattern visible inside camera or whole arena efficiently
    final step =
        (stage.theme == 'production' || stage.theme == 'packaging') ? 96.0 : 128.0;
    final tintPaint = Paint()..color = stage.floorTint;
    final jointPaint = Paint()
      ..color = stage.theme == 'freezers'
          ? const Color(0x207DD3FC)
          : const Color(0x38000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (double x = 0; x < arenaWorldW; x += step) {
      for (double y = 0; y < arenaWorldH; y += step) {
        final colIdx = (x ~/ step) + (y ~/ step);
        if (colIdx.isEven) {
          canvas.drawRect(Rect.fromLTWH(x, y, step, step), tintPaint);
        }
        canvas.drawRect(Rect.fromLTWH(x, y, step, step), jointPaint);
      }
    }

    // Department-specific floor details
    if (stage.theme == 'maintenance' || stage.theme == 'spare_parts') {
      final oilPaint = Paint()..color = const Color(0x35000000);
      for (int i = 0; i < 10; i++) {
        final ox = 280.0 + (i * 197) % 1840;
        final oy = 240.0 + (i * 263) % 1120;
        canvas.drawCircle(Offset(ox, oy), 28.0 + (i % 3) * 14.0, oilPaint);
      }
    } else if (stage.theme == 'freezers') {
      final frostPaint = Paint()..color = const Color(0x1CBAE6FD);
      for (int i = 0; i < 10; i++) {
        final fx = 260.0 + (i * 211) % 1880;
        final fy = 220.0 + (i * 277) % 1160;
        canvas.drawCircle(Offset(fx, fy), 44.0 + (i % 3) * 16.0, frostPaint);
      }
    }

    // Hazard lane border & center circle
    final lanePaint = Paint()
      ..color = stage.laneColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawRect(
      const Rect.fromLTWH(125, 125, arenaWorldW - 250, arenaWorldH - 250),
      lanePaint,
    );
    canvas.drawCircle(
      const Offset(arenaWorldW / 2, arenaWorldH / 2),
      250,
      lanePaint,
    );

    // Animated Conveyor Belts
    if (stage.belts.isNotEmpty) {
      final shift = (elapsedSec * 90) % 36;
      final chevPaint = Paint()
        ..color = const Color(0x6638BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      for (final bt in stage.belts) {
        canvas.drawRect(bt.rect, Paint()..color = const Color(0xFF0F172A));
        canvas.drawRect(
          bt.rect,
          Paint()
            ..color = const Color(0xFF64748B)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        canvas.save();
        canvas.clipRect(bt.rect.deflate(2));
        final dir = bt.vx >= 0 ? 1.0 : -1.0;
        final startX = bt.x - 36 + (dir > 0 ? shift : -shift);
        for (double cx = startX; cx < bt.x + bt.w + 36; cx += 36) {
          final p = Path()
            ..moveTo(cx - 9 * dir, bt.y + 12)
            ..lineTo(cx + 8 * dir, bt.y + bt.h / 2)
            ..lineTo(cx - 9 * dir, bt.y + bt.h - 12);
          canvas.drawPath(p, chevPaint);
        }
        canvas.restore();
      }
    }

    // Center watermark
    _drawText(
      canvas,
      stage.watermark,
      const Offset(arenaWorldW / 2, arenaWorldH / 2 - 120),
      TextStyle(
        fontSize: 78,
        fontWeight: FontWeight.w900,
        color: stage.theme == 'freezers'
            ? const Color(0x16BAE6FD)
            : const Color(0x0DFFFFFF),
      ),
    );

    // Concrete perimeter walls
    final wallPaint = Paint()..color = stage.wallColor;
    canvas.drawRect(const Rect.fromLTWH(0, 0, arenaWorldW, arenaWall), wallPaint);
    canvas.drawRect(
      const Rect.fromLTWH(0, arenaWorldH - arenaWall, arenaWorldW, arenaWall),
      wallPaint,
    );
    canvas.drawRect(const Rect.fromLTWH(0, 0, arenaWall, arenaWorldH), wallPaint);
    canvas.drawRect(
      const Rect.fromLTWH(arenaWorldW - arenaWall, 0, arenaWall, arenaWorldH),
      wallPaint,
    );
    canvas.drawRect(
      const Rect.fromLTWH(
        arenaWall,
        arenaWall,
        arenaWorldW - arenaWall * 2,
        arenaWorldH - arenaWall * 2,
      ),
      Paint()
        ..color = stage.wallAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  void _drawStealthZones(Canvas canvas) {
    for (final z in stage.stealthZones) {
      final center = Offset(z.x, z.y);
      if (z.kind == 'bush') {
        canvas.drawCircle(
          center,
          z.r,
          Paint()..color = const Color(0xC014532D),
        );
        for (int i = 0; i < 6; i++) {
          final a = (i / 6) * math.pi * 2;
          canvas.drawCircle(
            Offset(
              z.x + math.cos(a) * z.r * 0.45,
              z.y + math.sin(a) * z.r * 0.45,
            ),
            z.r * 0.42,
            Paint()
              ..color = i.isEven
                  ? const Color(0x8816A34A)
                  : const Color(0x9915803D),
          );
        }
      } else if (z.kind == 'curtain') {
        canvas.drawCircle(
          center,
          z.r,
          Paint()..color = const Color(0x700E7490),
        );
        canvas.drawCircle(
          center,
          z.r,
          Paint()
            ..color = const Color(0x887DD3FC)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        final stripPaint = Paint()
          ..color = const Color(0x50E0F2FE)
          ..strokeWidth = 4;
        for (double sx = -z.r * 0.55; sx <= z.r * 0.55; sx += 14) {
          canvas.drawLine(
            Offset(z.x + sx, z.y - z.r * 0.52),
            Offset(z.x + sx, z.y + z.r * 0.52),
            stripPaint,
          );
        }
      } else {
        canvas.drawCircle(
          center,
          z.r,
          Paint()..color = const Color(0xB01E3A2F),
        );
        canvas.drawCircle(
          center,
          z.r,
          Paint()
            ..color = const Color(0x5586EFAC)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }

      _drawText(
        canvas,
        z.kind == 'curtain' ? 'ستارة عزل' : 'مخبأ',
        center,
        TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: z.kind == 'curtain'
              ? const Color(0xCCE0F2FE)
              : const Color(0xAAD1FAE5),
        ),
      );
    }
  }

  void _drawObstacles(Canvas canvas) {
    final shadowPaint = Paint()..color = const Color(0x75000000);
    for (final o in stage.obstacles) {
      canvas.drawRect(o.rect.shift(const Offset(14, 14)), shadowPaint);

      if (o.type == 'crate') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF8B5A2B));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFF3B220C)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
        canvas.drawLine(
          Offset(o.x + 8, o.y + 8),
          Offset(o.x + o.w - 8, o.y + o.h - 8),
          Paint()
            ..color = const Color(0x38FFE0B2)
            ..strokeWidth = 2,
        );
        // Barcode sticker
        canvas.drawRect(
          Rect.fromLTWH(o.x + 14, o.y + 12, 22, 13),
          Paint()..color = Colors.white,
        );
      } else if (o.type == 'pallet') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF142F50));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFF60A5FA)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        final slatPaint = Paint()..color = const Color(0x1AFFFFFF);
        for (double x = o.x + 12; x < o.x + o.w - 10; x += 26) {
          canvas.drawRect(Rect.fromLTWH(x, o.y + 8, 10, o.h - 16), slatPaint);
        }
      } else if (o.type == 'barrel') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF330808));
        final cols = math.max(2, o.w ~/ 46);
        final rows = math.max(2, o.h ~/ 46);
        for (int r = 0; r < rows; r++) {
          for (int c = 0; c < cols; c++) {
            final bx = o.x + (c + 0.5) * (o.w / cols);
            final by = o.y + (r + 0.5) * (o.h / rows);
            canvas.drawCircle(
              Offset(bx, by),
              16,
              Paint()..color = const Color(0xFFDC2626),
            );
            canvas.drawCircle(
              Offset(bx, by),
              16,
              Paint()
                ..color = const Color(0xFFFCA5A5)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
          }
        }
      } else if (o.type == 'machine') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF475569));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFFCBD5E1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        final fx = o.x + o.w * 0.32;
        final fy = o.y + o.h * 0.5;
        final fr = math.min(o.w, o.h) * 0.28;
        canvas.drawCircle(Offset(fx, fy), fr, Paint()..color = const Color(0xFF0F172A));
        final rot = elapsedSec * 6.0;
        final bladePaint = Paint()
          ..color = const Color(0xFF94A3B8)
          ..strokeWidth = 2.5;
        for (int b = 0; b < 4; b++) {
          final a = rot + b * (math.pi / 2);
          canvas.drawLine(
            Offset(fx, fy),
            Offset(fx + math.cos(a) * (fr - 2), fy + math.sin(a) * (fr - 2)),
            bladePaint,
          );
        }
        canvas.drawRect(
          Rect.fromLTWH(o.x + o.w - 24, o.y + 10, 12, 7),
          Paint()..color = const Color(0xFF10B981),
        );
      } else if (o.type == 'conveyor') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF1E293B));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFF94A3B8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        final rPaint = Paint()
          ..color = const Color(0x55CBD5E1)
          ..strokeWidth = 2;
        for (double rx = o.x + 16; rx < o.x + o.w - 10; rx += 20) {
          canvas.drawLine(Offset(rx, o.y + 10), Offset(rx, o.y + o.h - 10), rPaint);
        }
      } else if (o.type == 'freezer_wall') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF93C5FD));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFFE0F2FE)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      } else if (o.type == 'rack') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF1E293B));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFFF97316)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        for (double rx = o.x + 10; rx < o.x + o.w - 40; rx += 52) {
          canvas.drawRect(
            Rect.fromLTWH(rx, o.y + 10, 42, o.h - 20),
            Paint()..color = const Color(0xFF92400E),
          );
        }
      } else if (o.type == 'roll') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF0F172A));
        final cols = math.max(2, o.w ~/ 60);
        final rows = math.max(2, o.h ~/ 60);
        for (int r = 0; r < rows; r++) {
          for (int c = 0; c < cols; c++) {
            final cx = o.x + (c + 0.5) * (o.w / cols);
            final cy = o.y + (r + 0.5) * (o.h / rows);
            final rad = math.min(o.w / cols, o.h / rows) * 0.4;
            canvas.drawCircle(
              Offset(cx, cy),
              rad,
              Paint()..color = const Color(0xFFE2E8F0),
            );
            canvas.drawCircle(
              Offset(cx, cy),
              rad * 0.3,
              Paint()..color = const Color(0xFF78350F),
            );
          }
        }
      } else if (o.type == 'panel') {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF334155));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFF94A3B8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
        canvas.drawRect(
          Rect.fromLTWH(o.x + 8, o.y + 8, o.w - 16, 9),
          Paint()..color = const Color(0xFFEAB308),
        );
        canvas.drawCircle(
          Offset(o.x + 22, o.y + 32),
          4.5,
          Paint()..color = const Color(0xFF10B981),
        );
        canvas.drawCircle(
          Offset(o.x + 38, o.y + 32),
          4.5,
          Paint()..color = const Color(0xFFEF4444),
        );
      } else if (o.type == 'tank') {
        final rr = RRect.fromRectAndRadius(o.rect, const Radius.circular(24));
        canvas.drawRRect(rr, Paint()..color = const Color(0xFF64748B));
        canvas.drawRRect(
          rr,
          Paint()
            ..color = const Color(0xFF22D3EE)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
        canvas.drawRect(
          Rect.fromLTWH(o.x + 24, o.y + 6, 16, o.h - 12),
          Paint()..color = const Color(0xFFFACC15),
        );
      } else {
        canvas.drawRect(o.rect, Paint()..color = const Color(0xFF334155));
        canvas.drawRect(
          o.rect,
          Paint()
            ..color = const Color(0xFF94A3B8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
      }
    }
  }

  void _drawDeployedPallets(Canvas canvas) {
    for (final p in deployedPallets) {
      canvas.drawRect(
        p.rect,
        Paint()..color = const Color(0xFF1E3A8A),
      );
      canvas.drawRect(
        p.rect,
        Paint()
          ..color = const Color(0xFF93C5FD)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  void _drawTowers(Canvas canvas) {
    for (final t in stage.towers) {
      canvas.drawRect(
        t.rect.shift(const Offset(18, 20)),
        Paint()..color = const Color(0x88000000),
      );
      canvas.drawRect(t.rect, Paint()..color = const Color(0xFF243244));
      final gratePaint = Paint()
        ..color = const Color(0x2E94A3B8)
        ..strokeWidth = 1;
      for (double gx = t.x + 14; gx < t.x + t.w; gx += 14) {
        canvas.drawLine(Offset(gx, t.y), Offset(gx, t.y + t.h), gratePaint);
      }
      for (double gy = t.y + 14; gy < t.y + t.h; gy += 14) {
        canvas.drawLine(Offset(t.x, gy), Offset(t.x + t.w, gy), gratePaint);
      }
      canvas.drawRect(
        t.rect,
        Paint()
          ..color = const Color(0xFFF59E0B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
      _drawText(
        canvas,
        'برج قنص',
        t.rect.center,
        const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: Color(0x55FBBF24),
        ),
      );

      for (final ld in t.ladders) {
        canvas.save();
        canvas.translate(ld.x, ld.y);
        if (ld.side == 'left' || ld.side == 'right') {
          canvas.rotate(math.pi / 2);
        }
        canvas.drawRect(
          const Rect.fromLTWH(-16, -8, 32, 16),
          Paint()..color = const Color(0xFF0F172A),
        );
        final lp = Paint()
          ..color = const Color(0xFFFBBF24)
          ..strokeWidth = 2.5;
        canvas.drawLine(const Offset(-12, -8), const Offset(-12, 8), lp);
        canvas.drawLine(const Offset(12, -8), const Offset(12, 8), lp);
        canvas.drawLine(const Offset(-12, -2), const Offset(12, -2), lp);
        canvas.drawLine(const Offset(-12, 3), const Offset(12, 3), lp);
        canvas.restore();
      }
    }
  }

  void _drawPickups(Canvas canvas) {
    for (final pk in pickups) {
      final by = pk.y + math.sin(pk.bob) * 3.5;
      final c = Offset(pk.x, by);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(pk.x, by + 13), width: 22, height: 9),
        Paint()..color = const Color(0x55000000),
      );
      final Color col;
      final String label;
      if (pk.type == 'health') {
        col = const Color(0xFF10B981);
        label = '+';
      } else if (pk.type == 'shield') {
        col = const Color(0xFF38BDF8);
        label = 'د';
      } else if (pk.type == 'gold') {
        col = const Color(0xFFFBBF24);
        label = 'ذ';
      } else if (pk.type == 'speed') {
        col = const Color(0xFFA78BFA);
        label = '⚡';
      } else {
        col = const Color(0xFFFCD34D);
        label = '★';
      }
      canvas.drawCircle(c, 13, Paint()..color = const Color(0xFF0F172A));
      canvas.drawCircle(
        c,
        13,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      _drawText(
        canvas,
        label,
        c,
        TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: col),
      );
    }
  }

  void _drawAirDrops(Canvas canvas) {
    for (final ad in airDrops) {
      final ringR = ad.landed ? 36 + math.sin(ad.pulse) * 5 : 44.0;
      canvas.drawCircle(
        Offset(ad.x, ad.y),
        ringR,
        Paint()
          ..color = Color.fromRGBO(251, 191, 36, ad.landed ? 0.48 : 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      final lift = ad.landed ? 0.0 : ad.altitude * 150;
      final boxCenter = Offset(ad.x, ad.y - lift);
      if (!ad.landed) {
        final lineP = Paint()
          ..color = const Color(0xAAE2E8F0)
          ..strokeWidth = 1.4;
        canvas.drawLine(boxCenter + const Offset(-14, -12), boxCenter + const Offset(-26, -48), lineP);
        canvas.drawLine(boxCenter + const Offset(14, -12), boxCenter + const Offset(26, -48), lineP);
        canvas.drawArc(
          Rect.fromCenter(center: boxCenter + const Offset(0, -48), width: 58, height: 40),
          math.pi,
          math.pi,
          true,
          Paint()..color = const Color(0xFFF59E0B),
        );
      }
      final boxRect = Rect.fromCenter(center: boxCenter, width: 32, height: 32);
      canvas.drawRect(boxRect, Paint()..color = const Color(0xFF92400E));
      canvas.drawRect(
        boxRect,
        Paint()
          ..color = const Color(0xFFFDE047)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      _drawText(
        canvas,
        '🎁',
        boxCenter,
        const TextStyle(fontSize: 16),
      );
    }
  }

  void _drawScanPulses(Canvas canvas) {
    for (final sp in scanPulses) {
      canvas.drawCircle(
        Offset(sp.x, sp.y),
        sp.r,
        Paint()
          ..color = Color.fromRGBO(56, 189, 248, (sp.life / 0.9).clamp(0.0, 1.0) * 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  void _drawBullets(Canvas canvas) {
    for (final b in bullets) {
      canvas.drawLine(
        Offset(b.px, b.py),
        Offset(b.x, b.y),
        Paint()
          ..color = b.color.withValues(alpha: 0.75)
          ..strokeWidth = b.slot == 2 ? 4.5 : 3.0
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(Offset(b.x, b.y), 2.5, Paint()..color = Colors.white);
    }
  }

  void _drawFighters(Canvas canvas) {
    final sorted = [...entities]
      ..sort((a, b) => a.elevation.compareTo(b.elevation));

    for (final ent in sorted) {
      if (!ent.alive || ent.eliminated) continue;
      final isHiddenEnemy = !ent.isPlayer && ent.hidden && !scanRevealActive;
      if (isHiddenEnemy) continue;

      final pos = Offset(ent.x, ent.y);
      final alpha = (ent.isPlayer && ent.hidden) ? 0.5 : 1.0;

      // Shadow
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(ent.x + (ent.elevation == 1 ? 8 : 2), ent.y + 12),
          width: ent.r * 1.8,
          height: ent.r * 0.95,
        ),
        Paint()..color = const Color(0x60000000),
      );

      // Forklift frame if active
      if (ent.forkliftTimer > 0) {
        canvas.save();
        canvas.translate(ent.x, ent.y);
        canvas.rotate(ent.angle);
        canvas.drawRect(
          const Rect.fromLTWH(-20, -16, 40, 32),
          Paint()..color = const Color(0xFFF59E0B),
        );
        final forkP = Paint()
          ..color = const Color(0xFFE2E8F0)
          ..strokeWidth = 4;
        canvas.drawLine(const Offset(18, -10), const Offset(36, -10), forkP);
        canvas.drawLine(const Offset(18, 10), const Offset(36, 10), forkP);
        canvas.restore();
      }

      // Body
      final bodyCol = ent.hitFlash > 0
          ? Colors.white
          : ent.skin.body.withValues(alpha: alpha);
      final drawR = ent.crouching ? ent.r * 0.88 : ent.r;
      canvas.drawCircle(pos, drawR, Paint()..color = bodyCol);
      canvas.drawCircle(
        pos,
        drawR,
        Paint()
          ..color = ent.isPlayer
              ? const Color(0xFFFDE047)
              : ent.skin.accent.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = ent.isPlayer ? 2.6 : 1.8,
      );

      // Weapon barrel
      canvas.save();
      canvas.translate(ent.x, ent.y);
      canvas.rotate(ent.angle);
      final w = ent.weapons[ent.wpnIdx];
      canvas.drawRect(
        Rect.fromLTWH(8, -2.5, w.slot == 2 ? 22 : 15, 5),
        Paint()..color = const Color(0xFF0F172A),
      );
      if (ent.muzzleFlash > 0) {
        canvas.drawCircle(
          Offset(w.slot == 2 ? 32 : 24, 0),
          6,
          Paint()..color = const Color(0xFFFDE047),
        );
      }
      canvas.restore();

      // Overhead name + HP bar
      final nameY = ent.y - ent.r - 16;
      _drawText(
        canvas,
        ent.elevation == 1 ? '▲ ${ent.name}' : ent.name,
        Offset(ent.x, nameY - 8),
        TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: ent.isPlayer ? const Color(0xFF6EE7B7) : Colors.white,
        ),
      );

      const barW = 36.0;
      const barH = 4.5;
      final barRect = Rect.fromLTWH(ent.x - barW / 2, nameY, barW, barH);
      canvas.drawRect(barRect, Paint()..color = const Color(0xAA0F172A));
      canvas.drawRect(
        Rect.fromLTWH(
          ent.x - barW / 2,
          nameY,
          barW * (ent.hp / ent.maxHp).clamp(0.0, 1.0),
          barH,
        ),
        Paint()
          ..color = ent.hp > 50
              ? const Color(0xFF10B981)
              : (ent.hp > 25 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444)),
      );
      if (ent.shield > 0) {
        canvas.drawRect(
          Rect.fromLTWH(
            ent.x - barW / 2,
            nameY - 4,
            barW * (ent.shield / 90).clamp(0.0, 1.0),
            2.5,
          ),
          Paint()..color = const Color(0xFF38BDF8),
        );
      }
    }
  }

  void _drawParticles(Canvas canvas) {
    for (final pt in particles) {
      final a = (pt.life / pt.maxLife).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(pt.x, pt.y),
        pt.r,
        Paint()..color = pt.color.withValues(alpha: a),
      );
    }
  }

  void _drawFloatTexts(Canvas canvas) {
    for (final ft in floatTexts) {
      final a = (ft.life / ft.maxLife).clamp(0.0, 1.0);
      _drawText(
        canvas,
        ft.text,
        Offset(ft.x, ft.y),
        TextStyle(
          fontSize: ft.size,
          fontWeight: FontWeight.w900,
          color: ft.color.withValues(alpha: a),
        ),
      );
    }
  }

  void _drawFlashlightAndPrompt(Canvas canvas, ArenaFighter me) {
    canvas.save();
    canvas.translate(me.x, me.y);
    canvas.rotate(me.angle);
    final len = scopeActive ? 540.0 : 340.0;
    final w = scopeActive ? 90.0 : 150.0;
    final p = Path()
      ..moveTo(16, 0)
      ..lineTo(len, -w)
      ..lineTo(len, w)
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..shader = LinearGradient(
          colors: [
            stage.theme == 'freezers'
                ? const Color(0x28BAE6FD)
                : const Color(0x22FEF3C7),
            const Color(0x00FFFFFF),
          ],
        ).createShader(Rect.fromLTWH(0, -w, len, w * 2)),
    );
    canvas.restore();
  }

  void _drawAmbientOverlay(Canvas canvas, Size size, ArenaFighter? me) {
    if (stage.ambientKind == 'blizzard') {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0x14BAE6FD),
      );
      final p = Paint()
        ..color = const Color(0x4DE0F2FE)
        ..strokeWidth = 1.4;
      for (final m in motes) {
        canvas.drawLine(Offset(m.x, m.y), Offset(m.x - 6, m.y + 11), p);
      }
    } else if (stage.ambientKind == 'frost') {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0x0CBAE6FD),
      );
      for (final m in motes) {
        canvas.drawCircle(
          Offset(m.x, m.y),
          m.r * 1.2,
          Paint()..color = Color.fromRGBO(224, 242, 254, m.alpha * 1.3),
        );
      }
    } else if (stage.ambientKind == 'steam') {
      for (final m in motes) {
        canvas.drawCircle(
          Offset(m.x, m.y),
          m.r * 3.4,
          Paint()..color = Color.fromRGBO(226, 232, 240, m.alpha * 0.55),
        );
      }
    } else if (stage.ambientKind == 'sparks') {
      for (final m in motes) {
        canvas.drawCircle(
          Offset(m.x, m.y),
          m.r * 1.1,
          Paint()..color = Color.fromRGBO(251, 146, 60, (m.alpha * 2.0).clamp(0.0, 0.85)),
        );
      }
    } else {
      for (final m in motes) {
        canvas.drawCircle(
          Offset(m.x, m.y),
          m.r,
          Paint()..color = Color.fromRGBO(254, 243, 199, m.alpha),
        );
      }
    }

    // Low HP pulse
    if (me != null && me.alive && me.hp < 35) {
      final pulse = 0.14 + math.sin(elapsedSec * 7) * 0.07;
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            radius: 0.9,
            colors: [
              Colors.transparent,
              Color.fromRGBO(220, 38, 38, pulse),
            ],
          ).createShader(Offset.zero & size),
      );
    }
  }

  void _drawScopeOverlay(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x88F8FAFC)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, aimPointScreen.dy),
      Offset(size.width, aimPointScreen.dy),
      p,
    );
    canvas.drawLine(
      Offset(aimPointScreen.dx, 0),
      Offset(aimPointScreen.dx, size.height),
      p,
    );
    canvas.drawCircle(
      aimPointScreen,
      36,
      Paint()
        ..color = const Color(0xFFF43F5E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  void _drawHitMarker(Canvas canvas) {
    final s = hitMarkerKill ? 12.0 : 8.5;
    final p = Paint()
      ..color = hitMarkerKill ? const Color(0xFFEF4444) : const Color(0xFFFEF08A)
      ..strokeWidth = hitMarkerKill ? 2.8 : 2.0;
    canvas.drawLine(aimPointScreen + Offset(-s, -s), aimPointScreen + const Offset(-4, -4), p);
    canvas.drawLine(aimPointScreen + Offset(s, -s), aimPointScreen + const Offset(4, -4), p);
    canvas.drawLine(aimPointScreen + Offset(-s, s), aimPointScreen + const Offset(-4, 4), p);
    canvas.drawLine(aimPointScreen + Offset(s, s), aimPointScreen + const Offset(4, 4), p);
  }

  void _drawMinimap(Canvas canvas, Size size) {
    const mw = 132.0;
    const mh = 88.0;
    final mx = size.width - mw - 12;
    const my = 62.0;
    final rect = Rect.fromLTWH(mx, my, mw, mh);

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      Paint()..color = const Color(0xCC0A0F18),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      Paint()
        ..color = const Color(0x5594A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final sx = mw / arenaWorldW;
    final sy = mh / arenaWorldH;

    for (final o in stage.obstacles) {
      canvas.drawRect(
        Rect.fromLTWH(mx + o.x * sx, my + o.y * sy, math.max(2.0, o.w * sx), math.max(2.0, o.h * sy)),
        Paint()..color = const Color(0x8864748B),
      );
    }
    for (final t in stage.towers) {
      canvas.drawRect(
        Rect.fromLTWH(mx + t.x * sx, my + t.y * sy, math.max(3.0, t.w * sx), math.max(3.0, t.h * sy)),
        Paint()..color = const Color(0xCCF59E0B),
      );
    }
    for (final ad in airDrops) {
      canvas.drawCircle(
        Offset(mx + ad.x * sx, my + ad.y * sy),
        3.5,
        Paint()..color = const Color(0xFFFDE047),
      );
    }
    for (final ent in entities) {
      if (!ent.alive || ent.eliminated) continue;
      if (!ent.isPlayer && ent.hidden && !scanRevealActive) continue;
      canvas.drawCircle(
        Offset(mx + ent.x * sx, my + ent.y * sy),
        ent.isPlayer ? 3.2 : 2.3,
        Paint()..color = ent.isPlayer ? const Color(0xFF10B981) : const Color(0xFFF43F5E),
      );
    }
  }

  void _drawText(Canvas canvas, String text, Offset center, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant ArenaWorldPainter oldDelegate) => true;
}
