import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/festival_theme.dart';
import '../../services/theme_service.dart';

/// App-wide subtle festival animation overlay that ONLY appears when the screen
/// has been idle (no touch, drag, scroll, or open keyboard) for [idleDuration].
///
/// Any touch immediately hides the overlay while passing the gesture straight
/// through to the widgets underneath ([IgnorePointer]).
class FestivalIdleOverlay extends ConsumerStatefulWidget {
  final Widget child;
  final Duration idleDuration;

  const FestivalIdleOverlay({
    super.key,
    required this.child,
    this.idleDuration = const Duration(seconds: 3),
  });

  @override
  ConsumerState<FestivalIdleOverlay> createState() =>
      _FestivalIdleOverlayState();
}

class _FestivalIdleOverlayState extends ConsumerState<FestivalIdleOverlay>
    with TickerProviderStateMixin {
  Timer? _idleTimer;
  late final AnimationController _fadeController;
  late final AnimationController _loopController;
  late final AnimationController _hoistController;

  bool _isIdle = false;
  FestivalThemeId _lastThemeId = FestivalThemeId.defaultTheme;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _loopController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    _hoistController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _restartIdleTimer();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _fadeController.dispose();
    _loopController.dispose();
    _hoistController.dispose();
    super.dispose();
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(widget.idleDuration, _onIdleReached);
  }

  void _onIdleReached() {
    if (!mounted) return;
    final theme = ref.read(activeFestivalThemeProvider);
    if (theme.isDefault) return;

    // Never show while user is actively typing (soft keyboard open)
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      _restartIdleTimer();
      return;
    }

    if (!_isIdle) {
      setState(() => _isIdle = true);
      _fadeController.forward();
      _loopController.repeat();
      _hoistController
        ..reset()
        ..forward();
    }
  }

  void _onUserActivity() {
    if (_isIdle) {
      setState(() => _isIdle = false);
      _fadeController.stop();
      _fadeController.value = 0.0;
      _loopController.stop();
      _hoistController.stop();
    }
    _restartIdleTimer();
  }

  @override
  Widget build(BuildContext context) {
    final festival = ref.watch(activeFestivalThemeProvider);

    // If theme switched back to default or changed, reset cleanly
    if (_lastThemeId != festival.id) {
      _lastThemeId = festival.id;
      if (festival.isDefault && _isIdle) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _onUserActivity();
        });
      } else if (!festival.isDefault) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _restartIdleTimer();
        });
      }
    }

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (keyboardOpen && _isIdle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onUserActivity();
      });
    }

    final padding = MediaQuery.paddingOf(context);
    final showOverlay = !festival.isDefault && _isIdle && !keyboardOpen;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _onUserActivity(),
      onPointerMove: (_) => _onUserActivity(),
      onPointerSignal: (_) => _onUserActivity(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (showOverlay)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: FadeTransition(
                    opacity: _fadeController,
                    child: AnimatedBuilder(
                      animation:
                          Listenable.merge([_loopController, _hoistController]),
                      builder: (context, _) {
                        return CustomPaint(
                          painter: _buildPainter(
                            festival.id,
                            _loopController.value,
                            _hoistController.value,
                            padding,
                          ),
                          size: Size.infinite,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  CustomPainter _buildPainter(
    FestivalThemeId id,
    double loopT,
    double hoistT,
    EdgeInsets padding,
  ) {
    switch (id) {
      case FestivalThemeId.christmas:
        return _SnowfallPainter(loopT: loopT);
      case FestivalThemeId.independenceDay:
        return _IndependenceFlagPainter(
          loopT: loopT,
          hoistT: hoistT,
          safePadding: padding,
        );
      case FestivalThemeId.eid:
        return _EidPainter(loopT: loopT, safePadding: padding);
      case FestivalThemeId.pongal:
        return _PongalPainter(loopT: loopT, safePadding: padding);
      case FestivalThemeId.diwali:
        return _DiwaliPainter(loopT: loopT, safePadding: padding);
      case FestivalThemeId.newYear:
        return _NewYearPainter(loopT: loopT, safePadding: padding);
      case FestivalThemeId.defaultTheme:
        return _EmptyPainter();
    }
  }
}

class _EmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// =============================================================================
// 1. CHRISTMAS — Soft Falling Snowflakes
// =============================================================================

class _SnowfallPainter extends CustomPainter {
  final double loopT;
  const _SnowfallPainter({required this.loopT});

  @override
  void paint(Canvas canvas, Size size) {
    final flakePaint = Paint()..style = PaintingStyle.fill;
    final shadowPaint = Paint()..style = PaintingStyle.fill;
    final crystalShadowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final crystalPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    const count = 48;
    for (int i = 0; i < count; i++) {
      final seed = i * 97.31;
      final baseX = ((math.sin(seed) * 0.5) + 0.5) * size.width;
      final speed = 1 + (i % 3); // integer cycles for seamless looping
      final yOffset = ((seed * 0.13) % 1.0 + loopT * speed) % 1.0;
      final y = yOffset * (size.height + 40) - 20;
      final driftAmp = 10.0 + (i % 5) * 4.5;
      final x = baseX +
          math.sin((loopT * math.pi * 2 * (1 + (i % 2))) + seed) * driftAmp;

      final radius = 3.0 + (i % 5) * 1.4;
      final alpha = 0.72 + (i % 3) * 0.10;
      final color = Colors.white.withValues(alpha: alpha);
      final shadowColor = const Color(0xFF334155).withValues(alpha: 0.28);

      if (i % 5 == 0) {
        // Crisp 6-point crystal snowflake with subtle dark rim for light backgrounds
        final arm = radius * 1.75;
        final angleBase = loopT * math.pi * 2 * 0.5 + seed;
        crystalShadowPaint.color = shadowColor;
        crystalPaint.color = color;
        for (int a = 0; a < 3; a++) {
          final ang = angleBase + a * math.pi / 3;
          final dx = math.cos(ang) * arm;
          final dy = math.sin(ang) * arm;
          canvas.drawLine(
            Offset(x - dx, y - dy),
            Offset(x + dx, y + dy),
            crystalShadowPaint,
          );
          canvas.drawLine(
            Offset(x - dx, y - dy),
            Offset(x + dx, y + dy),
            crystalPaint,
          );
        }
      } else {
        // Soft round snowflake with winter-slate rim so it pops on light & dark UI
        shadowPaint.color = shadowColor;
        canvas.drawCircle(Offset(x, y + 0.8), radius + 1.4, shadowPaint);
        flakePaint.color = const Color(0xFFE0F2FE).withValues(alpha: alpha * 0.45);
        canvas.drawCircle(Offset(x, y), radius * 1.45, flakePaint);
        flakePaint.color = color;
        canvas.drawCircle(Offset(x, y), radius, flakePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowfallPainter oldDelegate) =>
      oldDelegate.loopT != loopT;
}

// =============================================================================
// 2. INDEPENDENCE DAY — Hoisting Indian Tricolor Flag
// =============================================================================

class _IndependenceFlagPainter extends CustomPainter {
  final double loopT;
  final double hoistT;
  final EdgeInsets safePadding;

  const _IndependenceFlagPainter({
    required this.loopT,
    required this.hoistT,
    required this.safePadding,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final easeHoist = Curves.easeOutCubic.transform(hoistT.clamp(0.0, 1.0));
    final poleX = size.width - 106.0;
    final baseY = size.height - safePadding.bottom - 18.0;
    final poleHeight = 165.0;
    final poleTopY = baseY - poleHeight;

    // Soft tricolor petals gently floating down near the right side
    const petalColors = [
      Color(0xFFFF9933),
      Color(0xFFFFFFFF),
      Color(0xFF138808),
    ];
    final petalPaint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 16; i++) {
      final seed = i * 53.7;
      final px = size.width - 160 + ((math.sin(seed) * 0.5 + 0.5) * 145);
      final py = ((loopT * (1 + (i % 2)) + (i * 0.08)) % 1.0) * size.height;
      final sway = math.sin(loopT * math.pi * 4 + seed) * 10;
      petalPaint.color = petalColors[i % 3].withValues(alpha: 0.42);
      canvas.save();
      canvas.translate(px + sway, py);
      canvas.rotate(loopT * math.pi * 2 + seed);
      canvas.drawOval(const Rect.fromLTWH(-4, -2, 8, 4), petalPaint);
      canvas.restore();
    }

    // Subtle pedestal steps
    final basePaint = Paint()..color = const Color(0xCC5D4037);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(poleX, baseY - 3), width: 34, height: 6),
        const Radius.circular(2),
      ),
      basePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(poleX, baseY + 2), width: 46, height: 6),
        const Radius.circular(2),
      ),
      basePaint,
    );

    // Pole (with subtle dark outline for visibility on light backgrounds)
    canvas.drawLine(
      Offset(poleX, baseY - 6),
      Offset(poleX, poleTopY),
      Paint()
        ..color = const Color(0xFF334155).withValues(alpha: 0.7)
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round,
    );
    final polePaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(poleX, baseY - 6), Offset(poleX, poleTopY), polePaint);

    // Golden finial knob at pole top
    canvas.drawCircle(
      Offset(poleX, poleTopY - 2),
      5.2,
      Paint()..color = const Color(0xFFB45309),
    );
    canvas.drawCircle(
      Offset(poleX, poleTopY - 2),
      4.0,
      Paint()..color = const Color(0xFFFBBF24),
    );

    // Flag dimensions and hoist progress
    const flagW = 86.0;
    const flagH = 54.0;
    final startTopY = baseY - flagH - 18.0;
    final currentTopY = startTopY + (poleTopY + 4.0 - startTopY) * easeHoist;

    final stripeH = flagH / 3;
    const colors = [
      Color(0xFFFF9933), // Saffron
      Color(0xFFFFFFFF), // White
      Color(0xFF138808), // Green
    ];

    final wavePhase = loopT * math.pi * 2 * 6;
    final flagPaint = Paint()..style = PaintingStyle.fill;
    final outlinePaint = Paint()
      ..color = const Color(0xFF1E293B).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Draw 3 waving stripes using smooth wave paths
    for (int s = 0; s < 3; s++) {
      final path = Path();
      final y0 = currentTopY + s * stripeH;
      final y1 = y0 + stripeH;
      const steps = 14;
      for (int i = 0; i <= steps; i++) {
        final f = i / steps;
        final x = poleX + 1.5 + f * flagW;
        final wave = math.sin(wavePhase - f * 4.2) * (3.5 * f);
        if (i == 0) {
          path.moveTo(x, y0 + wave);
        } else {
          path.lineTo(x, y0 + wave);
        }
      }
      for (int i = steps; i >= 0; i--) {
        final f = i / steps;
        final x = poleX + 1.5 + f * flagW;
        final wave = math.sin(wavePhase - f * 4.2) * (3.5 * f);
        path.lineTo(x, y1 + wave);
      }
      path.close();
      flagPaint.color = colors[s].withValues(alpha: 0.96);
      canvas.drawPath(path, flagPaint);
      if (s == 1) {
        canvas.drawPath(path, outlinePaint);
      }
    }

    // Ashoka Chakra on center white stripe
    const chakraF = 0.5;
    final cx = poleX + 1.5 + flagW * chakraF;
    final chakraWave = math.sin(wavePhase - chakraF * 4.2) * (3.2 * chakraF);
    final cy = currentTopY + stripeH * 1.5 + chakraWave;
    const cr = 6.2;
    final chakraPaint = Paint()
      ..color = const Color(0xFF000080)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawCircle(Offset(cx, cy), cr, chakraPaint);
    final spokePaint = Paint()
      ..color = const Color(0xFF000080)
      ..strokeWidth = 0.55;
    for (int k = 0; k < 24; k++) {
      final ang = k * math.pi / 12;
      canvas.drawLine(
        Offset(cx, cy),
        Offset(cx + math.cos(ang) * cr, cy + math.sin(ang) * cr),
        spokePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _IndependenceFlagPainter oldDelegate) =>
      oldDelegate.loopT != loopT || oldDelegate.hoistT != hoistT;
}

// =============================================================================
// 3. EID — Golden Crescent Moon, Twinkling Stars & Swaying Lanterns
// =============================================================================

class _EidPainter extends CustomPainter {
  final double loopT;
  final EdgeInsets safePadding;

  const _EidPainter({required this.loopT, required this.safePadding});

  @override
  void paint(Canvas canvas, Size size) {
    final topY = safePadding.top + 8.0;
    const gold = Color(0xFFFBBF24);

    // Subtle glowing crescent moon in top-right area
    final moonCenter = Offset(size.width - 52, topY + 56);
    final pulse = 0.85 + 0.15 * math.sin(loopT * math.pi * 2 * 3);
    canvas.drawCircle(
      moonCenter,
      36,
      Paint()..color = gold.withValues(alpha: 0.14 * pulse),
    );
    canvas.drawCircle(
      moonCenter,
      26,
      Paint()..color = gold.withValues(alpha: 0.22 * pulse),
    );
    final moonPath = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: moonCenter, radius: 19)),
      Path()
        ..addOval(
          Rect.fromCircle(
            center: moonCenter + const Offset(7, -4),
            radius: 17,
          ),
        ),
    );
    canvas.drawPath(moonPath, Paint()..color = gold.withValues(alpha: 0.95));
    canvas.drawPath(
      moonPath,
      Paint()
        ..color = const Color(0xFF92400E).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Twinkling stars along top band (with subtle warm border for visibility)
    final starPaint = Paint()..style = PaintingStyle.fill;
    final starEdge = Paint()
      ..color = const Color(0xFFB45309).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (int i = 0; i < 18; i++) {
      final seed = i * 41.9;
      final sx = 24 + ((math.sin(seed) * 0.5 + 0.5) * (size.width - 48));
      final sy = topY + 14 + ((math.cos(seed * 1.7) * 0.5 + 0.5) * 90);
      final twinkle =
          0.35 + 0.65 * (0.5 + 0.5 * math.sin(loopT * math.pi * 2 * (2 + (i % 3)) + seed));
      final r = 3.0 + (i % 3) * 1.4;
      starPaint.color = const Color(0xFFF59E0B).withValues(alpha: twinkle * 0.92);
      _drawFourPointStar(canvas, Offset(sx, sy), r, starPaint);
      _drawFourPointStar(canvas, Offset(sx, sy), r, starEdge);
    }

    // Two delicate swaying golden lanterns at top-left and near top-right
    _drawLantern(
      canvas,
      anchor: Offset(44, topY),
      chainLen: 46,
      swayAngle: math.sin(loopT * math.pi * 2 * 2) * 0.09,
      glowPulse: pulse,
    );
    _drawLantern(
      canvas,
      anchor: Offset(size.width - 108, topY),
      chainLen: 36,
      swayAngle: math.sin(loopT * math.pi * 2 * 2 + 1.4) * 0.08,
      glowPulse: pulse,
    );
  }

  void _drawLantern(
    Canvas canvas, {
    required Offset anchor,
    required double chainLen,
    required double swayAngle,
    required double glowPulse,
  }) {
    const gold = Color(0xFFF59E0B);
    canvas.save();
    canvas.translate(anchor.dx, anchor.dy);
    canvas.rotate(swayAngle);

    canvas.drawLine(
      Offset.zero,
      Offset(0, chainLen),
      Paint()
        ..color = gold.withValues(alpha: 0.75)
        ..strokeWidth = 1.6,
    );

    final bodyCenter = Offset(0, chainLen + 18);
    // Warm lantern glow
    canvas.drawCircle(
      bodyCenter,
      24,
      Paint()..color = const Color(0xFFFDE047).withValues(alpha: 0.16 * glowPulse),
    );
    // Lantern dome cap
    canvas.drawPath(
      Path()
        ..moveTo(-9, chainLen + 6)
        ..quadraticBezierTo(0, chainLen - 4, 9, chainLen + 6)
        ..close(),
      Paint()..color = const Color(0xFFB45309).withValues(alpha: 0.9),
    );
    // Lantern glowing glass body
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: bodyCenter, width: 16, height: 22),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.78),
    );
    // Lantern frame outline
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: bodyCenter, width: 16, height: 22),
        const Radius.circular(6),
      ),
      Paint()
        ..color = const Color(0xFFB45309).withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // Bottom finial
    canvas.drawCircle(
      Offset(0, chainLen + 31),
      2.6,
      Paint()..color = gold.withValues(alpha: 0.9),
    );

    canvas.restore();
  }

  void _drawFourPointStar(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
        center.dx,
        center.dy,
        center.dx + radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx,
        center.dy,
        center.dx,
        center.dy + radius,
      )
      ..quadraticBezierTo(
        center.dx,
        center.dy,
        center.dx - radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx,
        center.dy,
        center.dx,
        center.dy - radius,
      )
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _EidPainter oldDelegate) =>
      oldDelegate.loopT != loopT;
}

