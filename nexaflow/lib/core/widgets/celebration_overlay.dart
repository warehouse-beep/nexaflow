import 'dart:math' as math;

import 'package:flutter/material.dart';

class CelebrationOverlay {
  static OverlayEntry? _activeEntry;

  static void show(
    BuildContext context, {
    String? message,
    Duration duration = const Duration(milliseconds: 2400),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _activeEntry?.remove();
    _activeEntry = null;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _ConfettiBurst(
        message: message,
        duration: duration,
        onFinished: () {
          if (_activeEntry == entry) {
            entry.remove();
            _activeEntry = null;
          }
        },
      ),
    );
    _activeEntry = entry;
    overlay.insert(entry);
  }
}

class _Particle {
  _Particle({
    required this.startX,
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
    required this.rotationSpeed,
    required this.shape,
  });

  final double startX;
  final double vx;
  final double vy;
  final double size;
  final Color color;
  final double rotationSpeed;
  final int shape;
}

class _ConfettiBurst extends StatefulWidget {
  const _ConfettiBurst({
    required this.duration,
    required this.onFinished,
    this.message,
  });

  final String? message;
  final Duration duration;
  final VoidCallback onFinished;

  @override
  State<_ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<_ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Particle> _particles;

  static const List<Color> _palette = [
    Color(0xFF22C55E),
    Color(0xFF0EA5E9),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
    Color(0xFFEF4444),
  ];

  @override
  void initState() {
    super.initState();
    final rng = math.Random();
    _particles = List.generate(48, (idx) {
      return _Particle(
        startX: 0.1 + rng.nextDouble() * 0.8,
        vx: (rng.nextDouble() - 0.5) * 260,
        vy: -240 - rng.nextDouble() * 280,
        size: 7 + rng.nextDouble() * 7,
        color: _palette[idx % _palette.length],
        rotationSpeed: (rng.nextDouble() - 0.5) * 10,
        shape: idx % 2,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onFinished();
        }
      });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final opacity = t < 0.7 ? 1.0 : ((1.0 - t) / 0.3).clamp(0.0, 1.0);
            return Stack(
              children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: opacity,
                    child: CustomPaint(
                      painter: _ConfettiPainter(
                        particles: _particles,
                        progress: t,
                      ),
                    ),
                  ),
                ),
                if (widget.message != null && widget.message!.isNotEmpty)
                  Positioned(
                    top: 100,
                    left: 24,
                    right: 24,
                    child: Center(
                      child: Opacity(
                        opacity: opacity,
                        child: Transform.scale(
                          scale: t < 0.12
                              ? 0.7 + (t / 0.12) * 0.35
                              : (t < 0.2 ? 1.05 - ((t - 0.12) / 0.08) * 0.05 : 1.0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F2942),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x40000000),
                                  blurRadius: 18,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Text(
                              widget.message!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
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
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.particles, required this.progress});

  final List<_Particle> particles;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final gravity = 780.0;
    final t = progress * 2.2;
    for (final p in particles) {
      final x = size.width * p.startX + p.vx * t;
      final y = size.height * 0.35 + p.vy * t + 0.5 * gravity * t * t;
      if (y > size.height + 30) continue;

      final paint = Paint()..color = p.color;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotationSpeed * t);
      if (p.shape == 0) {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.55,
          ),
          paint,
        );
      } else {
        canvas.drawCircle(Offset.zero, p.size * 0.42, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