// =============================================================================
// 4. PONGAL — Simmering Clay Pot with Overflowing Froth & Steam
// =============================================================================

class _PongalPainter extends CustomPainter {
  final double loopT;
  final EdgeInsets safePadding;

  const _PongalPainter({required this.loopT, required this.safePadding});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width - 72.0;
    final bottomY = size.height - safePadding.bottom - 20.0;

    // Two sugarcane stalks leaning gently behind the pot
    final canePaint = Paint()
      ..color = const Color(0xFF4D7C0F).withValues(alpha: 0.72)
      ..strokeWidth = 5.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx - 32, bottomY),
      Offset(cx - 56, bottomY - 92),
      canePaint,
    );
    canvas.drawLine(
      Offset(cx + 32, bottomY),
      Offset(cx + 56, bottomY - 92),
      canePaint,
    );

    // Subtle rising steam puffs (soft rim so steam pops on light backgrounds too)
    for (int i = 0; i < 6; i++) {
      final p = (loopT * 3 + i / 6.0) % 1.0;
      final sy = bottomY - 58 - p * 86;
      final sx = cx + math.sin(p * math.pi * 3 + i * 1.4) * (10 + p * 8);
      final sr = 9 + p * 17;
      final sa = (1.0 - p) * 0.62;
      canvas.drawCircle(
        Offset(sx, sy),
        sr,
        Paint()..color = const Color(0xFFFFFBEB).withValues(alpha: sa),
      );
      canvas.drawCircle(
        Offset(sx, sy),
        sr,
        Paint()
          ..color = const Color(0xFF92400E).withValues(alpha: sa * 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    // Small warm cooking fire underneath pot
    final flameFlicker = math.sin(loopT * math.pi * 2 * 10) * 3.0;
    final flameCenter = Offset(cx, bottomY - 4);
    canvas.drawOval(
      Rect.fromCenter(
        center: flameCenter,
        width: 34 + flameFlicker.abs(),
        height: 16 + flameFlicker,
      ),
      Paint()..color = const Color(0xFFEA580C).withValues(alpha: 0.7),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: flameCenter + const Offset(0, 2),
        width: 18,
        height: 10 + flameFlicker * 0.5,
      ),
      Paint()..color = const Color(0xFFFDE047).withValues(alpha: 0.85),
    );

    // Clay pot rounded body
    final potCenter = Offset(cx, bottomY - 30);
    canvas.drawOval(
      Rect.fromCenter(center: potCenter, width: 64, height: 48),
      Paint()..color = const Color(0xFFB45309).withValues(alpha: 0.92),
    );
    // Decorative yellow/cream band around pot belly
    canvas.drawArc(
      Rect.fromCenter(center: potCenter + const Offset(0, 2), width: 60, height: 34),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..color = const Color(0xFFFEF3C7).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    // Pot neck & rim
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, bottomY - 52), width: 42, height: 10),
        const Radius.circular(5),
      ),
      Paint()..color = const Color(0xFF92400E).withValues(alpha: 0.95),
    );

    // Animated overflowing Pongal foam / froth
    final foamBump = math.sin(loopT * math.pi * 2 * 6) * 2.5;
    final foamPaint = Paint()..color = const Color(0xFFFFFBEB).withValues(alpha: 0.92);
    canvas.drawCircle(Offset(cx - 12, bottomY - 56), 9 + foamBump * 0.3, foamPaint);
    canvas.drawCircle(Offset(cx, bottomY - 60 - foamBump * 0.4), 12, foamPaint);
    canvas.drawCircle(Offset(cx + 12, bottomY - 56), 9 - foamBump * 0.2, foamPaint);
    // Flowing milk drips down side of pot
    final dripLen = 10 + (math.sin(loopT * math.pi * 2 * 4) * 0.5 + 0.5) * 14;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 18, bottomY - 55, 6, dripLen),
        const Radius.circular(3),
      ),
      foamPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx + 11, bottomY - 55, 5.5, dripLen * 0.8),
        const Radius.circular(3),
      ),
      foamPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _PongalPainter oldDelegate) =>
      oldDelegate.loopT != loopT;
}

// =============================================================================
// 5. DIWALI — Glowing Diyas & Floating Golden Sparks
// =============================================================================

class _DiwaliPainter extends CustomPainter {
  final double loopT;
  final EdgeInsets safePadding;

  const _DiwaliPainter({required this.loopT, required this.safePadding});

  @override
  void paint(Canvas canvas, Size size) {
    final bottomY = size.height - safePadding.bottom - 18.0;

    // Gentle floating golden sparkles (rich amber + bright gold for high visibility)
    final sparkPaint = Paint()..style = PaintingStyle.fill;
    final sparkGlow = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 28; i++) {
      final seed = i * 37.3;
      final sx = 18 + ((math.sin(seed) * 0.5 + 0.5) * (size.width - 36));
      final p = (loopT * (1 + (i % 2)) + (i * 0.09)) % 1.0;
      final sy = size.height - safePadding.bottom - p * (size.height * 0.78);
      final alpha = math.sin(p * math.pi) * 0.9;
      final r = 2.4 + (i % 3) * 1.1;
      sparkGlow.color = const Color(0xFFEA580C).withValues(alpha: alpha * 0.38);
      canvas.drawCircle(Offset(sx, sy), r * 1.9, sparkGlow);
      sparkPaint.color = const Color(0xFFF59E0B).withValues(alpha: alpha);
      canvas.drawCircle(Offset(sx, sy), r, sparkPaint);
    }

    // Glowing terracotta diyas along bottom corners
    final positions = [
      Offset(48, bottomY),
      Offset(size.width * 0.5, bottomY),
      Offset(size.width - 48, bottomY),
    ];
    for (int i = 0; i < positions.length; i++) {
      final flicker = math.sin(loopT * math.pi * 2 * 10 + i * 2.1);
      final p = positions[i];
      // Warm ambient halo
      canvas.drawCircle(
        p + const Offset(0, -14),
        34 + flicker * 3,
        Paint()..color = const Color(0xFFF59E0B).withValues(alpha: 0.16),
      );
      // Clay lamp bowl
      canvas.drawPath(
        Path()
          ..moveTo(p.dx - 20, p.dy - 6)
          ..quadraticBezierTo(p.dx, p.dy + 12, p.dx + 20, p.dy - 6)
          ..close(),
        Paint()..color = const Color(0xFFB45309).withValues(alpha: 0.92),
      );
      // Flame outer & inner
      final flamePath = Path()
        ..moveTo(p.dx, p.dy - 26 - flicker * 2)
        ..quadraticBezierTo(p.dx + 8, p.dy - 12, p.dx, p.dy - 6)
        ..quadraticBezierTo(p.dx - 8, p.dy - 12, p.dx, p.dy - 26 - flicker * 2);
      canvas.drawPath(
        flamePath,
        Paint()..color = const Color(0xFFF97316).withValues(alpha: 0.88),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: p + const Offset(0, -12),
          width: 6,
          height: 10 + flicker,
        ),
        Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.95),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DiwaliPainter oldDelegate) =>
      oldDelegate.loopT != loopT;
}

// =============================================================================
// 6. NEW YEAR — Drifting Confetti & Soft Firework Bursts
// =============================================================================

class _NewYearPainter extends CustomPainter {
  final double loopT;
  final EdgeInsets safePadding;

  const _NewYearPainter({required this.loopT, required this.safePadding});

  @override
  void paint(Canvas canvas, Size size) {
    const palette = [
      Color(0xFFD97706), // Deep Gold
      Color(0xFF1D4ED8), // Royal Blue
      Color(0xFFDC2626), // Celebration Red
      Color(0xFF64748B), // Crisp Silver
    ];

    // Two gentle blooming firework bursts near top corners
    _drawBurst(
      canvas,
      Offset(size.width * 0.2, safePadding.top + 86),
      (loopT * 3) % 1.0,
      const Color(0xFFD97706),
    );
    _drawBurst(
      canvas,
      Offset(size.width * 0.8, safePadding.top + 108),
      (loopT * 3 + 0.5) % 1.0,
      const Color(0xFF1D4ED8),
    );

    // Drifting confetti ribbons
    final paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 34; i++) {
      final seed = i * 67.13;
      final baseX = ((math.sin(seed) * 0.5) + 0.5) * size.width;
      final speed = 1 + (i % 3);
      final y = (((seed * 0.17) % 1.0 + loopT * speed) % 1.0) * size.height;
      final x = baseX + math.sin(loopT * math.pi * 4 + seed) * 16;
      paint.color = palette[i % palette.length].withValues(alpha: 0.78);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(loopT * math.pi * 2 * (1 + (i % 2)) + seed);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-5.0, -2.4, 10.0, 4.8),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  void _drawBurst(Canvas canvas, Offset center, double p, Color color) {
    final radius = 8 + p * 44;
    final alpha = (1.0 - p) * 0.65;
    final rayPaint = Paint()
      ..color = color.withValues(alpha: alpha)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const rays = 12;
    for (int i = 0; i < rays; i++) {
      final ang = i * math.pi * 2 / rays;
      final start = Offset(
        center.dx + math.cos(ang) * (radius * 0.4),
        center.dy + math.sin(ang) * (radius * 0.4),
      );
      final end = Offset(
        center.dx + math.cos(ang) * radius,
        center.dy + math.sin(ang) * radius,
      );
      canvas.drawLine(start, end, rayPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _NewYearPainter oldDelegate) =>
      oldDelegate.loopT != loopT;
}
