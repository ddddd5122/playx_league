import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'
    hide Text, TextStyle;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:audioplayers/audioplayers.dart';
import 'services/match_ocr/match_ocr_models.dart';
import 'services/match_ocr/match_ocr_service.dart';
import 'match_flow.dart';

const _webClientId =
    '335285185757-5c4lpp2otdn3vadgbs1t9juvj8kr10mt.apps.googleusercontent.com';

const _kHeadlineFamily = 'Barlow Condensed Black';
const _kHeadlineFallback = ['Roboto Condensed'];

const _kAuthNetworkTimeout = Duration(seconds: 18);

Future<void> _clearAuthSession({bool disconnectGoogle = false}) async {
  final googleSignIn = GoogleSignIn(
    serverClientId: _webClientId,
    scopes: const ['email', 'profile', 'openid'],
  );

  try {
    await Supabase.instance.client.auth.signOut();
  } catch (_) {
    // ignore
  }

  try {
    await googleSignIn.signOut();
  } catch (_) {
    // ignore
  }

  if (disconnectGoogle) {
    try {
      await googleSignIn.disconnect();
    } catch (_) {
      // ignore
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Supabase.initialize(
    url: 'https://wvhhpqurwdfzkxywghdw.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Ind2aGhwcXVyd2Rmemt4eXdnaGR3Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzE5MTk5MDUsImV4cCI6MjA4NzQ5NTkwNX0.OqiAUQgKFSVo1fanq_YHKsOq5QcYVbnuSg-mxg2cirI',
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlayX League',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        textTheme: const TextTheme().apply(fontFamily: 'Barlow'),
      ),
      home: const SplashGate(),
    );
  }
}

class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with TickerProviderStateMixin {
  static const _splashDuration = Duration(milliseconds: 1800);
  late final AnimationController _introController;
  late final AnimationController _ambientController;
  StreamSubscription<AccelerometerEvent>? _accelerometerSub;
  bool _done = false;
  bool _showLogo = false;
  bool _showDots = false;
  Offset _gridOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
    _accelerometerSub = accelerometerEventStream().listen((event) {
      if (!mounted) return;
      final targetDx = (-event.x).clamp(-3.0, 3.0) * 2.2;
      final targetDy = (event.y).clamp(-3.0, 3.0) * 1.8;
      setState(() {
        _gridOffset = Offset(
          _gridOffset.dx * 0.88 + targetDx * 0.12,
          _gridOffset.dy * 0.88 + targetDy * 0.12,
        );
      });
    });
    Future.delayed(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() {
        _showLogo = true;
      });
      _introController.forward();
    });
    Future.delayed(const Duration(milliseconds: 620), () {
      if (!mounted) return;
      setState(() {
        _showDots = true;
      });
    });
    Future.delayed(_splashDuration, _finishSplash);
  }

  void _finishSplash() {
    if (!mounted) return;
    setState(() {
      _done = true;
    });
  }

  @override
  void dispose() {
    _accelerometerSub?.cancel();
    _introController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
    if (_done) {
      return const AuthGate();
    }
    return SplashScreen(
      introController: _introController,
      ambientController: _ambientController,
      showLogo: _showLogo,
      showDots: _showDots,
      gridOffset: _gridOffset,
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({
    super.key,
    required this.introController,
    required this.ambientController,
    required this.showLogo,
    required this.showDots,
    required this.gridOffset,
  });

  final AnimationController introController;
  final AnimationController ambientController;
  final bool showLogo;
  final bool showDots;
  final Offset gridOffset;

  static const _backgroundColor = Color(0xFF0A0A12);
  static const _backgroundTop = Color(0xFF121226);
  static const _backgroundBottom = Color(0xFF07070E);
  static const _gridColor = Color(0x06E94560);
  static const _accentColor = Color(0xFFE94560);
  static const _accentDark = Color(0xFFA61E33);

  double _pulseEnvelope(double t) {
    if (t <= 0.22 || t >= 0.64) return 0;
    if (t <= 0.38) {
      return Curves.easeOutCubic.transform((t - 0.22) / 0.16);
    }
    return Curves.easeInCubic.transform(1 - ((t - 0.38) / 0.26));
  }

  double _chromaticEnvelope(double t) {
    if (t <= 0.34 || t >= 0.46) return 0;
    if (t <= 0.39) {
      return Curves.easeOut.transform((t - 0.34) / 0.05);
    }
    return Curves.easeIn.transform(1 - ((t - 0.39) / 0.07));
  }

  @override
  Widget build(BuildContext context) {
    final scale = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: introController, curve: Curves.easeOutBack),
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: introController, curve: Curves.easeOut));

    return AnimatedBuilder(
      animation: Listenable.merge([introController, ambientController]),
      builder: (context, _) {
        final introT = introController.value;
        final ambientT = ambientController.value;
        final pulse = _pulseEnvelope(introT);
        final chroma = _chromaticEnvelope(introT);
        final flareOpacity = pulse * 0.38;
        final gridColor = _gridColor.withValues(
          alpha: (_gridColor.a + 0.045 * pulse).clamp(0.0, 1.0).toDouble(),
        );
        final glowCore = 0.16 + pulse * 0.24;

        return Scaffold(
          backgroundColor: _backgroundColor,
          body: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.24),
                    radius: 1.05,
                    colors: [
                      _backgroundTop.withValues(alpha: 0.94),
                      _backgroundColor,
                      _backgroundBottom,
                    ],
                    stops: const [0.0, 0.58, 1.0],
                  ),
                ),
              ),
              CustomPaint(
                painter: _GridPainter(
                  color: gridColor,
                  offset: gridOffset,
                  strokeWidth: 0.7,
                ),
              ),
              CustomPaint(
                painter: _GeoLinesPainter(
                  color: const Color(0x14FF6C86),
                  progress: ambientT,
                ),
              ),
              CustomPaint(
                painter: _DustParticlesPainter(
                  color: const Color(0x26FFFFFF),
                  progress: ambientT,
                ),
              ),
              IgnorePointer(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.easeOut,
                  opacity: showLogo ? 1 : 0,
                  child: Center(
                    child: Transform.translate(
                      offset: const Offset(0, -38),
                      child: SizedBox(
                        width: 420,
                        height: 420,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 180,
                              height: 180,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    const Color(0xFF5C0F1C).withValues(
                                      alpha: 0.18 + pulse * 0.2,
                                    ),
                                    const Color(0xFF5C0F1C).withValues(alpha: 0.0),
                                  ],
                                  stops: const [0.0, 1.0],
                                ),
                              ),
                            ),
                            Container(
                              width: 240,
                              height: 240,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    const Color(0xFFFF5470).withValues(
                                      alpha: 0.12 + pulse * 0.1,
                                    ),
                                    const Color(0xFFFF5470).withValues(alpha: 0.0),
                                  ],
                                  stops: const [0.0, 1.0],
                                ),
                              ),
                            ),
                            Container(
                              width: 280,
                              height: 280,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    const Color(0xFFE94560).withValues(
                                      alpha: 0.1 + pulse * 0.1,
                                    ),
                                    const Color(0xFFE94560).withValues(alpha: 0.0),
                                  ],
                                  stops: const [0.0, 1.0],
                                ),
                              ),
                            ),
                            Container(
                              width: 390,
                              height: 390,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    const Color(0xFFFF3F5C).withValues(
                                      alpha: 0.06 + pulse * 0.06,
                                    ),
                                    const Color(0xFFFF3F5C).withValues(alpha: 0.0),
                                  ],
                                  stops: const [0.0, 1.0],
                                ),
                              ),
                            ),
                            Container(
                              width: 470,
                              height: 470,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    const Color(0x33E94560).withValues(
                                      alpha: 0.09 + glowCore * 0.18,
                                    ),
                                    const Color(0x00E94560),
                                  ],
                                  stops: const [0.0, 1.0],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 600),
                    opacity: showLogo ? 1 : 0,
                    child: SlideTransition(
                      position: slide,
                      child: ScaleTransition(
                        scale: scale,
                        child: SizedBox(
                          width: 120,
                          height: 120,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              IgnorePointer(
                                child: _LensFlarePulse(
                                  color: _accentColor,
                                  opacity: flareOpacity,
                                  diameter: 170,
                                  streakWidth: 210,
                                ),
                              ),
                              IgnorePointer(
                                child: _ChromaticEdgePulse(
                                  intensity: chroma,
                                  size: 84,
                                ),
                              ),
                              _ShieldBadge(
                                color: _accentColor,
                                darkColor: _accentDark,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 600),
                    opacity: showLogo ? 1 : 0,
                    child: SlideTransition(
                      position: slide,
                      child: Column(
                        children: [
                          Text(
                            'PLAYX LEAGUE',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: _kHeadlineFamily,
                              fontFamilyFallback: _kHeadlineFallback,
                              color: Colors.white,
                              fontSize: 38,
                              fontWeight: FontWeight.w600,
                              height: 1.0,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'COMPETITIVE PLATFORM',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Barlow Condensed',
                              color: Color(0x66FFFFFF),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Positioned(
                bottom: 60,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 600),
                  opacity: showDots ? 1 : 0,
                  child: const SplashLineLoading(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ShieldBadge extends StatefulWidget {
  const _ShieldBadge({required this.color, required this.darkColor});

  final Color color;
  final Color darkColor;

  @override
  State<_ShieldBadge> createState() => _ShieldBadgeState();
}

class _LensFlarePulse extends StatelessWidget {
  const _LensFlarePulse({
    required this.color,
    required this.opacity,
    this.diameter = 250,
    this.streakWidth = 300,
  });

  final Color color;
  final double opacity;
  final double diameter;
  final double streakWidth;

  @override
  Widget build(BuildContext context) {
    final safeOpacity = opacity.clamp(0.0, 1.0).toDouble();

    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: diameter * 0.72,
          height: diameter * 0.72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: 0.06 * safeOpacity),
              width: 1.2,
            ),
          ),
        ),
        Container(
          width: diameter,
          height: diameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                color.withValues(alpha: 0.1 * safeOpacity),
                color.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 0.74],
            ),
          ),
        ),
        Transform.rotate(
          angle: -0.28,
          child: Container(
            width: streakWidth,
            height: 2.2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0.0),
                  const Color(0xFF7A1A2C).withValues(alpha: 0.12 * safeOpacity),
                  const Color(0xFFFF4A68).withValues(alpha: 0.16 * safeOpacity),
                  const Color(0xFF7A1A2C).withValues(alpha: 0.12 * safeOpacity),
                  color.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
        Transform.rotate(
          angle: 0.31,
          child: Container(
            width: streakWidth * 0.72,
            height: 1.6,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0.0),
                  const Color(0xFFB92E45).withValues(alpha: 0.1 * safeOpacity),
                  const Color(0xFFFF6A84).withValues(alpha: 0.16 * safeOpacity),
                  const Color(0xFFB92E45).withValues(alpha: 0.1 * safeOpacity),
                  color.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChromaticEdgePulse extends StatelessWidget {
  const _ChromaticEdgePulse({required this.intensity, this.size = 84});

  final double intensity;
  final double size;

  @override
  Widget build(BuildContext context) {
    final i = intensity.clamp(0.0, 1.0).toDouble();
    if (i <= 0.001) return const SizedBox.shrink();

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(-1.2 * i, 0),
            child: CustomPaint(
              size: Size.square(size * 0.72),
              painter: _ShieldPainter(
                color: const Color(0xFF2DD2FF).withValues(alpha: 0.18 * i),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(1.2 * i, 0),
            child: CustomPaint(
              size: Size.square(size * 0.72),
              painter: _ShieldPainter(
                color: const Color(0xFFFF4060).withValues(alpha: 0.2 * i),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DustParticlesPainter extends CustomPainter {
  const _DustParticlesPainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0).toDouble();
    final paint = Paint()..style = PaintingStyle.fill;

    for (var i = 0; i < 24; i++) {
      final seed = i + 1.0;
      final baseX = (sin(seed * 12.9898) * 43758.5453).abs() % 1.0;
      final baseY = (sin(seed * 39.3467) * 24634.6345).abs() % 1.0;
      final drift = (p * (8 + i * 0.35)) % 1.0;
      final x = ((baseX + drift * 0.095) % 1.0) * size.width;
      final y = ((baseY + drift * 0.165) % 1.0) * size.height;
      final radius = 0.5 + (i % 4) * 0.28;
      final alpha = (0.012 + (i % 5) * 0.005).clamp(0.0, 0.045).toDouble();
      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DustParticlesPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _ShieldBadgeState extends State<_ShieldBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_pulseController.value);
        final glowA = 0.14 + t * 0.16;
        final glowB = 0.07 + t * 0.1;
        return Container(
          height: 80,
          width: 80,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFFFF566E),
                widget.color,
                widget.darkColor,
              ],
              stops: const [0.0, 0.42, 1.0],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0x80FF7285), width: 1.1),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: glowA),
                blurRadius: 30 + 8 * t,
                spreadRadius: 0.5 + 1.2 * t,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: widget.color.withValues(alpha: glowB),
                blurRadius: 14 + 4 * t,
                spreadRadius: 0.2 + 0.8 * t,
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                left: 8,
                right: 8,
                top: 6,
                child: Container(
                  height: 20,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x66FFFFFF), Color(0x00FFFFFF)],
                    ),
                  ),
                ),
              ),
              Center(
                child: SvgPicture.asset(
                  'assets/icons/shield.svg',
                  width: 44,
                  height: 44,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ShieldPainter extends CustomPainter {
  const _ShieldPainter({required this.color, this.fill = false});

  final Color color;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width / 2, 2)
      ..lineTo(size.width - 6, 8)
      ..lineTo(size.width - 6, size.height * 0.55)
      ..quadraticBezierTo(
        size.width - 6,
        size.height * 0.82,
        size.width / 2,
        size.height - 2,
      )
      ..quadraticBezierTo(6, size.height * 0.82, 6, size.height * 0.55)
      ..lineTo(6, 8)
      ..close();

    if (fill) {
      final fillPaint = Paint()
        ..color = color.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, fillPaint);
    }

    canvas.drawPath(path, strokePaint);

    final checkPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final check = Path()
      ..moveTo(size.width * 0.32, size.height * 0.54)
      ..lineTo(size.width * 0.44, size.height * 0.66)
      ..lineTo(size.width * 0.7, size.height * 0.38);

    canvas.drawPath(check, checkPaint);
  }

  @override
  bool shouldRepaint(covariant _ShieldPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.fill != fill;
}

class _GridPainter extends CustomPainter {
  const _GridPainter({
    required this.color,
    this.gridSize = 32,
    this.offset = Offset.zero,
    this.strokeWidth = 1,
  });

  final Color color;
  final double gridSize;
  final Offset offset;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth;

    final startX = -gridSize + (offset.dx % gridSize);
    final startY = -gridSize + (offset.dy % gridSize);

    for (double x = startX; x <= size.width + gridSize; x += gridSize) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = startY; y <= size.height + gridSize; y += gridSize) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.gridSize != gridSize ||
      oldDelegate.offset != offset ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _GeoLinesPainter extends CustomPainter {
  const _GeoLinesPainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.clamp(0.0, 1.0).toDouble();
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.9;

    for (var i = 0; i < 12; i++) {
      final n = i / 11;
      final y = size.height * (0.08 + n * 0.84);
      final wave = sin((t * pi * 2) + i * 0.7) * 10;
      final start = Offset(size.width * 0.08 + wave, y);
      final end = Offset(size.width * 0.92 + wave * 0.35, y + 1.8);
      paint.color = color.withValues(alpha: 0.02 + (i % 4) * 0.01);
      canvas.drawLine(start, end, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GeoLinesPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withOpacity(0.0)],
          stops: const [0.0, 0.7],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({required this.value, required this.label, this.icon});

  final String value;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: const Color(0x22E94560),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: const Color(0x38E94560)),
            ),
            child: Icon(icon, size: 13, color: const Color(0xFFE97A8C)),
          ),
          const SizedBox(height: 6),
        ],
        Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFE94560),
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 11),
        ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 58,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.06),
            const Color(0x44E94560),
            Colors.white.withValues(alpha: 0.06),
          ],
        ),
      ),
    );
  }
}

class _NoiseDotsPainter extends CustomPainter {
  const _NoiseDotsPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 70; i++) {
      final seed = i + 0.73;
      final x = ((sin(seed * 22.17) * 15431.73).abs() % 1.0) * size.width;
      final y = ((sin(seed * 61.93) * 21942.11).abs() % 1.0) * size.height;
      final r = 0.35 + (i % 3) * 0.22;
      paint.color = color.withValues(alpha: 0.012 + (i % 4) * 0.004);
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _NoiseDotsPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _InputField extends StatefulWidget {
  const _InputField({
    required this.label,
    required this.controller,
    required this.hintText,
    this.keyboardType,
    this.onChanged,
    this.helperText,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final String? helperText;

  @override
  State<_InputField> createState() => _InputFieldState();
}

class _InputFieldState extends State<_InputField> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isFocused = _focusNode.hasFocus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label.toUpperCase(),
          style: TextStyle(
            color: isFocused ? const Color(0xFFEFA4AF) : const Color(0x80FFFFFF),
            fontSize: 11,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: isFocused
                ? const [
                    BoxShadow(
                      color: Color(0x26E94560),
                      blurRadius: 18,
                      spreadRadius: 0.5,
                      offset: Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: TextField(
            focusNode: _focusNode,
            controller: widget.controller,
            onChanged: widget.onChanged,
            keyboardType: widget.keyboardType,
            style: const TextStyle(color: Colors.white, fontSize: 15),
            decoration: InputDecoration(
              hintText: widget.hintText,
              hintStyle: const TextStyle(color: Color(0x66FFFFFF)),
              filled: true,
              fillColor: isFocused
                  ? const Color(0xFF171422)
                  : const Color(0xFF111111),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x1AFFFFFF)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x1FFFFFFF)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x80E94560), width: 1.2),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
        ),
        if (widget.helperText != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.helperText!,
            style: const TextStyle(color: Color(0x40FFFFFF), fontSize: 11),
          ),
        ],
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.outlined = false,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool enabled;
  final bool outlined;
  final IconData? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isPrimary = !outlined;
    final canTap = enabled && !isLoading;
    final activeGlow = [
      const BoxShadow(
        color: Color(0x59E94560),
        blurRadius: 22,
        offset: Offset(0, 8),
      ),
      const BoxShadow(
        color: Color(0x26E94560),
        blurRadius: 42,
        offset: Offset(0, 16),
      ),
    ];
    final idleGlow = [
      const BoxShadow(
        color: Color(0x12000000),
        blurRadius: 14,
        offset: Offset(0, 6),
      ),
    ];
    return SizedBox(
      width: double.infinity,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeInOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: isPrimary
              ? (canTap
                    ? const LinearGradient(
                        colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : const LinearGradient(
                        colors: [Color(0xFF2A273A), Color(0xFF232233)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ))
              : null,
          color: outlined ? const Color(0xFF1A1A2A) : null,
          boxShadow: isPrimary ? (canTap ? activeGlow : idleGlow) : null,
          border: outlined
              ? Border.all(color: const Color(0x59E94560))
              : (!canTap
                    ? Border.all(color: const Color(0x2EFFFFFF))
                    : null),
        ),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: canTap ? 1 : 0.86,
          child: ElevatedButton(
            onPressed: canTap ? onPressed : null,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: outlined ? const Color(0xFFE94560) : Colors.white,
              disabledForegroundColor: const Color(0xAAFFFFFF),
              disabledBackgroundColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide.none,
              ),
              elevation: 0,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLoading) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (icon != null) ...[
                  Icon(icon, size: 18),
                  const SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PulseIconBadge extends StatefulWidget {
  const _PulseIconBadge({required this.icon, required this.color});

  final String icon;
  final Color color;

  @override
  State<_PulseIconBadge> createState() => _PulseIconBadgeState();
}

class _PulseIconBadgeState extends State<_PulseIconBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 86,
      height: 86,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = Curves.easeOut.transform(_controller.value);
              final scale = 0.85 + (t * 0.65);
              final alpha = (0.36 * (1 - t)).clamp(0.0, 1.0);
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: widget.color.withValues(alpha: alpha),
                      width: 2,
                    ),
                  ),
                ),
              );
            },
          ),
          TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 380),
            tween: Tween(begin: 0.88, end: 1),
            curve: Curves.easeOutBack,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: 0.14),
                border: Border.all(color: widget.color.withValues(alpha: 0.42)),
              ),
              alignment: Alignment.center,
              child: Text(widget.icon, style: const TextStyle(fontSize: 28)),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({
    required this.step,
    required this.isActive,
    required this.isComplete,
    this.isError = false,
  });

  final int step;
  final bool isActive;
  final bool isComplete;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isError
            ? const LinearGradient(colors: [Color(0xFFE94560), Color(0xFF8F1226)])
            : isActive
            ? const LinearGradient(
                colors: [Color(0xFFE94560), Color(0xFFA61E33)],
              )
            : null,
        color: isComplete ? const Color(0xFFE94560) : const Color(0xFF111111),
        border: isComplete || isActive || isError
            ? null
            : Border.all(color: const Color(0x1AFFFFFF)),
      ),
      child: Center(
        child: isError
            ? const Icon(Icons.close, size: 14, color: Colors.white)
            : isComplete
            ? const Icon(Icons.check, size: 14, color: Colors.white)
            : Text(
                '$step',
                style: TextStyle(
                  color: isActive || isComplete
                      ? Colors.white
                      : const Color(0x66FFFFFF),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }
}

class _StepItem extends StatelessWidget {
  const _StepItem({
    required this.number,
    required this.text,
    this.icon,
    this.done = false,
    this.showConnector = false,
    this.trailing,
  });

  final String number;
  final String text;
  final IconData? icon;
  final bool done;
  final bool showConnector;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final accent = const Color(0xFFE94560);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: SizedBox(
              height: showConnector ? 56 : 22,
              child: Column(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withValues(alpha: 0.14),
                      border: Border.all(color: accent.withValues(alpha: 0.35)),
                    ),
                    child: Center(
                      child: icon != null
                          ? Icon(icon, size: 12, color: accent)
                          : Text(
                              number,
                              style: TextStyle(
                                color: accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                  if (showConnector)
                    Expanded(
                      child: Container(
                        width: 1,
                        margin: const EdgeInsets.only(top: 6),
                        color: const Color(0x26FFFFFF),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: const TextStyle(
                    color: Color(0xA6FFFFFF),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 12),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Color(0xB3FFFFFF),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepTransition extends StatelessWidget {
  const _StepTransition({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      opacity: active ? 1 : 0,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        offset: active ? Offset.zero : const Offset(0, 0.06),
        child: child,
      ),
    );
  }
}

class _PingCircle extends StatefulWidget {
  const _PingCircle({
    required this.size,
    required this.delay,
    required this.color,
  });

  final double size;
  final Duration delay;
  final Color color;

  @override
  State<_PingCircle> createState() => _PingCircleState();
}

class _PingCircleState extends State<_PingCircle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    Future.delayed(widget.delay, () {
      if (mounted) {
        _controller.repeat();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final scale = 1.0 + 0.12 * sin(t * pi * 2);
        final opacity = 0.4 + 0.5 * sin(t * pi);
        return Opacity(
          opacity: opacity.clamp(0.1, 0.9),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: widget.color, width: 2),
        ),
      ),
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      decoration: const BoxDecoration(color: Color(0xFF0A0A12)),
      child: SafeArea(top: false, child: child),
    );
  }
}

class SplashLineLoading extends StatefulWidget {
  const SplashLineLoading({super.key});

  @override
  State<SplashLineLoading> createState() => _SplashLineLoadingState();
}

class _SplashLineLoadingState extends State<SplashLineLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = Curves.easeInOut.transform(_controller.value);
        return Center(
          child: SizedBox(
            width: 160,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1AE94560),
                        blurRadius: 18,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: progress,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x66E94560),
                                    blurRadius: 10,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: const SizedBox(height: 6),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment(-1 + progress * 2, 0),
                          child: Container(
                            width: 34,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.0),
                                  Colors.white.withValues(alpha: 0.26),
                                  Colors.white.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session =
            snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;
        if (session == null) {
          return const SignInPage();
        }
        return const VerificationGate();
      },
    );
  }
}

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  static const _ctaAnimDuration = Duration(milliseconds: 180);
  static const _postErrorStateDelay = Duration(milliseconds: 450);

  bool _loading = false;
  _AuthCtaState _ctaState = _AuthCtaState.idle;

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: _webClientId,
    scopes: const ['email', 'profile', 'openid'],
  );

  void _showAuthError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF1A1A28),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _signInWithGoogle() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _ctaState = _AuthCtaState.loading;
    });

    try {
      if (kDebugMode) {
        debugPrint('[Auth] Native Google sign-in started');
        debugPrint('[Auth] webClientId=$_webClientId');
      }

      // Не разрываем Google-сессию принудительно перед signIn:
      // это может провоцировать нестабильность на части устройств.
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {
        // ignore
      }

      final googleUser = await _googleSignIn.signIn().timeout(
        _kAuthNetworkTimeout,
      );
      if (googleUser == null) {
        if (mounted) {
          setState(() {
            _ctaState = _AuthCtaState.idle;
          });
        }
        return;
      }

      final googleAuth = await googleUser.authentication.timeout(
        _kAuthNetworkTimeout,
      );
      final idToken = googleAuth.idToken;
      final accessToken = googleAuth.accessToken;

      if (idToken == null) {
        throw Exception('Google Sign-In вернул пустой idToken');
      }

      await Supabase.instance.client.auth
          .signInWithIdToken(
            provider: OAuthProvider.google,
            idToken: idToken,
            accessToken: accessToken,
          )
          .timeout(_kAuthNetworkTimeout);
      if (mounted) {
        setState(() {
          _ctaState = _AuthCtaState.success;
        });
      }
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _ctaState = _AuthCtaState.error;
        });
      }
      _showAuthError(
        'Сеть отвечает слишком долго. Проверь интернет и попробуй снова.',
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _ctaState = _AuthCtaState.error;
        });
      }

      if (e is AuthException) {
        _showAuthError('Ошибка авторизации: ${e.message}');
      } else if (e is PlatformException) {
        if (kDebugMode) {
          debugPrint('[Auth] PlatformException code=${e.code} message=${e.message} details=${e.details}');
        }

        final looksLikeDeveloperError =
            e.code == 'sign_in_failed' ||
            (e.message?.contains('ApiException: 10') ?? false);

        if (looksLikeDeveloperError) {
          _showAuthError('Нативный Google вход отклонён (OAuth/keystore). Проверь SHA-1 и Android OAuth client.');
        } else {
          _showAuthError('Не удалось выполнить вход через Google. Попробуй ещё раз.');
        }
      } else {
        if (kDebugMode) {
          debugPrint('[Auth] Unknown sign-in error: ${e.runtimeType} $e');
        }
        _showAuthError('Не удалось выполнить вход через Google. Попробуй ещё раз.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
        if (_ctaState == _AuthCtaState.error) {
          await Future.delayed(_postErrorStateDelay);
          if (mounted) {
            setState(() {
              _ctaState = _AuthCtaState.idle;
            });
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A12),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1C0B12), Color(0xFF0A0A12)],
                      stops: [0.0, 0.66],
                    ),
                  ),
                ),
                Container(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(-0.45, -0.62),
                      radius: 1.08,
                      colors: [Color(0x222C344A), Color(0x00000000)],
                      stops: [0.0, 1.0],
                    ),
                  ),
                ),
                Positioned(
                  top: -60,
                  right: -60,
                  child: _GlowCircle(size: 280, color: const Color(0x2EE94560)),
                ),
                Positioned(
                  top: 60,
                  left: -40,
                  child: _GlowCircle(size: 160, color: const Color(0x12E94560)),
                ),
                CustomPaint(
                  painter: const _GridPainter(
                    color: Color(0x08E94560),
                    gridSize: 28,
                  ),
                ),
                CustomPaint(
                  painter: const _NoiseDotsPainter(color: Color(0x33FFFFFF)),
                ),
                Positioned(
                  left: 32,
                  right: 32,
                  bottom: 44,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0x66E94560),
                                  blurRadius: 28,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: Center(
                              child: SvgPicture.asset(
                                'assets/icons/shield.svg',
                                width: 28,
                                height: 28,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PLAYX LEAGUE',
                                style: const TextStyle(
                                  fontFamily: 'Barlow Condensed',
                                  color: const Color(0xFFE94560),
                                  fontSize: 12,
                                  letterSpacing: 4,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'COMPETITIVE PLATFORM',
                                style: const TextStyle(
                                  fontFamily: 'Barlow Condensed',
                                  color: const Color(0x8AFFFFFF),
                                  fontSize: 11,
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      const Text(
                        'ВОЙДИ\nИ ПОБЕЖДАЙ',
                        style: TextStyle(
                          fontFamily: _kHeadlineFamily,
                          fontFamilyFallback: _kHeadlineFallback,
                          color: Colors.white,
                          fontSize: 39,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.7,
                          height: 0.95,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Рейтинговые матчи, турниры\nи честная конкуренция в Standoff 2',
                        style: TextStyle(
                          color: Color(0x99FFFFFF),
                          fontSize: 14,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0x8C161824), Color(0xA01A1420)],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0x33FFFFFF)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1AE94560),
                              blurRadius: 20,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Row(
                          children: [
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: _StatItem(
                                  value: '1.2K+',
                                  label: 'Онлайн',
                                  icon: Icons.groups_2_outlined,
                                ),
                              ),
                            ),
                            _StatDivider(),
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: _StatItem(
                                  value: '94K',
                                  label: 'Игроков',
                                  icon: Icons.videogame_asset_outlined,
                                ),
                              ),
                            ),
                            _StatDivider(),
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: _StatItem(
                                  value: '#1',
                                  label: 'SO2 Platform',
                                  icon: Icons.emoji_events_outlined,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 44),
            decoration: const BoxDecoration(
              color: Color(0xFF0D0D18),
              border: Border(top: BorderSide(color: Color(0x0FFFFFFF))),
            ),
            child: Column(
              children: [
                Text(
                  'ВОЙТИ ЧЕРЕЗ',
                  style: const TextStyle(
                    fontFamily: _kHeadlineFamily,
                    fontFamilyFallback: _kHeadlineFallback,
                    color: const Color(0x85FFFFFF),
                    fontSize: 10,
                    letterSpacing: 3,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: Semantics(
                    button: true,
                    label: 'Войти через Google',
                    child: ElevatedButton(
                      onPressed: _loading ? null : _signInWithGoogle,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        disabledBackgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF1A1A1A),
                        disabledForegroundColor: const Color(0xFF1A1A1A),
                        elevation: _loading ? 0 : 4,
                        shadowColor: const Color(0x26E94560),
                        surfaceTintColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 20,
                        ),
                        minimumSize: const Size.fromHeight(56),
                        animationDuration: const Duration(milliseconds: 160),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: AnimatedSwitcher(
                        duration: _ctaAnimDuration,
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        child: _loading
                            ? const SizedBox(
                                key: ValueKey('loading'),
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFFE94560),
                                ),
                              )
                            : _ctaState == _AuthCtaState.success
                            ? const Row(
                                key: ValueKey('success'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.check_circle,
                                    size: 18,
                                    color: Color(0xFF1C9B5A),
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'УСПЕШНО',
                                    style: TextStyle(
                                      fontFamily: _kHeadlineFamily,
                                      fontFamilyFallback: _kHeadlineFallback,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ],
                              )
                            : _ctaState == _AuthCtaState.error
                            ? const Row(
                                key: ValueKey('error'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.error_outline,
                                    size: 18,
                                    color: Color(0xFFE94560),
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'ПОВТОРИТЬ ВХОД',
                                    style: TextStyle(
                                      fontFamily: _kHeadlineFamily,
                                      fontFamilyFallback: _kHeadlineFallback,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                key: const ValueKey('idle'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SvgPicture.asset(
                                    'assets/icons/google.svg',
                                    width: 22,
                                    height: 22,
                                  ),
                                  const SizedBox(width: 14),
                                  const Text(
                                    'Продолжить с GOOGLE',
                                    style: TextStyle(
                                      fontFamily: 'Roboto Condensed',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                RichText(
                  textAlign: TextAlign.center,
                  text: const TextSpan(
                    style: TextStyle(
                      color: Color(0x66FFFFFF),
                      fontSize: 11,
                      height: 1.7,
                    ),
                    children: [
                      TextSpan(text: 'Входя в систему, вы соглашаетесь с\n'),
                      TextSpan(
                        text: 'Условиями использования',
                        style: TextStyle(color: Color(0x99E94560)),
                      ),
                      TextSpan(text: ' и '),
                      TextSpan(
                        text: 'Политикой конфиденциальности',
                        style: TextStyle(color: Color(0x99E94560)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _AuthCtaState { idle, loading, success, error }

class VerificationGate extends StatefulWidget {
  const VerificationGate({super.key});

  @override
  State<VerificationGate> createState() => _VerificationGateState();
}

class _VerificationGateState extends State<VerificationGate> {
  bool _loading = true;
  bool _isVerified = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        setState(() {
          _loading = false;
          _isVerified = false;
        });
        return;
      }

      final response = await Supabase.instance.client
          .from('users')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle()
          .timeout(_kAuthNetworkTimeout);

      // Ensure профиль существует для дальнейшей работы с никнеймом/статистикой
      await Supabase.instance.client
          .from('profiles')
          .upsert({
            'id': user.id,
            'last_seen': DateTime.now().toIso8601String(),
          })
          .timeout(_kAuthNetworkTimeout);

      if (!mounted) return;
      setState(() {
        _loading = false;
        final status = (response?['status']?.toString() ?? '').toUpperCase();
        _isVerified = status == 'VERIFIED';
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _isVerified = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _isVerified = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0A0A12),
        body: Center(
          child: SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              backgroundColor: Color(0x1AFFFFFF),
              valueColor: AlwaysStoppedAnimation(Color(0xFFE94560)),
            ),
          ),
        ),
      );
    }
    if (_isVerified) {
      return const MainMenuPage();
    }
    return const VerificationStepperPage();
  }
}

class VerificationStepperPage extends StatefulWidget {
  const VerificationStepperPage({super.key});

  @override
  State<VerificationStepperPage> createState() =>
      _VerificationStepperPageState();
}

enum _VerificationErrorType { codeNotFound, idNotFound, idTaken, screenshotBad }

enum _OcrValidationResult { valid, codeNotFound, idNotFound }

class _VerificationErrorData {
  const _VerificationErrorData({
    required this.icon,
    required this.color,
    required this.title,
    required this.desc,
    required this.tips,
    required this.actionLabel,
  });

  final String icon;
  final Color color;
  final String title;
  final String desc;
  final List<String> tips;
  final String actionLabel;
}

class _VerificationStepperPageState extends State<VerificationStepperPage>
    with WidgetsBindingObserver {
  static const _timerSeconds = 90;
  final _nickController = TextEditingController();
  final _playerIdController = TextEditingController();
  final _imagePicker = ImagePicker();
  final _deviceInfo = DeviceInfoPlugin();
  final AudioPlayer _successAudioPlayer = AudioPlayer();

  int _step = 1;
  bool _animateStep = false;
  bool _stepOneLoading = false;
  String? _generatedCode;
  String? _uploadingError;
  String _mlStatus = '';
  double _progress = 0;
  bool _timerActive = false;
  bool _timerExpired = false;
  int _secondsLeft = _timerSeconds;
  DateTime? _codeExpiresAt;
  Timer? _timer;
  Timer? _progressTimer;
  XFile? _screenshot;
  _VerificationErrorType? _activeError;
  bool _canProceedCached = false;
  bool _copiedCode = false;

  bool get _canProceed =>
      _nickController.text.trim().length >= 2 &&
      _playerIdController.text.trim().length >= 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _canProceedCached = _canProceed;
    _triggerStepAnimation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nickController.dispose();
    _playerIdController.dispose();
    _timer?.cancel();
    _progressTimer?.cancel();
    _successAudioPlayer.dispose();
    super.dispose();
  }

  Future<void> _playSuccessEffects() async {
    try {
      await _successAudioPlayer.stop();
      await _successAudioPlayer.play(
        AssetSource('sounds/u_3bsnvt0dsu-successed-295058.mp3'),
        volume: 1.0,
      );
    } catch (_) {
      // ignore audio failures
    }


  }

  void _triggerStepAnimation() {
    setState(() {
      _animateStep = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _animateStep = true;
      });
    });
  }

  void _handleNickChanged(String value) {
    final nextCanProceed = _canProceed;
    if (nextCanProceed != _canProceedCached) {
      setState(() {});
      _canProceedCached = nextCanProceed;
    }
  }

  void _handlePlayerIdChanged(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits != value) {
      _playerIdController.text = digits;
      _playerIdController.selection = TextSelection.collapsed(
        offset: digits.length,
      );
    }
    final nextCanProceed = _canProceed;
    if (nextCanProceed != _canProceedCached) {
      setState(() {});
      _canProceedCached = nextCanProceed;
    }
  }

  String _randomBlock(Random random, int length) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }

  void _generateCode() {
    final random = Random();
    final code = 'S2-${_randomBlock(random, 4)}-${_randomBlock(random, 4)}';
    final expiresAt = DateTime.now().add(const Duration(seconds: _timerSeconds));
    setState(() {
      _generatedCode = code;
      _secondsLeft = _timerSeconds;
      _timerExpired = false;
      _timerActive = true;
      _codeExpiresAt = expiresAt;
    });
    _timer?.cancel();
    _startCodeTicker();
  }

  void _expireCode() {
    _timer?.cancel();
    if (!mounted) return;
    setState(() {
      _secondsLeft = 0;
      _timerActive = false;
      _timerExpired = true;
      _generatedCode = null;
      _screenshot = null;
      _codeExpiresAt = null;
    });
  }

  void _syncCodeTimerFromNow() {
    final expiresAt = _codeExpiresAt;
    if (expiresAt == null || _generatedCode == null) return;
    final left = expiresAt.difference(DateTime.now()).inSeconds;
    if (left <= 0) {
      _expireCode();
      return;
    }
    setState(() {
      _secondsLeft = left;
      _timerActive = true;
      _timerExpired = false;
    });
  }

  void _startCodeTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _syncCodeTimerFromNow();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncCodeTimerFromNow();
    }
  }

  Future<void> _pickScreenshot() async {
    final file = await _imagePicker.pickImage(source: ImageSource.gallery);
    if (file == null) {
      return;
    }
    setState(() {
      _screenshot = file;
      _uploadingError = null;
    });
  }

  Future<String> _runOcrOnDevice(XFile file) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(file.path);
      final recognizedText = await recognizer.processImage(inputImage);

      final buffer = StringBuffer();
      for (final block in recognizedText.blocks) {
        for (final line in block.lines) {
          final value = line.text.trim();
          if (value.isNotEmpty) {
            buffer.writeln(value);
          }
        }
      }

      final text = buffer.toString().trim();
      if (text.isEmpty) {
        throw Exception('Не удалось распознать текст на скриншоте профиля');
      }
      return text;
    } finally {
      await recognizer.close();
    }
  }

  Future<String> _buildDeviceHash() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidInfo = await _deviceInfo.androidInfo;
        final raw =
            '${androidInfo.id}|${androidInfo.fingerprint}|${androidInfo.model}|${androidInfo.brand}';
        return sha256.convert(utf8.encode(raw)).toString();
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosInfo = await _deviceInfo.iosInfo;
        final raw =
            '${iosInfo.identifierForVendor}|${iosInfo.model}|${iosInfo.systemVersion}';
        return sha256.convert(utf8.encode(raw)).toString();
      }
    } catch (_) {
      // ignore and fallback
    }
    return sha256
        .convert(utf8.encode(DateTime.now().toIso8601String()))
        .toString();
  }

  _OcrValidationResult _validateOcr(String ocrText) {
    final playerId = _playerIdController.text.trim();
    final code = _generatedCode ?? '';

    final normalized = ocrText.toLowerCase();
    final cleanedText = normalized.replaceAll(RegExp(r'\s+'), '');
    final cleanedPlayerId = playerId.replaceAll(RegExp(r'\s+'), '');
    final cleanedCode = code.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    final codePattern = RegExp(
      r's2[-\s]?[a-z0-9]{4}[-\s]?[a-z0-9]{4}',
      caseSensitive: false,
    );
    final codeMatches = codePattern
        .allMatches(normalized)
        .map((m) => m.group(0) ?? '')
        .toList();
    final normalizedMatches = codeMatches
        .map(
          (match) => match.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''),
        )
        .toList();

    final codeFound =
        normalizedMatches.contains(cleanedCode) ||
        cleanedText.contains(cleanedCode);
    final playerIdFound = cleanedText.contains(cleanedPlayerId);

    if (!codeFound) {
      return _OcrValidationResult.codeNotFound;
    }
    if (!playerIdFound) {
      return _OcrValidationResult.idNotFound;
    }
    return _OcrValidationResult.valid;
  }

  _VerificationErrorData _errorData(_VerificationErrorType type) {
    switch (type) {
      case _VerificationErrorType.codeNotFound:
        return const _VerificationErrorData(
          icon: '🔍',
          color: Color(0xFFFF9800),
          title: 'Код не обнаружен',
          desc: 'Код верификации не найден на скриншоте. Убедись, что:',
          tips: [
            'Никнейм полностью изменён на код (без лишних символов)',
            'Скриншот сделан со страницы профиля',
            'Изображение достаточно чёткое и не обрезано',
          ],
          actionLabel: 'Повторить',
        );
      case _VerificationErrorType.idNotFound:
        return const _VerificationErrorData(
          icon: '🆔',
          color: Color(0xFF8B5CF6),
          title: 'Player ID не найден',
          desc: 'На скриншоте не удалось найти указанный Player ID.',
          tips: [
            'Проверь, что в поле введён верный Player ID',
            'Убедись, что ID виден на скриншоте профиля целиком',
            'Загрузи более чёткий скриншот без обрезки',
          ],
          actionLabel: 'Загрузить снова',
        );
      case _VerificationErrorType.idTaken:
        return const _VerificationErrorData(
          icon: '🔒',
          color: Color(0xFFE94560),
          title: 'Player ID уже занят',
          desc: 'Этот Player ID уже привязан к другому аккаунту платформы.',
          tips: [
            'Каждый игровой аккаунт привязывается только 1 раз',
            'Если это твой аккаунт — обратись в поддержку',
            'Убедись, что вводишь свой ID, а не чужой',
          ],
          actionLabel: 'Повторить',
        );
      case _VerificationErrorType.screenshotBad:
        return const _VerificationErrorData(
          icon: '🖼️',
          color: Color(0xFF8B5CF6),
          title: 'Некорректный скриншот',
          desc: 'Не удалось корректно распознать скриншот профиля.',
          tips: [
            'Нужен скриншот именно страницы профиля',
            'Изображение должно быть чётким и не обрезанным',
            'Используй PNG/JPG нормального качества',
          ],
          actionLabel: 'Загрузить снова',
        );
    }
  }

  void _showErrorPopup(_VerificationErrorType type) {
    _progressTimer?.cancel();
    setState(() {
      _activeError = type;
      _step = 5;
      _mlStatus = 'Ошибка верификации';
      _progress = min(_progress, 100);
    });
  }

  void _dismissErrorPopup() {
    final errorType = _activeError;
    final nextStep = errorType == _VerificationErrorType.idTaken ? 1 : 2;
    final shouldRegenerateCode =
        errorType == _VerificationErrorType.codeNotFound ||
        errorType == _VerificationErrorType.idNotFound;
    setState(() {
      if (shouldRegenerateCode) {
        _timer?.cancel();
        _generatedCode = null;
        _timerActive = false;
        _timerExpired = false;
        _secondsLeft = _timerSeconds;
        _screenshot = null;
      }
      _activeError = null;
      _uploadingError = null;
      _step = nextStep;
    });
    _triggerStepAnimation();
  }

  Widget _buildErrorStep() {
    final error = _errorData(_activeError!);
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
      tween: Tween(begin: 0, end: 1),
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 14),
            child: child,
          ),
        );
      },
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            decoration: BoxDecoration(
              color: error.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: error.color.withValues(alpha: 0.22)),
            ),
            child: Column(
              children: [
                _PulseIconBadge(icon: error.icon, color: error.color),
                const SizedBox(height: 12),
                Text(
                  error.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: error.color,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    fontFamily: _kHeadlineFamily,
                    fontFamilyFallback: _kHeadlineFallback,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Верификация не прошла',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0x8CFFFFFF), fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(
              color: const Color(0xFF141420),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x0FFFFFFF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Как исправить',
                  style: TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                ...error.tips.asMap().entries.map((entry) {
                  final i = entry.key;
                  final tip = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          margin: const EdgeInsets.only(top: 1),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: error.color.withValues(alpha: 0.15),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: error.color,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tip,
                            style: const TextStyle(
                              color: Color(0x99FFFFFF),
                              fontSize: 12,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _PrimaryButton(
            label: error.actionLabel,
            icon: Icons.refresh,
            onPressed: _dismissErrorPopup,
          ),
        ],
      ),
    );
  }

  bool _isIdTakenError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('23505') ||
        message.contains('duplicate') ||
        message.contains('already exists') ||
        message.contains('unique');
  }

  void _startProgress() {
    _progressTimer?.cancel();
    const stages = [
      'Загрузка изображения...',
      'Подготовка проверки...',
      'Обнаружение текста (OCR)...',
      'Поиск кода верификации...',
      'Сверка с базой данных...',
      'Финальная проверка...',
    ];
    setState(() {
      _progress = 0;
      _mlStatus = stages.first;
    });
    _progressTimer = Timer.periodic(const Duration(milliseconds: 420), (timer) {
      final next = _progress + (Random().nextDouble() * 18 + 4);
      if (next >= 100) {
        timer.cancel();
        setState(() {
          _progress = 100;
          _mlStatus = 'Верификация успешна ✓';
        });
      } else {
        final stageIndex = min(
          (next / 100 * stages.length).floor(),
          stages.length - 1,
        );
        setState(() {
          _progress = next;
          _mlStatus = stages[stageIndex];
        });
      }
    });
  }

  Future<void> _completeProgress({String? doneMessage}) async {
    _progressTimer?.cancel();
    final targetMessage = doneMessage ?? 'Верификация успешна ✓';
    while (mounted && _progress < 100) {
      final next = min(100.0, _progress + 8);
      setState(() {
        _progress = next;
        _mlStatus = targetMessage;
      });
      await Future.delayed(const Duration(milliseconds: 26));
    }
  }

  Future<void> _upsertProfile({required String stId}) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      throw Exception('Пользователь не авторизован');
    }

    await Supabase.instance.client.from('profiles').upsert({
      'id': user.id,
      'st_id': stId,
      'username': _nickController.text.trim(),
      'last_seen': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _submitVerification() async {
    if (_screenshot == null || _generatedCode == null) {
      setState(() {
        _uploadingError = 'Загрузите скриншот и сгенерируйте код.';
      });
      return;
    }

    setState(() {
      _uploadingError = null;
      _step = 3;
    });
    _triggerStepAnimation();
    _startProgress();

    try {
      final ocrText = await _runOcrOnDevice(
        _screenshot!,
      ).timeout(_kAuthNetworkTimeout);
      final validationResult = _validateOcr(ocrText);
      if (validationResult != _OcrValidationResult.valid) {
        if (validationResult == _OcrValidationResult.idNotFound) {
          _showErrorPopup(_VerificationErrorType.idNotFound);
        } else {
          _showErrorPopup(_VerificationErrorType.codeNotFound);
        }
        return;
      }

      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        throw Exception('Пользователь не авторизован');
      }

      final existing = await Supabase.instance.client
          .from('users')
          .select('user_id')
          .eq('so2_id', _playerIdController.text.trim())
          .limit(1)
          .maybeSingle()
          .timeout(_kAuthNetworkTimeout);
      if (existing != null && existing['user_id'] != user.id) {
        _showErrorPopup(_VerificationErrorType.idTaken);
        return;
      }

      final deviceHash = await _buildDeviceHash().timeout(_kAuthNetworkTimeout);
      await Supabase.instance.client
          .from('users')
          .upsert({
            'user_id': user.id,
            'so2_id': _playerIdController.text.trim(),
            'device_hash': deviceHash,
            'status': 'VERIFIED',
          })
          .timeout(_kAuthNetworkTimeout);

      await _upsertProfile(
        stId: _playerIdController.text.trim(),
      ).timeout(_kAuthNetworkTimeout);

      await _completeProgress(doneMessage: 'Верификация успешна ✓');

      if (mounted) {
        setState(() {
          _step = 4;
        });
        _triggerStepAnimation();
        unawaited(_playSuccessEffects());
      }
    } on TimeoutException {
      setState(() {
        _uploadingError =
            'Слишком долгий ответ сервера. Проверь интернет и повтори попытку.';
        _step = 2;
      });
      _triggerStepAnimation();
    } catch (error) {
      if (_isIdTakenError(error)) {
        _showErrorPopup(_VerificationErrorType.idTaken);
        return;
      }
      if (error.toString().toLowerCase().contains('распознать текст')) {
        _showErrorPopup(_VerificationErrorType.screenshotBad);
        return;
      }
      setState(() {
        _uploadingError = 'Ошибка проверки: $error';
        _step = 2;
      });
      _triggerStepAnimation();
    }
  }

  String _fmtTime(int seconds) {
    final minutes = (seconds / 60).floor().toString().padLeft(2, '0');
    final sec = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$sec';
  }

  Color get _timerColor {
    if (_secondsLeft > 30) {
      return const Color(0xFF4CAF50);
    }
    if (_secondsLeft > 10) {
      return const Color(0xFFFFD700);
    }
    return const Color(0xFFE94560);
  }

  Future<void> _signOut() async {
    await _clearAuthSession(disconnectGoogle: true);
  }

  @override
  Widget build(BuildContext context) {
    final isStep3Error = _step == 5 && _activeError != null;
    final link23Progress = isStep3Error
        ? 1.0
        : _step > 3
        ? 1.0
        : _step == 3
        ? (_progress / 100).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: const Color(0xFF0A0A12),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 52, 24, 16),
                child: Row(
                  children: [
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFF141420),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0x0FFFFFFF)),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _signOut,
                            child: const Center(
                              child: Icon(
                                Icons.arrow_back,
                                size: 16,
                                color: Color(0x59FFFFFF),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ПРИВЯЗКА АККАУНТА',
                          style: const TextStyle(
                            fontFamily: _kHeadlineFamily,
                            fontFamilyFallback: _kHeadlineFallback,
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          'Standoff 2 верификация',
                          style: TextStyle(
                            color: const Color(0x66FFFFFF),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    _StepIndicator(
                      step: 1,
                      isActive: _step == 1,
                      isComplete: _step > 1,
                    ),
                    Expanded(
                      child: Container(
                        height: 1,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        color: _step > 1
                            ? const Color(0xFFE94560)
                            : const Color(0x1AFFFFFF),
                      ),
                    ),
                    _StepIndicator(
                      step: 2,
                      isActive: _step == 2,
                      isComplete: _step > 2,
                    ),
                    Expanded(
                      child: Container(
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: const Color(0x1AFFFFFF),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: TweenAnimationBuilder<double>(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          tween: Tween<double>(begin: 0, end: link23Progress),
                          builder: (context, value, _) => Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: value,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE94560),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _StepIndicator(
                      step: 3,
                      isActive: _step == 3,
                      isComplete: _step > 3 && !isStep3Error,
                      isError: isStep3Error,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
                        child: Column(
                          children: [
                            if (_step == 1)
                              _StepTransition(
                                active: _animateStep,
                                child: _buildStepOne(showButton: false),
                              ),
                            if (_step == 2)
                              _StepTransition(
                                active: _animateStep,
                                child: _buildStepTwo(showButton: false),
                              ),
                            if (_step == 3)
                              _StepTransition(
                                active: _animateStep,
                                child: _buildStepThree(),
                              ),
                            if (_step == 4)
                              _StepTransition(
                                active: _animateStep,
                                child: _buildStepFour(),
                              ),
                            if (_step == 5 && _activeError != null)
                              _StepTransition(
                                active: _animateStep,
                                child: _buildErrorStep(),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (_step == 1)
                      _BottomAction(
                        child: _PrimaryButton(
                          label: 'Продолжить',
                          icon: Icons.arrow_forward,
                          enabled: _canProceed,
                          onPressed: () async {
                            if (!_canProceed || _stepOneLoading) return;
                            setState(() {
                              _stepOneLoading = true;
                            });
                            await Future.delayed(
                              const Duration(milliseconds: 420),
                            );
                            if (!mounted) return;
                            setState(() {
                              _stepOneLoading = false;
                              _step = 2;
                            });
                            _triggerStepAnimation();
                          },
                        ),
                      ),
                    if (_step == 2)
                      _BottomAction(
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: _pickScreenshot,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _screenshot == null
                                        ? const Color(0xFF12121F)
                                        : const Color(0x1434C77B),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: _screenshot == null
                                          ? const Color(0x3AFFFFFF)
                                          : const Color(0x8834C77B),
                                      style: BorderStyle.solid,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: _screenshot == null
                                              ? const Color(0x1AFFFFFF)
                                              : const Color(0x2634C77B),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          _screenshot == null
                                              ? Icons.upload_rounded
                                              : Icons.check,
                                          size: 18,
                                          color: _screenshot == null
                                              ? const Color(0xCCFFFFFF)
                                              : const Color(0xFF34C77B),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _screenshot == null
                                                  ? 'Загрузить скриншот'
                                                  : 'Скриншот загружен',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: _screenshot == null
                                                    ? const Color(0xCCFFFFFF)
                                                    : const Color(0xFF34C77B),
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              _screenshot == null
                                                  ? '··· PNG/JPG · итоговый экран профиля ···'
                                                  : 'Нажми, чтобы заменить файл',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                color: Color(0x66FFFFFF),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: _PrimaryButton(
                                label: 'Проверить',
                                icon: Icons.search,
                                enabled:
                                    _generatedCode != null &&
                                    _screenshot != null,
                                onPressed: _submitVerification,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_step == 4)
                      _BottomAction(
                        child: _PrimaryButton(
                          label: 'На главную',
                          icon: Icons.arrow_forward,
                          onPressed: () {
                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute(
                                builder: (_) => const MainMenuPage(),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),

        ],
      ),
    );
  }

  Widget _buildStepOne({required bool showButton}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Данные аккаунта',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            fontFamily: _kHeadlineFamily,
            fontFamilyFallback: _kHeadlineFallback,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Укажи никнейм и ID точно как в игре',
          style: TextStyle(color: Color(0x66FFFFFF), fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 20),
        _InputField(
          label: 'Никнейм в игре',
          controller: _nickController,
          hintText: 'Nickname',
          onChanged: _handleNickChanged,
        ),
        const SizedBox(height: 12),
        _InputField(
          label: 'Player ID',
          controller: _playerIdController,
          hintText: 'Например: 78212227',
          keyboardType: TextInputType.number,
          onChanged: _handlePlayerIdChanged,
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0x14E94560),
            border: Border.all(color: const Color(0x40E94560)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 9,
                    backgroundColor: Color(0xFFE94560),
                    child: Text(
                      '!',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'ВАЖНО',
                    style: TextStyle(
                      color: Color(0xFFE94560),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 6),
              Text(
                'Каждый Player ID можно привязать только к одному аккаунту платформы. Повторная привязка невозможна.',
                style: TextStyle(
                  color: Color(0x8CFFFFFF),
                  fontSize: 12,
                  height: 1.7,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (showButton)
          _PrimaryButton(
            label: 'Продолжить',
            enabled: _canProceed,
            onPressed: () {
              if (_canProceed) {
                setState(() {
                  _step = 2;
                });
                _triggerStepAnimation();
              }
            },
          ),
      ],
    );
  }

  Widget _buildStepTwo({required bool showButton}) {
    final timerPct = _secondsLeft / _timerSeconds;
    final hasCode = _generatedCode != null;
    final hasScreenshot = _screenshot != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Верификация профиля',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            fontFamily: _kHeadlineFamily,
            fontFamilyFallback: _kHeadlineFallback,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Сгенерируй код, смени никнейм и загрузи скриншот',
          style: TextStyle(color: Color(0x66FFFFFF), fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 14),
        if (_timerExpired)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0x14E94560),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x4DE94560)),
            ),
            child: const Row(
              children: [
                Text('⏰', style: TextStyle(fontSize: 18)),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Время вышло!',
                        style: TextStyle(
                          color: Color(0xFFE94560),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontFamily: _kHeadlineFamily,
                          fontFamilyFallback: _kHeadlineFallback,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Сгенерируй новый код и снова смени никнейм',
                        style: TextStyle(
                          color: Color(0x73FFFFFF),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF120810), Color(0xFF0E0C18)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: hasCode
                  ? const Color(0x66E94560)
                  : const Color(0x14FFFFFF),
            ),
            boxShadow: hasCode
                ? const [
                    BoxShadow(
                      color: Color(0x1FE94560),
                      blurRadius: 22,
                      offset: Offset(0, 10),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'КОД ВЕРИФИКАЦИИ',
                style: TextStyle(
                  color: Color(0x59FFFFFF),
                  fontSize: 9,
                  letterSpacing: 3,
                  fontFamily: _kHeadlineFamily,
                  fontFamilyFallback: _kHeadlineFallback,
                ),
              ),
              const SizedBox(height: 12),
              if (_generatedCode == null && !_timerExpired)
                _PrimaryButton(
                  label: 'Сгенерировать код',
                  icon: Icons.refresh,
                  onPressed: _generateCode,
                )
              else if (_timerExpired)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _generateCode,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text(
                      'Новый код',
                      style: TextStyle(
                        fontFamily: _kHeadlineFamily,
                        fontFamilyFallback: _kHeadlineFallback,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFE94560),
                      side: const BorderSide(color: Color(0x4DE94560)),
                      backgroundColor: const Color(0x14E94560),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                )
              else
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: Row(
                    key: ValueKey(_generatedCode),
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                            style: TextStyle(
                              color: _timerColor,
                              fontSize: 27,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 4.2,
                              fontFamily: 'monospace',
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _generatedCode ?? '',
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 46,
                            height: 46,
                            child: CircularProgressIndicator(
                              value: timerPct,
                              strokeWidth: 3,
                              backgroundColor: const Color(0x14FFFFFF),
                              valueColor: AlwaysStoppedAnimation(_timerColor),
                            ),
                          ),
                          Text(
                            _fmtTime(_secondsLeft),
                            style: TextStyle(
                              color: _timerColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (_generatedCode != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: _generatedCode!),
                    );
                    if (!mounted) return;
                    setState(() {
                      _copiedCode = true;
                    });
                    await Future.delayed(const Duration(seconds: 2));
                    if (!mounted) return;
                    setState(() {
                      _copiedCode = false;
                    });
                  },
                  icon: Icon(
                    _copiedCode ? Icons.check : Icons.copy,
                    size: 14,
                    color: _copiedCode
                        ? const Color(0xFF34C77B)
                        : const Color(0x99FFFFFF),
                  ),
                  label: Text(
                    _copiedCode ? 'СКОПИРОВАНО!' : 'СКОПИРОВАТЬ',
                    style: TextStyle(
                      color: _copiedCode
                          ? const Color(0xFF34C77B)
                          : const Color(0x99FFFFFF),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      fontFamily: _kHeadlineFamily,
                      fontFamilyFallback: _kHeadlineFallback,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: _copiedCode
                          ? const Color(0x6634C77B)
                          : const Color(0x33FFFFFF),
                    ),
                    foregroundColor: const Color(0x99FFFFFF),
                    backgroundColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _StepItem(
          number: '1',
          text: 'Открой Standoff 2 на телефоне',
          icon: Icons.sports_esports,
          done: true,
          showConnector: true,
        ),
        _StepItem(
          number: '2',
          text: 'Измени никнейм на скопированный код верификации',
          icon: Icons.edit_outlined,
          done: hasCode,
          showConnector: true,
        ),
        _StepItem(
          number: '3',
          text: 'Сделай скриншот страницы своего профиля',
          icon: Icons.photo_camera_outlined,
          done: hasScreenshot,
          showConnector: true,
        ),
        _StepItem(
          number: '4',
          text: 'Загрузи скриншот ниже для проверки',
          icon: Icons.upload_file,
          done: hasScreenshot,
        ),
        if (hasScreenshot) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 140,
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0x1FFFFFFF)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Image.file(
                File(_screenshot!.path),
                fit: BoxFit.cover,
              ),
            ),
          ),
        ],
        if (_uploadingError != null) ...[
          const SizedBox(height: 12),
          Text(
            _uploadingError!,
            style: const TextStyle(color: Color(0xFFE94560), fontSize: 12),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildStepThree() {
    return Column(
      children: [
        const SizedBox(height: 20),
        Stack(
          alignment: Alignment.center,
          children: [
            _PingCircle(
              size: 90,
              delay: Duration.zero,
              color: const Color(0x14E94560),
            ),
            _PingCircle(
              size: 74,
              delay: const Duration(milliseconds: 400),
              color: const Color(0x26E94560),
            ),
            Container(
              width: 58,
              height: 58,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x80E94560),
                    blurRadius: 24,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(Icons.document_scanner, color: Colors.white),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const Text(
          'Анализируем скриншот',
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _mlStatus,
          style: const TextStyle(
            color: Color(0xFFE94560),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 20),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: _progress / 100,
            minHeight: 6,
            backgroundColor: const Color(0xFF111111),
            valueColor: const AlwaysStoppedAnimation(Color(0xFFE94560)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${_progress.toStringAsFixed(0)}%',
          style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 12),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF111111),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x0DFFFFFF)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Параметры проверки',
                style: TextStyle(
                  color: Color(0x59FFFFFF),
                  fontSize: 11,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              _InfoRow(
                label: 'Скриншот',
                value:
                    _screenshot?.name.substring(
                      0,
                      min(20, _screenshot?.name.length ?? 0),
                    ) ??
                    '-',
              ),
              _InfoRow(label: 'Код', value: _generatedCode ?? '-'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStepFour() {
    return Column(
      children: [
        const SizedBox(height: 16),
        AnimatedScale(
          scale: _animateStep ? 1 : 0.4,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutBack,
          child: AnimatedOpacity(
            opacity: _animateStep ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF4CAF50), Color(0xFF2E7D32)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x664CAF50),
                    blurRadius: 40,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 36),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Аккаунт привязан!',
          style: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Standoff 2 аккаунт ${_nickController.text} успешно верифицирован',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0x80FFFFFF),
            fontSize: 14,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF111111),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              _InfoRow(label: 'Никнейм', value: _nickController.text),
              _InfoRow(label: 'Player ID', value: _playerIdController.text),
              _InfoRow(label: 'Статус', value: 'Верифицирован ✓'),
            ],
          ),
        ),
      ],
    );
  }
}

class MainMenuPage extends StatefulWidget {
  const MainMenuPage({super.key});

  @override
  State<MainMenuPage> createState() => _MainMenuPageState();
}

class _MainMenuPageState extends State<MainMenuPage>
    with WidgetsBindingObserver {
  _MainTab _tab = _MainTab.home;
  _MatchPhase _matchPhase = _MatchPhase.lobby;
  String _homeFeedTab = 'news';
  String _friendsTab = 'all';
  String _profileTab = 'stats';
  String _lobbyMode = '5v5';
  bool _myReady = false;
  bool _searching = false;
  int? _countdown;
  Timer? _countdownTimer;
  Timer? _presenceHeartbeatTimer;
  bool _presenceHeartbeatInFlight = false;
  String? _activeSearchRequestId;
  bool _uploadingResult = false;
  String? _resultImportError;
  bool _ocrLoading = false;
  String? _ocrError;
  MatchOcrResult? _ocrPreviewResult;
  _Region _selectedRegion = _regions.firstWhere((r) => r.id == 'kz');
  bool _regionOpen = false;
  _MapOption? _pickedMap;
  bool _isCaptain = true;
  String _myTeam = 'ct';
  String _lobbyLink = '';
  bool _lobbyLinkSubmitted = false;
  String? _opponentLobbyLink;
  bool _acceptConfirmed = false;
  int _acceptTimer = 20;
  Timer? _acceptTimerHandle;
  late List<bool?> _acceptStatus;
  int _vetoTimer = 25;
  Timer? _vetoTimerHandle;
  List<String> _remainingMaps = _maps.map((m) => m.id).toList();
  List<_MatchBan> _bans = [];
  int _banStep = 0;
  String? _animBan;
  final _matchImagePicker = ImagePicker();
  String _profileUsername = 'xXProGamerXx';
  int _totalMatches = 0;
  double _kdRatio = 0;
  double _adr = 0;
  double _winrate = 0;
  double _profileTotalRating = 0;
  double _totalRating = 999;
  List<_MatchHistory> _matchHistory = [];
  bool _matchHistoryLoading = false;
  String? _matchHistoryError;
  String? _ocrPreviewJson;
  String? _ocrCompactJson;

  final TextEditingController _friendsSearchController =
      TextEditingController();
  final TextEditingController _addFriendByIdController =
      TextEditingController();

  List<_Friend> _friends = [];
  List<_IncomingFriendRequest> _incomingFriendRequests = [];
  bool _friendsLoading = false;

  final List<_LobbyPlayer> _lobbyPlayers = [
    _LobbyPlayer(
      name: 'xXProGamerXx',
      elo: 1247,
      avatar: 'X',
      isMe: true,
      ready: false,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadProfileUsername();
    _loadMatchHistory();
    _loadFriendsData();
    _startPresenceHeartbeat();
    _resetAcceptPhase();
  }

  void _startPresenceHeartbeat() {
    _presenceHeartbeatTimer?.cancel();
    _syncMyPresenceHeartbeat(refreshFriends: false);
    _presenceHeartbeatTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => _syncMyPresenceHeartbeat(),
    );
  }

  Future<void> _syncMyPresenceHeartbeat({bool refreshFriends = true}) async {
    if (_presenceHeartbeatInFlight) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    _presenceHeartbeatInFlight = true;
    try {
      await Supabase.instance.client.from('profiles').upsert({
        'id': user.id,
        'last_seen': DateTime.now().toUtc().toIso8601String(),
      });
      if (refreshFriends) {
        await _loadFriendsData();
      }
    } catch (_) {
      // keep UI responsive on network hiccups
    } finally {
      _presenceHeartbeatInFlight = false;
    }
  }

  Future<void> _loadFriendsData() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    if (mounted) setState(() => _friendsLoading = true);
    try {
      final friendsRes = await Supabase.instance.client.rpc('list_my_friends');
      final incomingRes =
          await Supabase.instance.client.rpc('list_incoming_friend_requests');

      final friendsRows = (friendsRes as List<dynamic>? ?? const []);
      final incomingRows = (incomingRes as List<dynamic>? ?? const []);

      final friends = friendsRows.map((row) {
        final data = row as Map<String, dynamic>;
        final username = ((data['username'] as String?) ?? 'Игрок').trim();
        return _Friend(
          id: (data['friend_id'] as String? ?? '').trim(),
          name: username.isEmpty ? 'Игрок' : username,
          elo: (data['elo'] as num?)?.toInt() ?? 999,
          rank: _rankForElo((data['elo'] as num?)?.toInt() ?? 999).name,
          status: switch ((data['presence_status'] as String? ?? '').trim()) {
            'online' => 'online',
            'ingame' => 'ingame',
            _ => 'offline',
          },
          avatar: ((data['avatar'] as String?) ??
                  (username.isEmpty ? '?' : username.characters.first))
              .toUpperCase(),
        );
      }).where((f) => f.id.isNotEmpty).toList();

      final incoming = incomingRows.map((row) {
        final data = row as Map<String, dynamic>;
        final username = ((data['sender_username'] as String?) ?? 'Игрок').trim();
        return _IncomingFriendRequest(
          requestId: (data['request_id'] as String? ?? '').trim(),
          senderId: (data['sender_id'] as String? ?? '').trim(),
          name: username.isEmpty ? 'Игрок' : username,
          avatar: ((data['sender_avatar'] as String?) ??
                  (username.isEmpty ? '?' : username.characters.first))
              .toUpperCase(),
          elo: (data['sender_elo'] as num?)?.toInt() ?? 999,
        );
      }).where((r) => r.requestId.isNotEmpty).toList();

      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incomingFriendRequests = incoming;
      });
    } catch (_) {
      // keep previous state
    } finally {
      if (mounted) setState(() => _friendsLoading = false);
    }
  }

  Future<void> _sendFriendRequestByPlayerId() async {
    final playerId = _addFriendByIdController.text.trim();
    if (playerId.isEmpty) return;
    try {
      await Supabase.instance.client
          .rpc('send_friend_request', params: {'p_player_id': playerId});
      _addFriendByIdController.clear();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Заявка отправлена')));
      await _loadFriendsData();
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _respondFriendRequest(String requestId, bool accept) async {
    try {
      await Supabase.instance.client.rpc('respond_friend_request', params: {
        'p_request_id': requestId,
        'p_action': accept ? 'accepted' : 'rejected',
      });
      await _loadFriendsData();
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  void _openAddFriendSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF10101A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Добавить друга по ШВ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addFriendByIdController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Введите ШВ (Player ID)',
                    hintStyle: const TextStyle(color: Color(0x66FFFFFF)),
                    filled: true,
                    fillColor: const Color(0xFF171727),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0x1FFFFFFF)),
                    ),
                    suffixIcon: IconButton(
                      onPressed: () async {
                        await _sendFriendRequestByPlayerId();
                        if (mounted) Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.send, color: Color(0xFFE94560)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _loadProfileUsername() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        Future.delayed(const Duration(milliseconds: 600), () {
          if (mounted) {
            _loadProfileUsername();
          }
        });
        return;
      }

      Map<String, dynamic>? profileData;
      try {
        profileData = await Supabase.instance.client
            .from('profiles')
            .select('username,total_matches_played,kd_ratio,adr,winrate,total_rating')
            .eq('id', user.id)
            .maybeSingle();
      } catch (_) {
        profileData = null;
      }

      Map<String, dynamic>? userData;
      var userRating = 999.0;
      try {
        userData = await Supabase.instance.client
            .from('users')
            .select('elo_rating')
            .eq('user_id', user.id)
            .maybeSingle();

        final fetchedRating = (userData?['elo_rating'] as num?)?.toDouble();
        if (fetchedRating == null || fetchedRating <= 0) {
          await Supabase.instance.client
              .from('users')
              .upsert({'user_id': user.id, 'elo_rating': 800});
          userData = await Supabase.instance.client
              .from('users')
              .select('elo_rating')
              .eq('user_id', user.id)
              .maybeSingle();
          userRating = (userData?['elo_rating'] as num?)?.toDouble() ?? 800;
        } else {
          userRating = fetchedRating;
        }
      } catch (_) {
        userData = null;
      }

      if (!mounted) return;

      final username = (profileData?['username'] as String?)?.trim();
      double readDouble(dynamic value, {double fallback = 0}) {
        if (value is num) return value.toDouble();
        if (value is String) {
          final parsed = double.tryParse(value.replaceAll(',', '.'));
          if (parsed != null) return parsed;
        }
        return fallback;
      }

      final metadata = user.userMetadata;
      String? metadataUsername;
      if (metadata != null) {
        for (final key in const ['username', 'nickname', 'name', 'full_name']) {
          final value = metadata[key];
          if (value is String && value.trim().isNotEmpty) {
            metadataUsername = value.trim();
            break;
          }
        }
      }

      final resolvedUsername =
          (username != null && username.isNotEmpty)
              ? username
              : ((metadataUsername != null && metadataUsername.isNotEmpty)
                    ? metadataUsername
                    : null);

      if (profileData == null && userData == null && resolvedUsername == null) {
        return;
      }

      final totalMatches =
          readDouble(profileData?['total_matches_played']).toInt();
      final kdRatio = readDouble(profileData?['kd_ratio']);
      final adr = readDouble(profileData?['adr']);
      final winrate = readDouble(profileData?['winrate']);
      final profileTotalRating = readDouble(profileData?['total_rating']);
      final double totalRating = userRating > 0 ? userRating : 999.0;

      setState(() {
        if (resolvedUsername != null && resolvedUsername.isNotEmpty) {
          _profileUsername = resolvedUsername;
        }
        _totalMatches = totalMatches;
        _kdRatio = kdRatio;
        _adr = adr;
        _winrate = winrate;
        _profileTotalRating = profileTotalRating;
        _totalRating = totalRating;

        if (_lobbyPlayers.isNotEmpty && _lobbyPlayers.first.isMe) {
          _lobbyPlayers[0] = _LobbyPlayer(
            name: _profileUsername,
            elo: _lobbyPlayers[0].elo,
            avatar: _lobbyPlayers[0].avatar,
            isMe: _lobbyPlayers[0].isMe,
            ready: _lobbyPlayers[0].ready,
          );
        }
      });
    } catch (_) {
      // keep fallback nickname
    }
  }

  Future<void> _loadMatchHistory() async {
    setState(() {
      _matchHistoryLoading = true;
      _matchHistoryError = null;
    });
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        setState(() {
          _matchHistoryLoading = false;
          _matchHistoryError = 'Требуется вход в аккаунт.';
        });
        return;
      }

      final response = await Supabase.instance.client
          .from('match_participants')
          .select(
            'match_id,result,is_mvp,kills,deaths,assists,matches(id,played_at,map,elo_delta,match_teams(side,team_score))',
          )
          .eq('profile_id', user.id)
          .order('played_at', referencedTable: 'matches', ascending: false)
          .limit(200);

      final data = (response as List<dynamic>?) ?? [];
      final historyIds = <String>{};
      for (final row in data) {
        final mapRow = row as Map<String, dynamic>;
        final match = mapRow['matches'] as Map<String, dynamic>?;
        final id = (match?['id'] as String?)?.trim();
        if (id != null && id.isNotEmpty) {
          historyIds.add(id);
        }
      }

      final eloByHistoryId = <String, int>{};
      if (historyIds.isNotEmpty) {
        final mmRows = await Supabase.instance.client
            .from('matchmaking_matches')
            .select('id,history_match_id')
            .inFilter('history_match_id', historyIds.toList());
        final mmData = (mmRows as List<dynamic>? ?? const []);
        final mmByHistory = <String, String>{};
        final historyByMm = <String, String>{};
        for (final row in mmData) {
          final data = row as Map<String, dynamic>;
          final mmId = (data['id'] as String?)?.trim();
          final historyId = (data['history_match_id'] as String?)?.trim();
          if (mmId == null || mmId.isEmpty || historyId == null || historyId.isEmpty) {
            continue;
          }
          mmByHistory[historyId] = mmId;
          historyByMm[mmId] = historyId;
        }

        if (mmByHistory.isNotEmpty) {
          final ratingRows = await Supabase.instance.client
              .from('rating_changes')
              .select('match_id,delta')
              .eq('profile_id', user.id)
              .inFilter('match_id', mmByHistory.values.toList());
          for (final row in (ratingRows as List<dynamic>? ?? const [])) {
            final data = row as Map<String, dynamic>;
            final mmId = (data['match_id'] as String?)?.trim();
            final delta = (data['delta'] as num?)?.toInt();
            if (mmId == null || mmId.isEmpty || delta == null) continue;
            final historyId = historyByMm[mmId] ?? '';
            if (historyId.isNotEmpty) {
              eloByHistoryId[historyId] = delta;
            }
          }
        }
      }

      final items = <MapEntry<DateTime, _MatchHistory>>[];
      debugPrint('[history] user=${user.id} rows=${data.length}');
      var debugLogged = 0;

      for (final row in data) {
        final mapRow = row as Map<String, dynamic>;
        final match = mapRow['matches'] as Map<String, dynamic>?;
        if (match == null) continue;
        final teams = (match['match_teams'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        int ctScore = 0;
        int tScore = 0;
        for (final team in teams) {
          final side = team['side'] as String?;
          final score = (team['team_score'] as num?)?.toInt() ?? 0;
          if (side == 'ct') ctScore = score;
          if (side == 't') tScore = score;
        }

        final playedAt = DateTime.tryParse(match['played_at'] as String? ?? '');
        final result = (mapRow['result'] as String?) ?? 'L';
        if (debugLogged < 15) {
          debugPrint(
            '[history] match=${match['id']} played_at_raw=${match['played_at']} parsed=${playedAt?.toIso8601String()} result=$result',
          );
          debugLogged += 1;
        }
        final color = result == 'W'
            ? const Color(0xFF4CAF50)
            : const Color(0xFFE94560);
        final historyId = ((match['id'] as String?) ?? '').trim();
        final eloDelta = eloByHistoryId[historyId] ?? (match['elo_delta'] as num?)?.toInt() ?? 0;
        final eloText = eloDelta >= 0 ? '+$eloDelta' : '$eloDelta';
        final k = (mapRow['kills'] as num?)?.toInt() ?? 0;
        final d = (mapRow['deaths'] as num?)?.toInt() ?? 0;
        final a = (mapRow['assists'] as num?)?.toInt() ?? 0;

        items.add(
          MapEntry(
            playedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
            _MatchHistory(
            id:
                (match['id'] as String?) ??
                mapRow['match_id']?.toString() ??
                '',
            map: (match['map'] as String?) ?? 'Unknown',
            result: result,
            score: '$ctScore:$tScore',
            myKda: '$k/$d/$a',
            elo: eloText,
            time: playedAt == null ? '-' : _formatRelativeTime(playedAt),
            color: color,
            duration: '-',
            rating: '-',
            mvp: (mapRow['is_mvp'] as bool?) ?? false,
            ),
          ),
        );
      }

      items.sort((a, b) => b.key.compareTo(a.key));
      if (items.isNotEmpty) {
        final top = items.first;
        final bottom = items.last;
        debugPrint(
          '[history] sorted_top=${top.value.id}@${top.key.toIso8601String()} sorted_bottom=${bottom.value.id}@${bottom.key.toIso8601String()}',
        );
      }

      if (!mounted) return;
      setState(() {
        _matchHistory = items.take(10).map((e) => e.value).toList();
        _matchHistoryLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _matchHistoryLoading = false;
        _matchHistoryError = 'Ошибка загрузки матчей';
      });
    }
  }

  Future<void> _pickAndRunMatchOcr() async {
    final file = await _matchImagePicker.pickImage(source: ImageSource.gallery);
    if (file == null) {
      return;
    }

    setState(() {
      _ocrLoading = true;
      _ocrError = null;
      _ocrPreviewResult = null;
      _ocrPreviewJson = null;
      _ocrCompactJson = null;
    });

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final service = MatchOcrService(recognizer: recognizer);
    try {
      final result = await service.parseScreenshot(file.path);
      if (!mounted) return;
      setState(() {
        _ocrPreviewResult = result;
        _ocrPreviewJson = const JsonEncoder.withIndent(
          '  ',
        ).convert(result.toJson());
        _ocrCompactJson = const JsonEncoder.withIndent(
          '  ',
        ).convert(_toCompactOcrJson(result));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _ocrError = error.toString();
      });
    } finally {
      await service.dispose();
      if (mounted) {
        setState(() {
          _ocrLoading = false;
        });
      }
    }
  }

  Future<void> _refreshAll() async {
    await _recalculateProfileStats();
    await _loadProfileUsername();
    await _loadMatchHistory();
    await _loadFriendsData();
    await _syncMyPresenceHeartbeat(refreshFriends: false);
  }

  Map<String, dynamic> _toCompactOcrJson(MatchOcrResult result) {
    Map<String, dynamic> mapPlayer(MatchOcrPlayer p) => {
      'position': p.position,
      'side': p.side.name,
      'nickname': p.nickname,
      'k': p.stats.kills,
      'd': p.stats.deaths,
      'a': p.stats.assists,
    };

    return {
      'match': {
        'score': {
          'left': result.leftTeam.score,
          'right': result.rightTeam.score,
        },
        'teams': {
          'left': {
            'side': result.leftTeam.side.name,
            'players': result.leftTeam.players.map(mapPlayer).toList(),
          },
          'right': {
            'side': result.rightTeam.side.name,
            'players': result.rightTeam.players.map(mapPlayer).toList(),
          },
        },
      },
    };
  }

  String _formatRelativeTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    final mo = local.month.toString().padLeft(2, '0');
    final yy = local.year.toString();
    return '$dd.$mo.$yy • $hh:$mm';
  }

  void _openMatchDetail(String matchId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _MatchDetailSheet(matchId: matchId, loader: _fetchMatchDetail);
      },
    );
  }

  Future<_MatchDetailData> _fetchMatchDetail(String matchId) async {
    final user = Supabase.instance.client.auth.currentUser;
    final response = await Supabase.instance.client
        .from('match_participants')
        .select(
          'profile_id,result,is_mvp,kills,deaths,assists,adr,rating,match_teams(side,team_score),matches(id,played_at,map,duration_seconds,elo_delta,ct_score,t_score),profiles(username)',
        )
        .eq('match_id', matchId)
        .order('rating', ascending: false);

    final rows = (response as List<dynamic>?) ?? [];
    if (rows.isEmpty) {
      throw Exception('Матч не найден');
    }

    final first = rows.first as Map<String, dynamic>;
    final match = first['matches'] as Map<String, dynamic>;
    final playedAt = DateTime.parse(match['played_at'] as String);
    final durationSeconds = (match['duration_seconds'] as num?)?.toInt() ?? 0;
    var eloDelta = (match['elo_delta'] as num?)?.toInt() ?? 0;

    int ctScore = (match['ct_score'] as num?)?.toInt() ?? 0;
    int tScore = (match['t_score'] as num?)?.toInt() ?? 0;
    final rounds = max(ctScore + tScore, 1);
    final ctPlayers = <_MatchParticipant>[];
    final tPlayers = <_MatchParticipant>[];

    for (final row in rows) {
      final data = row as Map<String, dynamic>;
      final team = data['match_teams'] as Map<String, dynamic>?;
      final side = (team?['side'] as String?) ?? 'ct';
      final teamScore = (team?['team_score'] as num?)?.toInt() ?? 0;
      if (side == 'ct') ctScore = teamScore;
      if (side == 't') tScore = teamScore;

      final profile = data['profiles'] as Map<String, dynamic>?;
      final username = (profile?['username'] as String?) ?? 'Player';
      final kills = (data['kills'] as num?)?.toInt() ?? 0;
      final deaths = (data['deaths'] as num?)?.toInt() ?? 0;
      final assists = (data['assists'] as num?)?.toInt() ?? 0;
      final computedAdr = double.parse(((kills * 100) / rounds).toStringAsFixed(1));
      final computedRatingRaw =
          (kills + 0.7 * assists - 0.6 * deaths) / rounds;
      final computedRating =
          double.parse(max(0, computedRatingRaw).toStringAsFixed(2));
      final participant = _MatchParticipant(
        profileId: data['profile_id'] as String? ?? '',
        username: username,
        teamSide: side,
        kills: kills,
        deaths: deaths,
        assists: assists,
        adr: computedAdr,
        rating: computedRating,
        isMvp: (data['is_mvp'] as bool?) ?? false,
        result: (data['result'] as String?) ?? 'L',
        isMe: user != null && data['profile_id'] == user.id,
      );

      if (side == 'ct') {
        ctPlayers.add(participant);
      } else {
        tPlayers.add(participant);
      }
    }

    ctPlayers.sort((a, b) => b.rating.compareTo(a.rating));
    tPlayers.sort((a, b) => b.rating.compareTo(a.rating));

    var ctTeamLabel = 'team_ct';
    var tTeamLabel = 'team_t';
    try {
      final mmRow = await Supabase.instance.client
          .from('matchmaking_matches')
          .select('id,match_players(username,team,is_captain)')
          .eq('history_match_id', matchId)
          .maybeSingle();
      final players =
          (mmRow?['match_players'] as List<dynamic>? ?? const <dynamic>[])
              .whereType<Map<String, dynamic>>();
      for (final p in players) {
        final isCaptain = (p['is_captain'] as bool?) ?? false;
        if (!isCaptain) continue;
        final team = (p['team'] as String?) ?? '';
        final username = (p['username'] as String?)?.trim() ?? '';
        if (username.isEmpty) continue;
        if (team == 'ct') ctTeamLabel = 'team_$username';
        if (team == 't') tTeamLabel = 'team_$username';
      }

      final mmId = (mmRow?['id'] as String?)?.trim();
      if (mmId != null && mmId.isNotEmpty && user != null) {
        final ratingRow = await Supabase.instance.client
            .from('rating_changes')
            .select('delta')
            .eq('match_id', mmId)
            .eq('profile_id', user.id)
            .maybeSingle();
        final personalDelta = (ratingRow?['delta'] as num?)?.toInt();
        if (personalDelta != null) {
          eloDelta = personalDelta;
        }
      }
    } catch (_) {
      // Keep fallback team_ct/team_t when matchmaking context is unavailable.
    }

    return _MatchDetailData(
      id: matchId,
      map: (match['map'] as String?) ?? 'Unknown',
      playedAt: playedAt,
      durationSeconds: durationSeconds,
      eloDelta: eloDelta,
      ctScore: ctScore,
      tScore: tScore,
      ctTeamLabel: ctTeamLabel,
      tTeamLabel: tTeamLabel,
      ct: ctPlayers,
      t: tPlayers,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _acceptTimerHandle?.cancel();
    _vetoTimerHandle?.cancel();
    _presenceHeartbeatTimer?.cancel();
    _friendsSearchController.dispose();
    _addFriendByIdController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncMyPresenceHeartbeat();
    }
  }

  void _resetAcceptPhase() {
    _acceptTimerHandle?.cancel();
    _acceptConfirmed = false;
    _acceptTimer = 20;
    _acceptStatus = List<bool?>.filled(10, null);
    _acceptStatus[0] = null;
  }

  void _startAcceptPhase() {
    _resetAcceptPhase();
    _acceptTimerHandle = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_acceptTimer <= 1) {
        timer.cancel();
        setState(() => _acceptTimer = 0);
        return;
      }
      setState(() => _acceptTimer -= 1);
    });

    for (var i = 1; i < 10; i++) {
      Future.delayed(Duration(milliseconds: 800 + i * 600), () {
        if (!mounted) return;
        setState(() {
          _acceptStatus[i] = true;
        });
      });
    }
  }

  void _confirmAccept() {
    if (_acceptConfirmed) return;
    setState(() {
      _acceptConfirmed = true;
      _acceptStatus[0] = true;
    });
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      _goToVetoPhase();
    });
  }

  void _resetVetoPhase() {
    _vetoTimerHandle?.cancel();
    _vetoTimer = 25;
    _remainingMaps = _maps.map((m) => m.id).toList();
    _bans = [];
    _banStep = 0;
    _animBan = null;
  }

  void _startVetoPhase() {
    _resetVetoPhase();
    _startVetoTimer();
    _maybeScheduleOpponentBan();
  }

  void _startVetoTimer() {
    _vetoTimerHandle?.cancel();
    _vetoTimer = 25;
    _vetoTimerHandle = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_vetoTimer <= 1) {
        timer.cancel();
        _autoBan();
        return;
      }
      setState(() => _vetoTimer -= 1);
    });
  }

  void _maybeScheduleOpponentBan() {
    final currentTeam = _banStep < _banOrder.length
        ? _banOrder[_banStep]
        : null;
    final isMyTurn =
        _isCaptain && currentTeam == _myTeam && _banStep < _banOrder.length;
    if (isMyTurn || currentTeam == null) return;
    final delay = Duration(milliseconds: 3000 + Random().nextInt(4000));
    Future.delayed(delay, () {
      if (!mounted) return;
      if (_banStep < _banOrder.length) {
        _autoBan();
      }
    });
  }

  void _autoBan() {
    if (_banStep >= _banOrder.length) return;
    if (_remainingMaps.length <= 1) return;
    final pick = _remainingMaps[Random().nextInt(_remainingMaps.length)];
    setState(() {
      _bans = [
        ..._bans,
        _MatchBan(mapId: pick, team: _banOrder[_banStep], auto: true),
      ];
      _remainingMaps = _remainingMaps.where((id) => id != pick).toList();
      _animBan = pick;
      _banStep += 1;
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      setState(() => _animBan = null);
    });
    _finalizeVetoIfReady();
    _maybeScheduleOpponentBan();
  }

  void _banMap(String mapId) {
    final currentTeam = _banStep < _banOrder.length
        ? _banOrder[_banStep]
        : null;
    if (!_isCaptain || currentTeam != _myTeam) return;
    if (!_remainingMaps.contains(mapId)) return;
    _vetoTimerHandle?.cancel();
    setState(() {
      _bans = [..._bans, _MatchBan(mapId: mapId, team: _myTeam, auto: false)];
      _remainingMaps = _remainingMaps.where((id) => id != mapId).toList();
      _animBan = mapId;
      _banStep += 1;
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      setState(() => _animBan = null);
    });
    _finalizeVetoIfReady();
    _maybeScheduleOpponentBan();
  }

  void _finalizeVetoIfReady() {
    if (_remainingMaps.length != 1) {
      _startVetoTimer();
      return;
    }
    _vetoTimerHandle?.cancel();
    final map = _maps.firstWhere((m) => m.id == _remainingMaps.first);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() {
        _pickedMap = map;
        _matchPhase = _MatchPhase.lobbyLink;
      });
      _startLobbyLinkPhase();
    });
  }

  void _startLobbyLinkPhase() {
    _lobbyLink = '';
    _lobbyLinkSubmitted = false;
    _opponentLobbyLink = null;
    if (!_isCaptain || _myTeam != 'ct') {
      Future.delayed(const Duration(milliseconds: 3500), () {
        if (!mounted) return;
        setState(() => _opponentLobbyLink = 'standoff2://lobby/abc123xyz');
      });
    }
  }

  void _submitLobbyLink() {
    if (_lobbyLink.trim().isEmpty) return;
    setState(() => _lobbyLinkSubmitted = true);
    Future.delayed(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      setState(() => _matchPhase = _MatchPhase.lobby);
    });
  }

  void _goToAcceptPhase() {
    setState(() {
      _matchPhase = _MatchPhase.accept;
    });
    _startAcceptPhase();
  }

  void _goToVetoPhase() {
    setState(() {
      _matchPhase = _MatchPhase.veto;
    });
    _startVetoPhase();
  }

  int get _maxPlayers => _lobbyMode == '5v5'
      ? 5
      : _lobbyMode == '2v2'
      ? 2
      : 1;

  int get _avgElo {
    if (_lobbyPlayers.isEmpty) return 0;
    final sum = _lobbyPlayers.fold<int>(0, (v, p) => v + p.elo);
    return (sum / _lobbyPlayers.length).round();
  }

  List<_Friend> get _onlineFriends => _friends
      .where((f) => f.status == 'online')
      .where((f) => !_lobbyPlayers.any((p) => p.name == f.name))
      .toList();

  void _startSearch() {
    if (_searching) return;
    _startMatchmaking();
  }

  void _cancelSearch() {
    _stopMatchmaking();
  }

  Future<void> _startMatchmaking() async {
    setState(() {
      _searching = true;
      _countdown = 3;
    });
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        _stopMatchmaking(error: 'Требуется вход в аккаунт');
        return;
      }

      final request = await Supabase.instance.client
          .from('match_search_requests')
          .insert({
            'profile_id': user.id,
            'mode': _lobbyMode,
            'status': 'searching',
          })
          .select('id')
          .maybeSingle();

      _activeSearchRequestId = (request?['id'] as String?);
    } catch (_) {
      _stopMatchmaking(error: 'Не удалось создать заявку');
      return;
    }

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) return;
      final next = (_countdown ?? 1) - 1;
      if (next <= 0) {
        timer.cancel();
        if (_lobbyMode == '2v2' && _lobbyPlayers.length < 4) {
          await _fillLobbyWithBots();
        }
        await _createMatchFromLobby();
      } else {
        setState(() {
          _countdown = next;
        });
      }
    });
  }

  Future<void> _createMatchFromLobby() async {
    try {
      if (_lobbyMode == '2v2' && _lobbyPlayers.length < 4) {
        _stopMatchmaking(error: 'Нужно 4 игрока для 2v2');
        return;
      }
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        _stopMatchmaking(error: 'Требуется вход в аккаунт');
        return;
      }

      final now = DateTime.now().toUtc();
      final match = await Supabase.instance.client
          .from('matches')
          .insert({
            'created_by': user.id,
            'played_at': now.toIso8601String(),
            'map': 'Unknown',
            'duration_seconds': 0,
            'format': _lobbyMode,
            'ct_score': 0,
            't_score': 0,
            'elo_delta': 0,
          })
          .select('id')
          .single();

      final matchId = match['id'] as String;
      final ctTeam = await Supabase.instance.client
          .from('match_teams')
          .insert({'match_id': matchId, 'side': 'ct', 'team_score': 0})
          .select('id')
          .single();
      final tTeam = await Supabase.instance.client
          .from('match_teams')
          .insert({'match_id': matchId, 'side': 't', 'team_score': 0})
          .select('id')
          .single();

      final ctTeamId = ctTeam['id'] as String;
      final tTeamId = tTeam['id'] as String;

      final lobbyNames = _lobbyPlayers.map((p) => p.name).toList();
      final profiles = lobbyNames.isEmpty
          ? []
          : await Supabase.instance.client
                .from('profiles')
                .select('id,username')
                .or(
                  lobbyNames
                      .map((n) => 'username.eq.${n.replaceAll(',', '')}')
                      .join(','),
                );

      final profileRows = (profiles as List<dynamic>?) ?? [];
      final participants = <Map<String, dynamic>>[];

      final nameOrder = {
        for (var i = 0; i < lobbyNames.length; i++) lobbyNames[i]: i,
      };
      profileRows.sort((a, b) {
        final nameA = (a as Map<String, dynamic>)['username'] as String? ?? '';
        final nameB = (b as Map<String, dynamic>)['username'] as String? ?? '';
        return (nameOrder[nameA] ?? 9999).compareTo(nameOrder[nameB] ?? 9999);
      });

      for (var i = 0; i < profileRows.length; i++) {
        final row = profileRows[i] as Map<String, dynamic>;
        final isCt = i % 2 == 0;
        participants.add({
          'match_id': matchId,
          'team_id': isCt ? ctTeamId : tTeamId,
          'profile_id': row['id'],
          'is_mvp': false,
          'result': 'W',
          'kills': 0,
          'deaths': 0,
          'assists': 0,
          'adr': 0,
          'rating': 0,
        });
      }

      if (participants.isNotEmpty) {
        await Supabase.instance.client
            .from('match_participants')
            .insert(participants);
      }

      await Supabase.instance.client.from('match_settings').insert({
        'match_id': matchId,
        'map': 'Unknown',
      });

      if (_activeSearchRequestId != null) {
        await Supabase.instance.client
            .from('match_search_requests')
            .update({'status': 'created'})
            .eq('id', _activeSearchRequestId!);
      }

      if (!mounted) return;
      setState(() {
        _countdown = null;
        _searching = false;
      });
      _goToAcceptPhase();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Матч создан для теста')));
    } catch (error) {
      debugPrint('Match creation error: $error');
      _stopMatchmaking(error: 'Ошибка создания матча: $error');
    }
  }

  void _stopMatchmaking({String? error}) {
    _countdownTimer?.cancel();
    final requestId = _activeSearchRequestId;
    _activeSearchRequestId = null;
    if (requestId != null) {
      Supabase.instance.client
          .from('match_search_requests')
          .update({'status': 'cancelled'})
          .eq('id', requestId);
    }
    setState(() {
      _countdown = null;
      _searching = false;
    });
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _fillLobbyWithBots() async {
    final needed = 4 - _lobbyPlayers.length;
    if (needed <= 0) return;
    final pool = _friends
        .where((f) => !_lobbyPlayers.any((p) => p.name == f.name))
        .toList();
    final picks = <_Friend>[];
    for (final friend in pool) {
      if (picks.length >= needed) break;
      picks.add(friend);
    }
    if (picks.length < needed) {
      final filler = _flowFallbackPlayers
          .where((p) => !_lobbyPlayers.any((lp) => lp.name == p.name))
          .toList();
      for (final p in filler) {
        if (picks.length >= needed) break;
        picks.add(
          _Friend(
            id: 'bot_${1000 + picks.length}',
            name: p.name,
            elo: p.elo,
            rank: 'Тест',
            status: 'online',
            avatar: p.avatar,
          ),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      for (final friend in picks) {
        if (_lobbyPlayers.length >= 4) break;
        _lobbyPlayers.add(
          _LobbyPlayer(
            name: friend.name,
            elo: friend.elo,
            avatar: friend.avatar,
            isMe: false,
            ready: true,
          ),
        );
      }
    });
  }

  void _openInviteSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E0E1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        if (_onlineFriends.isEmpty) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 40),
            child: Text(
              'Нет друзей онлайн',
              style: TextStyle(color: Color(0x80FFFFFF)),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Пригласить в лобби',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Друзья онлайн (${_onlineFriends.length})',
                style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 12),
              ),
              const SizedBox(height: 12),
              ..._onlineFriends.map(
                (friend) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      _Avatar(
                        letter: friend.avatar,
                        size: 40,
                        color: const Color(0xFF4A90E2),
                        online: friend.status,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              friend.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                _RankBadge(elo: friend.elo, small: true),
                                const SizedBox(width: 6),
                                Text(
                                  '${friend.elo} ELO',
                                  style: const TextStyle(
                                    color: Color(0x4DFFFFFF),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      _MiniButton(
                        label: 'Позвать',
                        onPressed: () {
                          setState(() {
                            _lobbyPlayers.add(
                              _LobbyPlayer(
                                name: friend.name,
                                elo: friend.elo,
                                avatar: friend.avatar,
                                isMe: false,
                                ready: true,
                              ),
                            );
                          });
                          Navigator.of(context).pop();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  _ParsedMatch _parseMatchTable(String text) {
    const headerWords = [
      'спецназ',
      'террорист',
      'статистика',
      'имя',
      'деньги',
      'счет',
      'пинг',
      'победа',
      'vima',
      'cielha3',
      'ctathctwka',
      'teppopmctbl',
      'наблюд',
    ];
    String normalizeDigits(String value) {
      return value
          .replaceAll('O', '0')
          .replaceAll('o', '0')
          .replaceAll('О', '0')
          .replaceAll('о', '0')
          .replaceAll('I', '1')
          .replaceAll('l', '1')
          .replaceAll('S', '5')
          .replaceAll('B', '8');
    }

    String extractName(String raw) {
      final cleaned = raw
          .replaceAll(RegExp(r'\d+'), ' ')
          .replaceAll(r'$', ' ')
          .replaceAll('|', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final parts = cleaned
          .split(' ')
          .map((p) => p.replaceAll(RegExp(r'[^A-Za-zА-Яа-я0-9_\-\[\]]'), ''))
          .where((p) => p.length >= 2)
          .toList();
      return parts.join(' ').trim();
    }

    final lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    int? ctScore;
    int? tScore;
    for (final raw in lines) {
      final normalized = normalizeDigits(raw.toLowerCase());
      final scoreMatch = RegExp(
        r'(\d{1,2})\s*[:\-]\s*(\d{1,2})',
      ).firstMatch(normalized);
      if (scoreMatch != null) {
        final a = int.parse(scoreMatch.group(1)!);
        final b = int.parse(scoreMatch.group(2)!);
        if (a <= 30 && b <= 30) {
          ctScore ??= a;
          tScore ??= b;
          break;
        }
      }
    }
    if (ctScore == null || tScore == null) {
      for (final raw in lines) {
        final nums = RegExp(r'\d{1,2}')
            .allMatches(normalizeDigits(raw))
            .map((m) => int.parse(m.group(0)!))
            .where((n) => n <= 30)
            .toList();
        if (nums.length == 2) {
          ctScore ??= nums[0];
          tScore ??= nums[1];
          break;
        }
      }
    }

    final results = <_ParsedPlayer>[];
    String? currentTeam;
    for (final raw in lines) {
      final normalized = normalizeDigits(raw.toLowerCase());
      if (headerWords.any(normalized.contains)) continue;
      if (normalized.contains('спецназ') || normalized.contains('ct')) {
        currentTeam = 'ct';
        continue;
      }
      if (normalized.contains('террорист') || normalized.contains('t')) {
        currentTeam = 't';
        continue;
      }
      if (currentTeam == null) continue;
      if (!RegExp(r'[A-Za-zА-Яа-я]').hasMatch(raw)) continue;

      final numbers = RegExp(r'\d{1,4}')
          .allMatches(normalizeDigits(raw))
          .map((m) => int.parse(m.group(0)!))
          .where((n) => n <= 200)
          .toList();
      if (numbers.length < 4) continue;

      final name = extractName(raw);
      if (name.length < 2) continue;

      results.add(
        _ParsedPlayer(
          username: name,
          kills: numbers[0],
          assists: numbers[1],
          deaths: numbers[2],
          points: numbers[3],
          side: currentTeam,
        ),
      );
    }

    final safeCtScore = ctScore ?? 0;
    final safeTScore = tScore ?? 0;
    return _ParsedMatch(
      players: results,
      ctScore: safeCtScore,
      tScore: safeTScore,
    );
  }

  Future<void> _saveParsedMatch(_ParsedMatch parsed) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) throw Exception('Нет пользователя');

    final now = DateTime.now().toUtc();
    final match = await Supabase.instance.client
        .from('matches')
        .insert({
          'created_by': user.id,
          'played_at': now.toIso8601String(),
          'map': 'Unknown',
          'duration_seconds': 0,
          'format': '5v5',
          'ct_score': parsed.ctScore,
          't_score': parsed.tScore,
          'elo_delta': 0,
        })
        .select('id')
        .single();

    final matchId = match['id'] as String;
    final ctTeam = await Supabase.instance.client
        .from('match_teams')
        .insert({
          'match_id': matchId,
          'side': 'ct',
          'team_score': parsed.ctScore,
        })
        .select('id')
        .single();
    final tTeam = await Supabase.instance.client
        .from('match_teams')
        .insert({'match_id': matchId, 'side': 't', 'team_score': parsed.tScore})
        .select('id')
        .single();

    String normalizeName(String value) {
      return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9а-я_]'), '');
    }

    final usernames = parsed.players.map((p) => p.username).toList();
    final profileRows = usernames.isEmpty
        ? []
        : await Supabase.instance.client
              .from('profiles')
              .select('id,username')
              .or(
                usernames
                    .map(
                      (n) =>
                          'username.ilike.${n.replaceAll(',', '').replaceAll('%', '').replaceAll('_', '')}',
                    )
                    .join(','),
              );

    final profileMap = <String, String>{};
    for (final row in (profileRows as List<dynamic>)) {
      final data = row as Map<String, dynamic>;
      final username = (data['username'] as String).trim();
      profileMap[username] = data['id'] as String;
      profileMap[normalizeName(username)] = data['id'] as String;
    }

    final participants = <Map<String, dynamic>>[];
    final rounds = parsed.ctScore + parsed.tScore;
    final safeRounds = rounds == 0 ? 1 : rounds;
    final ctWon = parsed.ctScore >= parsed.tScore;
    for (var i = 0; i < parsed.players.length; i++) {
      final player = parsed.players[i];
      final normalized = normalizeName(player.username);
      final profileId =
          profileMap[player.username] ??
          profileMap[normalized] ??
          (normalizeName(_profileUsername) == normalized ? user.id : null);
      if (profileId == null) continue;
      final teamId = player.side == 't' ? tTeam['id'] : ctTeam['id'];
      final isWin = player.side == 'ct' ? ctWon : !ctWon;
      final adr = (player.kills * 100) / safeRounds;
      final rating =
          ((player.kills / safeRounds) * 1.2 +
              (player.assists / safeRounds) * 0.5 +
              (1 - (player.deaths / safeRounds))) /
          2;
      participants.add({
        'match_id': matchId,
        'team_id': teamId,
        'profile_id': profileId,
        'is_mvp': false,
        'result': isWin ? 'W' : 'L',
        'kills': player.kills,
        'deaths': player.deaths,
        'assists': player.assists,
        'adr': double.parse(adr.toStringAsFixed(1)),
        'rating': double.parse(rating.toStringAsFixed(2)),
      });
    }

    if (participants.isNotEmpty) {
      await Supabase.instance.client
          .from('match_participants')
          .insert(participants);
    }

    await Supabase.instance.client.from('match_settings').insert({
      'match_id': matchId,
      'map': 'Unknown',
    });

    await _recalculateProfileStats();
  }

  Future<void> _recalculateProfileStats() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final response = await Supabase.instance.client
        .from('match_participants')
        .select('kills,deaths,assists,adr,rating,result')
        .eq('profile_id', user.id);

    final rows = (response as List<dynamic>?) ?? [];
    if (rows.isEmpty) {
      debugPrint(
        '[profile-stats] skip recalc: no match_participants rows for user ${user.id}',
      );
      return;
    }

    var totalKills = 0;
    var totalDeaths = 0;
    var totalAdr = 0.0;
    var totalRating = 0.0;
    var wins = 0;
    for (final row in rows) {
      final data = row as Map<String, dynamic>;
      totalKills += (data['kills'] as num?)?.toInt() ?? 0;
      totalDeaths += (data['deaths'] as num?)?.toInt() ?? 0;
      totalAdr += (data['adr'] as num?)?.toDouble() ?? 0.0;
      totalRating += (data['rating'] as num?)?.toDouble() ?? 0.0;
      if ((data['result'] as String?) == 'W') {
        wins += 1;
      }
    }

    final totalMatches = rows.length;
    final kdRatio = totalDeaths == 0
        ? totalKills.toDouble()
        : totalKills / totalDeaths;
    final avgAdr = totalAdr / totalMatches;
    final avgRating = totalRating / totalMatches;
    final winrate = totalMatches == 0 ? 0.0 : (wins / totalMatches) * 100;

    await Supabase.instance.client
        .from('profiles')
        .update({
          'total_matches_played': totalMatches,
          'kd_ratio': double.parse(kdRatio.toStringAsFixed(2)),
          'adr': double.parse(avgAdr.toStringAsFixed(1)),
          'winrate': double.parse(winrate.toStringAsFixed(1)),
          'total_rating': double.parse(avgRating.toStringAsFixed(2)),
        })
        .eq('id', user.id);

    if (!mounted) return;
    setState(() {
      _totalMatches = totalMatches;
      _adr = avgAdr;
      _winrate = winrate;
      _kdRatio = kdRatio;
      _profileTotalRating = avgRating;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A12),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(child: _buildCurrentTab()),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _BottomNav(
                active: _tab,
                onTap: (tab) {
                  setState(() {
                    _tab = tab;
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentTab() {
    switch (_tab) {
      case _MainTab.home:
        return _buildHome();
      case _MainTab.lobby:
        return _buildLobby();
      case _MainTab.friends:
        return _buildFriends();
      case _MainTab.profile:
        return _buildProfile();
    }
  }

  Widget _buildHome() {
    final elo = _totalRating.round();
    final rank = _rankForElo(elo);
    final nextRank = _nextRankForElo(elo);
    final totalMatches = _totalMatches > 0 ? _totalMatches : _matchHistory.length;
    final winsFromHistory = _matchHistory.where((m) => m.result == 'W').length;
    final wins = _winrate > 0
        ? (totalMatches * (_winrate / 100)).round()
        : winsFromHistory;
    final kdText = _kdRatio > 0 ? _kdRatio.toStringAsFixed(2) : '0.00';
    final latestEloDelta = _matchHistory.isNotEmpty ? _matchHistory.first.elo : '+0';
    final levelSpan = nextRank == null ? 1 : (nextRank.min - rank.min);
    final levelProgressPoints = nextRank == null
        ? levelSpan
        : (elo - rank.min).clamp(0, levelSpan);
    final levelSpanInt = levelSpan.toInt();
    final levelProgressPointsInt = levelProgressPoints.toInt();
    final progress = (nextRank == null ? 1.0 : levelProgressPointsInt / levelSpanInt)
        .clamp(0.0, 1.0);
    return RefreshIndicator(
      color: const Color(0xFFE94560),
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 80),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 54, 20, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF100810), Color(0xFF0A0A12)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Stack(
                        children: [
                          Container(
                            width: 62,
                            height: 62,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                              ),
                              borderRadius: BorderRadius.all(Radius.circular(20)),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _profileUsername.isEmpty ? 'X' : _profileUsername[0].toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900),
                            ),
                          ),
                          Positioned(
                            bottom: -1,
                            right: -1,
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: const Color(0xFF4CAF50),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFF0A0A12), width: 2),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _profileUsername,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: rank.color.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _LevelBadgeIcon(rank: rank, size: 16),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          rank.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: rank.color, fontSize: 13, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '· $elo ELO',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
                const SizedBox(width: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    _HomeTopActionIcon(icon: Icons.group_outlined),
                    SizedBox(width: 6),
                    _HomeTopActionIcon(icon: Icons.notifications_none_rounded),
                    SizedBox(width: 6),
                    _HomeTopActionIcon(icon: Icons.settings_outlined),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              margin: const EdgeInsets.only(bottom: 16),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF1A1623),
                    Color(0xFF10141D),
                    Color(0xFF090D15),
                  ],
                  stops: [0.0, 0.45, 1.0],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: rank.color.withOpacity(0.16)),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.95, -0.95),
                          radius: 0.9,
                          colors: [
                            rank.color.withOpacity(0.18),
                            rank.color.withOpacity(0.06),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.42, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: -40,
                    right: -40,
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [rank.color.withOpacity(0.14), Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 2,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            rank.color,
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'ТЕКУЩИЙ РАНГ',
                                    style: TextStyle(
                                      color: Color(0x66FFFFFF),
                                      fontSize: 9,
                                      letterSpacing: 2,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    rank.name.toUpperCase(),
                                    style: TextStyle(
                                      color: rank.color,
                                      fontSize: 32,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Text(
                                        '$elo ELO',
                                        style: const TextStyle(
                                          color: Color(0x73FFFFFF),
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: latestEloDelta.startsWith('-') ? const Color(0x1AE94560) : const Color(0x1A34C77B),
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(
                                            color: latestEloDelta.startsWith('-') ? const Color(0x44E94560) : const Color(0x4434C77B),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              latestEloDelta.startsWith('-') ? Icons.trending_down_rounded : Icons.trending_up_rounded,
                                              size: 13,
                                              color: latestEloDelta.startsWith('-') ? const Color(0xFFE94560) : const Color(0xFF34C77B),
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              latestEloDelta,
                                              style: TextStyle(
                                                color: latestEloDelta.startsWith('-') ? const Color(0xFFE94560) : const Color(0xFF34C77B),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            _LevelBadgeIcon(rank: rank, size: 52),
                          ],
                        ),
                        if (nextRank != null) ...[
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'До ${nextRank.level} LVL',
                                style: const TextStyle(
                                  color: Color(0x59FFFFFF),
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                '$levelProgressPointsInt / $levelSpanInt',
                                style: const TextStyle(
                                  color: Color(0x73FFFFFF),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              height: 6,
                              child: Stack(
                                children: [
                                  Container(color: const Color(0x0FFFFFFF)),
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(begin: 0, end: progress),
                                    duration: const Duration(milliseconds: 950),
                                    curve: Curves.easeOutCubic,
                                    builder: (_, value, __) {
                                      return FractionallySizedBox(
                                        widthFactor: value,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(colors: [rank.color, nextRank.color]),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: _QuickStatHomeCard(
                    iconAsset: 'assets/icons/two-swords.svg',
                    iconColor: const Color(0xFFE94560),
                    value: totalMatches.toString(),
                    label: 'МАТЧИ',
                    color: const Color(0xFFE94560),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickStatHomeCard(
                    iconAsset: 'assets/icons/trophy.svg',
                    iconColor: const Color(0xFF34C77B),
                    value: wins.toString(),
                    label: 'ПОБЕДЫ',
                    color: const Color(0xFF34C77B),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickStatHomeCard(
                    iconAsset: 'assets/icons/skull.svg',
                    iconColor: const Color(0xFFF5C842),
                    value: kdText,
                    label: 'K/D',
                    color: const Color(0xFFF5C842),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _PrimaryButton(
              label: 'НАЙТИ МАТЧ',
              icon: Icons.bolt,
              onPressed: () {
                setState(() => _tab = _MainTab.lobby);
              },
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ПОСЛЕДНИЕ МАТЧИ',
                  style: TextStyle(
                    color: Color(0x66FFFFFF),
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                _buildMatchHistoryNewFormatCarousel(),
                const SizedBox(height: 18),
                _buildHomeNewsTournamentsSection(),
                const SizedBox(height: 18),
                _buildHomeOnlineFriendsSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLobby() {
    return MatchFlowPage(
      initialUsername: _profileUsername,
      initialElo: _totalRating.round(),
    );
  }

  Widget _buildLobbyPhase() {
    return _buildLobby();
  }

  Widget _buildLobbySectionLabel({
    required String title,
    String? action,
    VoidCallback? onAction,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Color(0x66FFFFFF),
            fontSize: 10,
            letterSpacing: 2,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              action,
              style: TextStyle(
                color: onAction == null
                    ? const Color(0x40FFFFFF)
                    : const Color(0xFFE94560),
                fontSize: 10,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLobbyPlayerTile(_LobbyPlayer player) {
    final rank = _rankForElo(player.elo);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: player.isMe ? const Color(0x0FE94560) : const Color(0xFF141420),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: player.isMe ? const Color(0x40E94560) : const Color(0x0DFFFFFF),
        ),
      ),
      child: Row(
        children: [
          _Avatar(letter: player.avatar, size: 38, color: const Color(0xFFE94560)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        player.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: player.isMe
                              ? const Color(0xFFE94560)
                              : Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (player.isMe) ...[
                      const SizedBox(width: 6),
                      const Text(
                        'КАПИТАН',
                        style: TextStyle(
                          color: Color(0xFFE94560),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${player.elo} ELO · ${rank.name}',
                  style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11),
                ),
              ],
            ),
          ),
          _buildLobbyStatusPill(
            ready: player.isMe ? _myReady : player.ready,
            onTap: player.isMe
                ? () {
                    setState(() {
                      _myReady = !_myReady;
                      if (_lobbyPlayers.isNotEmpty && _lobbyPlayers[0].isMe) {
                        _lobbyPlayers[0] = _LobbyPlayer(
                          name: _lobbyPlayers[0].name,
                          elo: _lobbyPlayers[0].elo,
                          avatar: _lobbyPlayers[0].avatar,
                          isMe: _lobbyPlayers[0].isMe,
                          ready: _myReady,
                        );
                      }
                    });
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildLobbyStatusPill({required bool ready, VoidCallback? onTap}) {
    final color = ready ? const Color(0xFF34C77B) : const Color(0xFFFFC24B);
    final bg = ready ? const Color(0x1A34C77B) : const Color(0x1AFFC24B);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.5)),
        ),
        child: Text(
          ready ? 'Готов' : 'Не готов',
          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildEmptyLobbySlot({VoidCallback? onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: const Color(0x0AFFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x1AFFFFFF), style: BorderStyle.solid),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.add, size: 16, color: Color(0x80E94560)),
            SizedBox(width: 8),
            Text(
              'Пустой слот',
              style: TextStyle(color: Color(0x59FFFFFF), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  void _openRegionSheet() {
    setState(() => _regionOpen = true);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E0E1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0x33FFFFFF),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'ВЫБОР РЕГИОНА',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'По алфавиту · ${_regions.length} регионов',
                    style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11),
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _regions.length,
                    separatorBuilder: (_, __) =>
                        const Divider(color: Color(0x0DFFFFFF), height: 1),
                    itemBuilder: (context, index) {
                      final region = _regions[index];
                      final selected = region.id == _selectedRegion.id;
                      return InkWell(
                        onTap: () {
                          setState(() => _selectedRegion = region);
                          Navigator.of(context).pop();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 32,
                                child: Text(
                                  region.flag,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 24),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      region.name,
                                      style: TextStyle(
                                        color: selected
                                            ? Colors.white
                                            : const Color(0xB3FFFFFF),
                                        fontSize: 14,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      region.city,
                                      style: const TextStyle(
                                        color: Color(0x40FFFFFF),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${region.ping}мс',
                                style: TextStyle(
                                  color: _pingColor(region.ping),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(width: 10),
                              if (selected)
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFE94560),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      if (!mounted) return;
      setState(() => _regionOpen = false);
    });
  }

  Color _pingColor(int ping) {
    if (ping <= 50) return const Color(0xFF34C77B);
    if (ping <= 100) return const Color(0xFFF5C842);
    if (ping <= 150) return const Color(0xFFF59E0B);
    return const Color(0xFFE8334A);
  }

  String _pingQuality(int ping) {
    if (ping <= 50) return 'Отлично';
    if (ping <= 100) return 'Хорошо';
    if (ping <= 150) return 'Средне';
    return 'Высокий';
  }

  Widget _buildAcceptPhase() {
    return const Center(
      child: Text(
        'Подтверждение матча в разработке',
        style: TextStyle(color: Colors.white70, fontSize: 14),
      ),
    );
  }

  Widget _buildVetoPhase() {
    return const Center(
      child: Text(
        'Вето карт в разработке',
        style: TextStyle(color: Colors.white70, fontSize: 14),
      ),
    );
  }

  Widget _buildLobbyLinkPhase() {
    return const Center(
      child: Text(
        'Ссылка на лобби в разработке',
        style: TextStyle(color: Colors.white70, fontSize: 14),
      ),
    );
  }

  Widget _buildFriends() {
    final query = _friendsSearchController.text.toLowerCase();
    final filtered = _friends.where((friend) {
      if (_friendsTab == 'online' && friend.status == 'offline') {
        return false;
      }
      return friend.name.toLowerCase().contains(query);
    }).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Друзья',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_friends.where((f) => f.status != 'offline').length} онлайн · ${_friends.length} всего',
                    style: const TextStyle(
                      color: Color(0x59FFFFFF),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              _MiniButton(label: 'Добавить', onPressed: _openAddFriendSheet),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _friendsSearchController,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, color: Color(0x4DFFFFFF)),
              hintText: 'Поиск друзей...',
              hintStyle: const TextStyle(color: Color(0x4DFFFFFF)),
              filled: true,
              fillColor: const Color(0xFF111111),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x141FFFFFF)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x141FFFFFF)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _TabSwitch(
            active: _friendsTab,
            tabs: const {'all': 'Все', 'online': 'Онлайн'},
            onChanged: (value) => setState(() => _friendsTab = value),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
            children: [
              if (_friendsLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ...filtered.map(
                (friend) => _FriendRow(
                  friend: friend,
                  onInviteToLobby: () {
                    if (_lobbyPlayers.any((p) => p.name == friend.name)) return;
                    setState(() {
                      _lobbyPlayers.add(
                        _LobbyPlayer(
                          name: friend.name,
                          elo: friend.elo,
                          avatar: friend.avatar,
                          isMe: false,
                          ready: true,
                        ),
                      );
                      _tab = _MainTab.lobby;
                    });
                  },
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Входящие запросы',
                style: TextStyle(
                  color: Color(0x59FFFFFF),
                  fontSize: 11,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 12),
              if (_incomingFriendRequests.isEmpty)
                const Text(
                  'Нет входящих заявок',
                  style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 12),
                ),
              ..._incomingFriendRequests.map(
                (r) => _PendingRequestCard(
                  name: r.name,
                  avatar: r.avatar,
                  elo: r.elo,
                  onAccept: () => _respondFriendRequest(r.requestId, true),
                  onReject: () => _respondFriendRequest(r.requestId, false),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfile() {
    final elo = _totalRating.round();
    final rank = _rankForElo(elo);
    final total = _totalMatches;
    final wins = (total * (_winrate / 100)).round();
    final winrate = _winrate.round();
    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 20),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1A0A10), Color(0xFF0E0A18)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0x0FFFFFFF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x141FFFFFF)),
                    ),
                    child: const Icon(Icons.settings, color: Color(0x80FFFFFF)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                            ),
                            borderRadius: BorderRadius.all(Radius.circular(22)),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x66E94560),
                                blurRadius: 30,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Text(
                              'X',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -2,
                          right: -2,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: const Color(0xFF4CAF50),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF0A0A12),
                                width: 2.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _profileUsername,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: rank.color.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _LevelBadgeIcon(rank: rank, size: 16),
                                    const SizedBox(width: 6),
                                    Text(
                                      rank.name,
                                      style: TextStyle(
                                        color: rank.color,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '· $elo ELO',
                                style: const TextStyle(
                                  color: Color(0x4DFFFFFF),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0x0FFFFFFF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x141FFFFFF)),
                  ),
                  child: Row(
                    children: [
                      _QuickStat(
                        value: _totalMatches.toString(),
                        label: 'Матчей',
                      ),
                      _QuickStat(value: wins.toString(), label: 'Побед'),
                      _QuickStat(
                        value: _kdRatio.toStringAsFixed(2),
                        label: 'K/D',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _TabSwitch(
            active: _profileTab,
            tabs: const {
              'stats': 'Статистика',
              'matches': 'Матчи',
              'achievements': 'Достижения',
            },
            onChanged: (value) => setState(() => _profileTab = value),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _buildProfileTabContent(
            winrate: winrate,
            wins: wins,
            total: total,
          ),
        ),
      ],
    );
  }

  Widget _buildProfileTabContent({
    required int winrate,
    required int wins,
    required int total,
  }) {
    final losses = max(0, total - wins);
    var winStreak = 0;
    for (final match in _matchHistory) {
      if (match.result == 'W') {
        winStreak += 1;
      } else {
        break;
      }
    }

    if (_profileTab == 'matches') {
      return _buildMatchHistoryList();
    }
    if (_profileTab == 'achievements') {
      return Column(
        children: _achievements
            .map(
              (achievement) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AchievementCard(achievement: achievement),
              ),
            )
            .toList(),
      );
    }
    return Column(
      children: [
        _CardShell(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 84,
                child: CustomPaint(
                  painter: _WinrateRingPainter(
                    progress: winrate / 100,
                    trackColor: const Color(0x0FFFFFFF),
                    progressColor: const Color(0xFFE94560),
                    strokeWidth: 8,
                  ),
                  child: Center(
                    child: Text(
                      '$winrate%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ОБЩАЯ СТАТИСТИКА',
                      style: TextStyle(
                        color: Color(0x66FFFFFF),
                        fontSize: 11,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ProfileInfoRow(
                      label: 'ВИНРЕЙТ',
                      value: '${_winrate.toStringAsFixed(1)}%',
                    ),
                    _ProfileInfoRow(
                      label: 'ПОБЕДЫ/ПОРАЖЕНИЯ',
                      value: '$wins / $losses',
                    ),
                    _ProfileInfoRow(
                      label: 'СЕРИЯ ПОБЕД',
                      value: '$winStreak подряд',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GridView.count(
          shrinkWrap: true,
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _StatGridCard(
              label: 'K/D',
              value: _kdRatio.toStringAsFixed(2),
              color: const Color(0xFF4CAF50),
            ),
            _StatGridCard(
              label: 'ADR',
              value: _adr.toStringAsFixed(1),
              color: const Color(0xFFFF9800),
            ),
            _StatGridCard(
              label: 'Winrate',
              value: '${_winrate.toStringAsFixed(1)}%',
              color: const Color(0xFFE94560),
            ),
            _StatGridCard(
              label: 'TOTAL RATING',
              value: _profileTotalRating.toStringAsFixed(2),
              color: const Color(0xFF00BFFF),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMatchHistoryList() {
    if (_matchHistoryLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFFE94560)),
        ),
      );
    }
    if (_matchHistoryError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(
              _matchHistoryError!,
              style: const TextStyle(color: Color(0x80FFFFFF)),
            ),
            const SizedBox(height: 8),
            _MiniButton(label: 'Повторить', onPressed: _loadMatchHistory),
          ],
        ),
      );
    }
    if (_matchHistory.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'Матчи пока не найдены',
          style: TextStyle(color: Color(0x80FFFFFF)),
        ),
      );
    }
    return Column(
      children: _matchHistory
          .map(
            (match) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MatchCard(
                match: match,
                onTap: () => _openMatchDetail(match.id),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildHomeNewsTournamentsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'НОВОСТИ И ТУРНИРЫ',
          style: TextStyle(
            color: Color(0x66FFFFFF),
            fontSize: 11,
            letterSpacing: 2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        _TabSwitch(
          active: _homeFeedTab,
          tabs: const {
            'news': 'Новости',
            'tournaments': 'Турниры',
          },
          onChanged: (value) => setState(() => _homeFeedTab = value),
        ),
        const SizedBox(height: 12),
        if (_homeFeedTab == 'news')
          _HomeFeedCard(
            imageAsset: 'assets/maps/Dune.webp',
            title: 'ОБНОВЛЕНИЕ КАРТЫ DUNE',
            subtitle: 'Новый свет, переработанные позиции и улучшенная читаемость в ключевых зонах.',
            bottomLeft: 'Читать патчноут',
            bottomRight: 'v3.2',
          )
        else
          _HomeTournamentCard(
            imageAsset: 'assets/27d6b41fd00290ff51fb03734737b4c5_1773136930.jpg',
            badgeText: '🏆  Турнир недели',
            title: 'JUMBLE RUMBLE S3',
            prizeText: '4,000\$',
            prizeSubText: 'призовой фонд',
            meta1: '📅  1-7 апреля · 5v5 BO3',
            meta2: '👥  124 / 256 команд',
            ctaText: 'ЗАРЕГИСТРИРОВАТЬСЯ',
            footerText: 'Регистрация до 2 апреля',
          ),
      ],
    );
  }

  String _friendHomeStatusLabel(String status) {
    switch (status) {
      case 'ingame':
        return 'В матче';
      case 'online':
        return 'Онлайн';
      default:
        return 'Офлайн';
    }
  }

  Widget _buildHomeOnlineFriendsSection() {
    final friends = _onlineFriends;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'ДРУЗЬЯ ОНЛАЙН',
              style: const TextStyle(
                color: Color(0x66FFFFFF),
                fontSize: 11,
                letterSpacing: 2,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '(${friends.length})',
              style: const TextStyle(
                color: Color(0x668AB4FF),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() {
                  _tab = _MainTab.friends;
                });
              },
              child: const Text(
              'Все →',
              style: TextStyle(
                color: Color(0xFFFF4AA4),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (friends.isEmpty)
          Container(
            height: 122,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: const Color(0xFF101523),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: const Text(
              'Сейчас нет друзей онлайн',
              style: TextStyle(
                color: Color(0x80FFFFFF),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        if (friends.isNotEmpty)
          SizedBox(
            height: 252,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: friends.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final friend = friends[i];
                return _HomeOnlineFriendRow(
                  avatar: friend.avatar,
                  name: friend.name,
                  status: _friendHomeStatusLabel(friend.status),
                  elo: friend.elo,
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildMatchHistoryNewFormatCarousel() {
    if (_matchHistoryLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFFE94560)),
        ),
      );
    }

    if (_matchHistoryError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(
              _matchHistoryError!,
              style: const TextStyle(color: Color(0x80FFFFFF)),
            ),
            const SizedBox(height: 8),
            _MiniButton(label: 'Повторить', onPressed: _loadMatchHistory),
          ],
        ),
      );
    }

    if (_matchHistory.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'Матчи пока не найдены',
          style: TextStyle(color: Color(0x80FFFFFF)),
        ),
      );
    }

    final items = _matchHistory.take(10).toList();
    return SizedBox(
      height: 136,
      child: ListView.separated(
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(vertical: 3),
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final match = items[index];
          final score = _parseScore(match.score);
          final kda = _parseKda(match.myKda);
          return _RecentMatchCardNewFormat(
            match: match,
            mapAsset: _mapAssetFor(match.map),
            ctScore: score.$1,
            tScore: score.$2,
            kills: kda.$1,
            assists: kda.$2,
            deaths: kda.$3,
            onTap: () => _openMatchDetail(match.id),
          );
        },
      ),
    );
  }

  (int, int) _parseScore(String score) {
    final values = RegExp(r'\d+')
        .allMatches(score)
        .map((m) => int.tryParse(m.group(0) ?? '') ?? 0)
        .toList();
    if (values.length >= 2) {
      return (values[0], values[1]);
    }
    return (0, 0);
  }

  (int, int, int) _parseKda(String raw) {
    final values = RegExp(r'\d+')
        .allMatches(raw)
        .map((m) => int.tryParse(m.group(0) ?? '') ?? 0)
        .toList();
    if (values.length >= 3) {
      return (values[0], values[2], values[1]);
    }
    return (0, 0, 0);
  }

  String _mapAssetFor(String mapName) {
    final normalized = mapName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    switch (normalized) {
      case 'breeze':
        return 'assets/maps/Breeze.webp';
      case 'dune':
        return 'assets/maps/Dune.webp';
      case 'hanami':
        return 'assets/maps/Hanami.webp';
      case 'province':
        return 'assets/maps/Province.webp';
      case 'rust':
        return 'assets/maps/Rust.webp';
      case 'sandstone':
        return 'assets/maps/Sandstone.webp';
      case 'zone7':
        return 'assets/maps/Zone_7.webp';
      default:
        return 'assets/maps/Dune.webp';
    }
  }
}

enum _MainTab { home, lobby, friends, profile }

enum _MatchPhase { lobby, accept, veto, lobbyLink }

class _Region {
  const _Region({
    required this.id,
    required this.name,
    required this.flag,
    required this.ping,
    required this.city,
  });

  final String id;
  final String name;
  final String flag;
  final int ping;
  final String city;
}

class _MapOption {
  const _MapOption({
    required this.id,
    required this.name,
    required this.bg,
    required this.accent,
  });

  final String id;
  final String name;
  final Color bg;
  final Color accent;
}

class _FlowPlayer {
  const _FlowPlayer({
    required this.name,
    required this.elo,
    required this.avatar,
    required this.isCaptain,
    required this.isMe,
  });

  final String name;
  final int elo;
  final String avatar;
  final bool isCaptain;
  final bool isMe;
}

class _MatchBan {
  const _MatchBan({
    required this.mapId,
    required this.team,
    required this.auto,
  });

  final String mapId;
  final String team;
  final bool auto;
}

const _regions = [
  _Region(
    id: 'br',
    name: 'Бразилия',
    flag: '🇧🇷',
    ping: 210,
    city: 'São Paulo',
  ),
  _Region(
    id: 'use',
    name: 'Восток США',
    flag: '🇺🇸',
    ping: 180,
    city: 'New York',
  ),
  _Region(
    id: 'usw',
    name: 'Запад США',
    flag: '🇺🇸',
    ping: 220,
    city: 'Los Angeles',
  ),
  _Region(id: 'kz', name: 'Казахстан', flag: '🇰🇿', ping: 28, city: 'Almaty'),
  _Region(
    id: 'nl',
    name: 'Нидерланды',
    flag: '🇳🇱',
    ping: 72,
    city: 'Amsterdam',
  ),
  _Region(id: 'pl', name: 'Польша', flag: '🇵🇱', ping: 68, city: 'Warsaw'),
  _Region(id: 'ru', name: 'Россия', flag: '🇷🇺', ping: 35, city: 'Moscow'),
  _Region(id: 'fr', name: 'Франция', flag: '🇫🇷', ping: 85, city: 'Paris'),
];

const _maps = [
  _MapOption(
    id: 'breeze',
    name: 'Breeze',
    bg: Color(0xFF1A2A1A),
    accent: Color(0xFF4CAF50),
  ),
  _MapOption(
    id: 'dune',
    name: 'Dune',
    bg: Color(0xFF2A1F0A),
    accent: Color(0xFFFF9800),
  ),
  _MapOption(
    id: 'hanami',
    name: 'Hanami',
    bg: Color(0xFF2A0A1A),
    accent: Color(0xFFE91E8C),
  ),
  _MapOption(
    id: 'province',
    name: 'Province',
    bg: Color(0xFF0A1A2A),
    accent: Color(0xFF2196F3),
  ),
  _MapOption(
    id: 'rust',
    name: 'Rust',
    bg: Color(0xFF2A1410),
    accent: Color(0xFFFF5722),
  ),
  _MapOption(
    id: 'sandstone',
    name: 'Sandstone',
    bg: Color(0xFF1F1A0A),
    accent: Color(0xFFFFC107),
  ),
  _MapOption(
    id: 'zone7',
    name: 'Zone 7',
    bg: Color(0xFF0A0A2A),
    accent: Color(0xFF9C27B0),
  ),
];

const _banOrder = ['ct', 't', 'ct', 't', 'ct', 't'];

const _flowFallbackPlayers = [
  _FlowPlayer(
    name: 'xXProGamerXx',
    elo: 1247,
    avatar: 'X',
    isCaptain: true,
    isMe: true,
  ),
  _FlowPlayer(
    name: 'KnifeKing99',
    elo: 1190,
    avatar: 'K',
    isCaptain: false,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'AcePlayer777',
    elo: 1150,
    avatar: 'A',
    isCaptain: false,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'FlashBang4',
    elo: 1280,
    avatar: 'F',
    isCaptain: false,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'HeadshotPro',
    elo: 1410,
    avatar: 'H',
    isCaptain: false,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'RushB_Only',
    elo: 1210,
    avatar: 'R',
    isCaptain: true,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'OneDeag_God',
    elo: 1340,
    avatar: 'O',
    isCaptain: false,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'NadeSpam99',
    elo: 1170,
    avatar: 'N',
    isCaptain: false,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'PeekMaster',
    elo: 1260,
    avatar: 'P',
    isCaptain: false,
    isMe: false,
  ),
  _FlowPlayer(
    name: 'T_SideKing',
    elo: 1200,
    avatar: 'T',
    isCaptain: false,
    isMe: false,
  ),
];

class _Rank {
  const _Rank({
    required this.name,
    required this.color,
    required this.level,
    required this.min,
  });

  final String name;
  final Color color;
  final int level;
  final int min;

  String get badgeAsset => 'assets/icons/level_$level.png';
}

const _ranks = [
  _Rank(name: '1 LVL', color: Color(0xFFD8E0E6), level: 1, min: 0),
  _Rank(name: '2 LVL', color: Color(0xFFE5ECF1), level: 2, min: 400),
  _Rank(name: '3 LVL', color: Color(0xFF3FD56D), level: 3, min: 700),
  _Rank(name: '4 LVL', color: Color(0xFF4BE173), level: 4, min: 1000),
  _Rank(name: '5 LVL', color: Color(0xFF2FA8F3), level: 5, min: 1300),
  _Rank(name: '6 LVL', color: Color(0xFF8B4AE8), level: 6, min: 1600),
  _Rank(name: '7 LVL', color: Color(0xFF9A57F0), level: 7, min: 1900),
  _Rank(name: '8 LVL', color: Color(0xFFFF3C3C), level: 8, min: 2200),
  _Rank(name: '9 LVL', color: Color(0xFFFF4747), level: 9, min: 2500),
  _Rank(name: '10 LVL', color: Color(0xFFF2CF57), level: 10, min: 2800),
];

_Rank _rankForElo(int elo) {
  return _ranks.reversed.firstWhere(
    (rank) => elo >= rank.min,
    orElse: () => _ranks.first,
  );
}

_Rank? _nextRankForElo(int elo) {
  for (var i = 0; i < _ranks.length; i++) {
    if (elo < _ranks[i].min) return _ranks[i];
  }
  return null;
}

class _Friend {
  const _Friend({
    required this.id,
    required this.name,
    required this.elo,
    required this.rank,
    required this.status,
    required this.avatar,
  });

  final String id;
  final String name;
  final int elo;
  final String rank;
  final String status;
  final String avatar;
}

class _IncomingFriendRequest {
  const _IncomingFriendRequest({
    required this.requestId,
    required this.senderId,
    required this.name,
    required this.avatar,
    required this.elo,
  });

  final String requestId;
  final String senderId;
  final String name;
  final String avatar;
  final int elo;
}

class _MatchHistory {
  const _MatchHistory({
    required this.id,
    required this.map,
    required this.result,
    required this.score,
    required this.myKda,
    required this.elo,
    required this.time,
    required this.color,
    required this.duration,
    required this.rating,
    required this.mvp,
  });

  final String id;
  final String map;
  final String result;
  final String score;
  final String myKda;
  final String elo;
  final String time;
  final Color color;
  final String duration;
  final String rating;
  final bool mvp;
}

class _Achievement {
  const _Achievement({
    required this.icon,
    required this.name,
    required this.description,
    required this.done,
    required this.progress,
  });

  final String icon;
  final String name;
  final String description;
  final bool done;
  final int progress;
}

const _achievements = [
  _Achievement(
    icon: '🎯',
    name: 'Снайпер',
    description: '10 матчей с HS% > 50%',
    done: true,
    progress: 100,
  ),
  _Achievement(
    icon: '⚡',
    name: 'Молния',
    description: '5 матчей подряд победа',
    done: true,
    progress: 100,
  ),
  _Achievement(
    icon: '🏆',
    name: 'Золотой',
    description: 'Достигни Золотого ранга',
    done: true,
    progress: 100,
  ),
  _Achievement(
    icon: '💀',
    name: 'Машина убийств',
    description: '50 убийств за 1 сессию',
    done: false,
    progress: 72,
  ),
  _Achievement(
    icon: '👑',
    name: 'Элита',
    description: 'Достигни ранга Элита',
    done: false,
    progress: 31,
  ),
  _Achievement(
    icon: '🔥',
    name: 'В огне',
    description: '10 побед подряд',
    done: false,
    progress: 40,
  ),
];

class _LobbyPlayer {
  _LobbyPlayer({
    required this.name,
    required this.elo,
    required this.avatar,
    required this.isMe,
    required this.ready,
  });

  final String name;
  final int elo;
  final String avatar;
  final bool isMe;
  final bool ready;
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.active, required this.onTap});

  final _MainTab active;
  final ValueChanged<_MainTab> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
      decoration: const BoxDecoration(
        color: Color(0xF7080810),
        border: Border(top: BorderSide(color: Color(0x0DFFFFFF))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _NavItem(
                label: 'Главная',
                icon: Icons.home_filled,
                active: active == _MainTab.home,
                onTap: () => onTap(_MainTab.home),
              ),
              _NavItem(
                label: 'Лобби',
                icon: Icons.groups,
                active: active == _MainTab.lobby,
                onTap: () => onTap(_MainTab.lobby),
              ),
              _NavItem(
                label: 'Друзья',
                icon: Icons.chat_bubble_outline,
                active: active == _MainTab.friends,
                onTap: () => onTap(_MainTab.friends),
              ),
              _NavItem(
                label: 'Профиль',
                icon: Icons.person_outline,
                active: active == _MainTab.profile,
                onTap: () => onTap(_MainTab.profile),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(0xFFE94560) : const Color(0x4DFFFFFF);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: active ? const Color(0x1FE94560) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.letter,
    required this.size,
    required this.color,
    this.online,
  });

  final String letter;
  final double size;
  final Color color;
  final String? online;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.28),
            gradient: LinearGradient(
              colors: [color.withOpacity(0.8), color.withOpacity(0.4)],
            ),
            border: Border.all(color: color.withOpacity(0.3), width: 1.5),
          ),
          child: Center(
            child: Text(
              letter,
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.38,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
        if (online != null)
          Positioned(
            bottom: -1,
            right: -1,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: online == 'online'
                    ? const Color(0xFF4CAF50)
                    : online == 'ingame'
                    ? const Color(0xFFFFD700)
                    : const Color(0xFF555555),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF0A0A12), width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.elo, this.small = false});

  final int elo;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final rank = _rankForElo(elo);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8,
        vertical: small ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: rank.color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LevelBadgeIcon(rank: rank, size: small ? 14 : 16),
          const SizedBox(width: 6),
          Text(
            rank.name,
            style: TextStyle(
              color: rank.color,
              fontSize: small ? 10 : 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LevelBadgeIcon extends StatelessWidget {
  const _LevelBadgeIcon({required this.rank, required this.size});

  final _Rank rank;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        rank.badgeAsset,
        fit: BoxFit.contain,
        alignment: Alignment.center,
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child, this.borderColor});

  final Widget child;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A0A10), Color(0xFF0E0A18)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor ?? const Color(0x0DFFFFFF)),
      ),
      child: child,
    );
  }
}

class _HomeTopActionIcon extends StatelessWidget {
  const _HomeTopActionIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: const Color(0x0FFFFFFF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x141FFFFFF)),
      ),
      child: Icon(icon, color: const Color(0x80FFFFFF), size: 16),
    );
  }
}

class _QuickStatHomeCard extends StatelessWidget {
  const _QuickStatHomeCard({
    required this.iconAsset,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.color,
  });

  final String iconAsset;
  final Color iconColor;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141420),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x0DFFFFFF)),
      ),
      child: Column(
        children: [
          SizedBox(
            width: 15,
            height: 15,
            child: SvgPicture.asset(
              iconAsset,
              colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(color: color, fontSize: 21, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: Color(0x66FFFFFF),
              fontSize: 10,
              letterSpacing: 0.4,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 1),
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.match, this.onTap});

  final _MatchHistory match;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        decoration: BoxDecoration(
          color: const Color(0xFF141420),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: match.color.withOpacity(0.12)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: match.color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: match.color.withOpacity(0.2), width: 1.5),
              ),
              child: Center(
                child: Text(
                  match.result,
                  style: TextStyle(
                    color: match.color,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        match.map.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (match.mvp)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x1AFFD700),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'MVP ★',
                            style: TextStyle(
                              color: Color(0xFFFFD700),
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${match.time} · K/D/A ${match.myKda}',
                    style: const TextStyle(
                      color: Color(0x59FFFFFF),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  match.elo,
                  style: TextStyle(
                    color: match.color,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  match.score,
                  style: const TextStyle(
                    color: Color(0x4DFFFFFF),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentMatchCardNewFormat extends StatelessWidget {
  const _RecentMatchCardNewFormat({
    required this.match,
    required this.mapAsset,
    required this.ctScore,
    required this.tScore,
    required this.kills,
    required this.assists,
    required this.deaths,
    this.onTap,
  });

  final _MatchHistory match;
  final String mapAsset;
  final int ctScore;
  final int tScore;
  final int kills;
  final int assists;
  final int deaths;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isWin = match.result == 'W';
    final statusColor = isWin ? const Color(0xFF34C77B) : const Color(0xFFFF3B30);
    final statusText = isWin ? 'ПОБЕДА' : 'ПОРАЖЕНИЕ';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 288,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12.5),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  mapAsset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF6A4A2A), Color(0xFF241A11)],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.95, 1.0),
                      radius: 1.2,
                      colors: [
                        statusColor.withOpacity(0.16),
                        statusColor.withOpacity(0.04),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0xF2000000), Color(0xCC000000), Color(0x66000000)],
                      stops: [0.0, 0.60, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        statusColor.withOpacity(0.0),
                        statusColor.withOpacity(0.95),
                        statusColor.withOpacity(0.0),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: statusColor.withOpacity(0.35),
                        blurRadius: 6,
                        spreadRadius: 0.3,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: statusColor.withOpacity(0.34)),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '$ctScore - $tScore',
                      maxLines: 1,
                      style: const TextStyle(
                        color: Color(0xFFF1F5FA),
                        fontSize: 28,
                        height: 0.95,
                        letterSpacing: 0.3,
                        fontFamily: 'Roboto Condensed',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      match.time,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0x8CFFFFFF),
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(height: 1, color: const Color(0x14FFFFFF)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: RichText(
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              style: const TextStyle(fontFamily: 'Roboto Condensed'),
                              children: [
                                TextSpan(
                                  text: '$kills/$assists/$deaths',
                                  style: const TextStyle(
                                    color: Color(0xFFF1F5FA),
                                    fontSize: 16,
                                    fontFamily: 'Barlow',
                                    fontWeight: FontWeight.w400,
                                    height: 0.95,
                                  ),
                                ),
                                const TextSpan(
                                  text: '  K/D/A',
                                  style: TextStyle(
                                    color: Color(0x7AFFFFFF),
                                    fontSize: 9,
                                    fontFamily: 'Barlow',
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${match.elo} ELO',
                          maxLines: 1,
                          style: TextStyle(
                            color: match.elo.startsWith('-')
                                ? const Color(0xFFFF6168)
                                : const Color(0xFF63E898),
                            fontSize: 17,
                            fontFamily: 'Barlow',
                            fontWeight: FontWeight.w500,
                            height: 0.95,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeFeedCard extends StatelessWidget {
const _HomeFeedCard({
    required this.imageAsset,
    required this.title,
    required this.subtitle,
    required this.bottomLeft,
    required this.bottomRight,
  });

  final String imageAsset;
  final String title;
  final String subtitle;
  final String bottomLeft;
  final String bottomRight;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 190,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                imageAsset,
                fit: BoxFit.cover,
              ),
            ),
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xF0000000), Color(0x22000000)],
                    stops: [0, 0.88],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, 0.15),
                    radius: 1.0,
                    colors: const [Color(0x00000000), Color(0xA1000000)],
                    stops: [0.52, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              top: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x242982FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x662982FF)),
                ),
                child: const Text(
                  'Обновление',
                  style: TextStyle(
                    color: Color(0xFF6CA6FF),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: 50,
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontFamily: 'Roboto Condensed',
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: 114,
              child: Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xCCFFFFFF),
                  fontSize: 13,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 34,
              child: Container(height: 1, color: const Color(0x14FFFFFF)),
            ),
            Positioned(
              right: 16,
              bottom: 14,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Text(
                    'Читать',
                    style: TextStyle(
                      color: Color(0xFFFF4AA4),
                      fontSize: 15,
                      fontFamily: 'Roboto Condensed',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded, color: Color(0xFFFF4AA4), size: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTournamentCard extends StatelessWidget {
  const _HomeTournamentCard({
    required this.imageAsset,
    required this.badgeText,
    required this.title,
    required this.prizeText,
    required this.prizeSubText,
    required this.meta1,
    required this.meta2,
    required this.ctaText,
    required this.footerText,
  });

  final String imageAsset;
  final String badgeText;
  final String title;
  final String prizeText;
  final String prizeSubText;
  final String meta1;
  final String meta2;
  final String ctaText;
  final String footerText;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 250,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                imageAsset,
                fit: BoxFit.cover,
              ),
            ),
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Color(0xE6000000), Color(0xA6000000), Color(0x33000000)],
                    stops: [0.0, 0.6, 1.0],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0x3DDCA220),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x66DCA220)),
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        color: Color(0xFFFFD050),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontFamily: 'Roboto Condensed',
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        prizeText,
                        style: const TextStyle(
                          color: Color(0xFFFFC92D),
                          fontSize: 13,
                          fontFamily: 'Roboto Condensed',
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        prizeSubText,
                        style: const TextStyle(
                          color: Color(0xB3FFFFFF),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    meta1,
                    style: const TextStyle(
                      color: Color(0xCCFFFFFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta2,
                    style: const TextStyle(
                      color: Color(0xCCFFFFFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66E94560),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          ctaText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      footerText,
                      style: const TextStyle(
                        color: Color(0x80FFFFFF),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeOnlineFriendRow extends StatelessWidget {
  const _HomeOnlineFriendRow({
    required this.avatar,
    required this.name,
    required this.status,
    required this.elo,
  });

  final String avatar;
  final String name;
  final String status;
  final int elo;

  @override
  Widget build(BuildContext context) {
    final statusParts = status.split('•').map((e) => e.trim()).toList();
    final statusTop = statusParts.isNotEmpty ? statusParts.first : status;
    final statusBottom = statusParts.length > 1 ? statusParts[1] : '';
    final statusDotColor = statusTop.contains('игре')
        ? const Color(0xFFFFC107)
        : const Color(0xFF00D26A);

    return Container(
      width: 182,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF101523),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFE94560), Color(0xFFA61E33)]),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  avatar,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 28,
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 2,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: statusDotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF101523), width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 33,
              fontFamily: 'Roboto Condensed',
              fontWeight: FontWeight.w700,
              height: 0.95,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            statusTop,
            style: const TextStyle(
              color: Color(0xCCFFFFFF),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (statusBottom.isNotEmpty)
            Text(
              statusBottom,
              style: const TextStyle(
                color: Color(0xCCFFFFFF),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          const SizedBox(height: 10),
          Container(height: 1, color: const Color(0x14FFFFFF)),
          const SizedBox(height: 10),
          Text(
            '$elo ELO',
            style: const TextStyle(
              color: Color(0xFFFF4AA4),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: Container(
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0x591A0B2A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x40E94560)),
              ),
              child: const Text(
                'Invite',
                style: TextStyle(
                  color: Color(0xFFFF4AA4),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchDetailData {
  _MatchDetailData({
    required this.id,
    required this.map,
    required this.playedAt,
    required this.durationSeconds,
    required this.eloDelta,
    required this.ctScore,
    required this.tScore,
    required this.ctTeamLabel,
    required this.tTeamLabel,
    required this.ct,
    required this.t,
  });

  final String id;
  final String map;
  final DateTime playedAt;
  final int durationSeconds;
  final int eloDelta;
  final int ctScore;
  final int tScore;
  final String ctTeamLabel;
  final String tTeamLabel;
  final List<_MatchParticipant> ct;
  final List<_MatchParticipant> t;
}

class _MatchParticipant {
  _MatchParticipant({
    required this.profileId,
    required this.username,
    required this.teamSide,
    required this.kills,
    required this.deaths,
    required this.assists,
    required this.adr,
    required this.rating,
    required this.isMvp,
    required this.result,
    required this.isMe,
  });

  final String profileId;
  final String username;
  final String teamSide;
  final int kills;
  final int deaths;
  final int assists;
  final double adr;
  final double rating;
  final bool isMvp;
  final String result;
  final bool isMe;
}

class _ParsedPlayer {
  const _ParsedPlayer({
    required this.username,
    required this.kills,
    required this.deaths,
    required this.assists,
    required this.points,
    required this.side,
  });

  final String username;
  final int kills;
  final int deaths;
  final int assists;
  final int points;
  final String side;
}

class _ParsedMatch {
  const _ParsedMatch({
    required this.players,
    required this.ctScore,
    required this.tScore,
  });

  final List<_ParsedPlayer> players;
  final int ctScore;
  final int tScore;
}

class _MatchDetailSheet extends StatefulWidget {
  const _MatchDetailSheet({required this.matchId, required this.loader});

  final String matchId;
  final Future<_MatchDetailData> Function(String) loader;

  @override
  State<_MatchDetailSheet> createState() => _MatchDetailSheetState();
}

class _MatchDetailSheetState extends State<_MatchDetailSheet> {
  _MatchDetailData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.loader(widget.matchId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Ошибка загрузки матча';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.6,
      maxChildSize: 0.98,
      builder: (context, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF0A0A12),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFFE94560)),
                )
              : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        style: const TextStyle(color: Color(0x80FFFFFF)),
                      ),
                      const SizedBox(height: 8),
                      _MiniButton(label: 'Повторить', onPressed: _load),
                    ],
                  ),
                )
              : _MatchDetailContent(data: _data!, controller: controller),
        );
      },
    );
  }
}

class _MatchDetailContent extends StatefulWidget {
  const _MatchDetailContent({required this.data, required this.controller});

  final _MatchDetailData data;
  final ScrollController controller;

  @override
  State<_MatchDetailContent> createState() => _MatchDetailContentState();
}

class _MatchDetailContentState extends State<_MatchDetailContent> {
  String _tab = 'score';

  String get _durationText {
    final minutes = widget.data.durationSeconds ~/ 60;
    final seconds = widget.data.durationSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get _playedAtText {
    final local = widget.data.playedAt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day.$month ${local.year} · $hour:$minute';
  }

  String get _metaTopText {
    final playedAt = _playedAtText;
    if (widget.data.durationSeconds <= 0) {
      return playedAt;
    }
    return '$playedAt · $_durationText';
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final allPlayers = [...data.ct, ...data.t];
    final sortedPlayers = [...allPlayers]
      ..sort((a, b) => b.rating.compareTo(a.rating));
    final mvp = allPlayers.isEmpty
        ? null
        : allPlayers.reduce((a, b) => a.rating >= b.rating ? a : b);
    final me = allPlayers.where((p) => p.isMe).toList();
    final mySide = me.isNotEmpty ? me.first.teamSide : null;
    final myResultRaw = me.isNotEmpty ? me.first.result.toUpperCase() : '';
    final bool? isWin = switch (myResultRaw) {
      'W' => true,
      'L' => false,
      _ => mySide == null
          ? null
          : (mySide == 'ct'
                ? (data.ctScore == data.tScore
                      ? null
                      : data.ctScore > data.tScore)
                : (data.ctScore == data.tScore
                      ? null
                      : data.tScore > data.ctScore)),
    };

    return ListView(
      controller: widget.controller,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      children: [
        Row(
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF141420),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x0FFFFFFF)),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Navigator.of(context).pop(),
                    child: const Center(
                      child: Icon(
                        Icons.arrow_back,
                        size: 16,
                        color: Color(0x59FFFFFF),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.map.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    _metaTopText,
                    style: const TextStyle(
                      color: Color(0x66FFFFFF),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            if (isWin != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: (isWin
                          ? const Color(0xFF34C77B)
                          : const Color(0xFFE94560))
                      .withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (isWin
                            ? const Color(0xFF34C77B)
                            : const Color(0xFFE94560))
                        .withOpacity(0.3),
                  ),
                ),
                child: Text(
                  isWin ? 'ПОБЕДА' : 'ПОРАЖЕНИЕ',
                  style: TextStyle(
                    color: isWin
                        ? const Color(0xFF34C77B)
                        : const Color(0xFFE94560),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          decoration: BoxDecoration(
            color: const Color(0xFF141420),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x0DFFFFFF)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ScoreSide(
                label: data.ctTeamLabel,
                score: data.ctScore,
                color: const Color(0xFF64A0FF),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 18),
                child: Text(':', style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 20)),
              ),
              _ScoreSide(
                label: data.tTeamLabel,
                score: data.tScore,
                color: const Color(0xFFFFA032),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (mvp != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1A1200), Color(0xFF0E0E00)],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x40F5C842)),
            ),
            child: Row(
              children: [
                const Text('👑', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MVP МАТЧА',
                        style: TextStyle(
                          color: Color(0xFFFFD700),
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.6,
                        ),
                      ),
                      Text(
                        mvp.username,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  mvp.rating.toStringAsFixed(2),
                  style: const TextStyle(
                    color: Color(0xFFFFD700),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        if (mvp != null) const SizedBox(height: 12),
        if (me.isNotEmpty)
          Row(
            children: [
              _MiniStat(
                label: 'K/D/A',
                value: '${me.first.kills}/${me.first.deaths}/${me.first.assists}',
              ),
              const SizedBox(width: 8),
              _MiniStat(label: 'ADR', value: me.first.adr.toStringAsFixed(0)),
              const SizedBox(width: 8),
              _MiniStat(
                label: 'Рейт.',
                value: me.first.rating.toStringAsFixed(2),
                valueColor: _matchRtColor(me.first.rating),
              ),
            ],
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0xFF12121F),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: _DetailTab(
                  label: 'СЧЁТ',
                  active: _tab == 'score',
                  onTap: () => setState(() => _tab = 'score'),
                ),
              ),
              Expanded(
                child: _DetailTab(
                  label: 'СТАТИСТИКА',
                  active: _tab == 'stats',
                  onTap: () => setState(() => _tab = 'stats'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_tab == 'score') ...[
          _TeamTable(
            title: data.ctTeamLabel,
            players: data.ct,
            color: const Color(0xFF64A0FF),
          ),
          const SizedBox(height: 12),
          _TeamTable(
            title: data.tTeamLabel,
            players: data.t,
            color: const Color(0xFFFFA032),
          ),
        ] else ...[
          ...sortedPlayers.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PlayerStatsCard(
                rankLabel: '#${entry.key + 1}',
                player: entry.value,
                isMvp: mvp == entry.value,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ScoreSide extends StatelessWidget {
  const _ScoreSide({
    required this.label,
    required this.score,
    required this.color,
  });

  final String label;
  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(color: color.withOpacity(0.8), fontSize: 11),
        ),
        const SizedBox(height: 4),
        Text(
          score.toString(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

Color _matchRtColor(double rating) {
  if (rating < 0.80) return const Color(0xFFE35D5D);
  if (rating < 1.00) return const Color(0xFFE3BE59);
  if (rating < 1.15) return const Color(0xFFD8DCE8);
  if (rating < 1.40) return const Color(0xFF63D78E);
  return const Color(0xFF34E57D);
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0x0DFFFFFF)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: valueColor ?? Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamTable extends StatelessWidget {
  const _TeamTable({
    required this.title,
    required this.players,
    required this.color,
  });

  final String title;
  final List<_MatchParticipant> players;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const statWidth = 24.0;
    const statGap = 8.0;
    const ratingWidth = 38.0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x1AFFFFFF)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color.withOpacity(0.75),
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                    letterSpacing: 2,
                  ),
                ),
              ),
              const SizedBox(
                width: statWidth,
                child: Text(
                  'K',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 11),
                ),
              ),
              const SizedBox(width: statGap),
              const SizedBox(
                width: statWidth,
                child: Text(
                  'D',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 11),
                ),
              ),
              const SizedBox(width: statGap),
              const SizedBox(
                width: statWidth,
                child: Text(
                  'A',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 11),
                ),
              ),
              const SizedBox(width: statGap),
              const SizedBox(
                width: ratingWidth,
                child: Text(
                  'Рейт.',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...players.map((p) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 7),
              decoration: BoxDecoration(
                color: p.isMe ? const Color(0x08E94560) : Colors.transparent,
                border: const Border(
                  bottom: BorderSide(color: Color(0x1AFFFFFF), width: 1),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      p.username.isEmpty ? '?' : p.username[0].toUpperCase(),
                      style: TextStyle(
                        color: color,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: RichText(
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        style: TextStyle(
                          color: p.isMe ? Colors.white : const Color(0xB3FFFFFF),
                          fontWeight: p.isMe ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 12,
                        ),
                        children: [
                          TextSpan(text: p.username),
                          if (p.isMvp)
                            const TextSpan(
                              text: ' MVP★',
                              style: TextStyle(
                                color: Color(0xFFFFD700),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: statWidth,
                    child: Text(
                      p.kills.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF34C77B),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: statGap),
                  SizedBox(
                    width: statWidth,
                    child: Text(
                      p.deaths.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFE94560),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: statGap),
                  SizedBox(
                    width: statWidth,
                    child: Text(
                      p.assists.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF64A0FF),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: statGap),
                  SizedBox(
                    width: ratingWidth,
                    child: Text(
                      p.rating.toStringAsFixed(2),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: _matchRtColor(p.rating),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _DetailTab extends StatelessWidget {
  const _DetailTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          gradient: active
              ? const LinearGradient(colors: [Color(0xFFE94560), Color(0xFFA61E33)])
              : null,
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : const Color(0x73FFFFFF),
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerStatsCard extends StatelessWidget {
  const _PlayerStatsCard({
    required this.rankLabel,
    required this.player,
    required this.isMvp,
  });

  final String rankLabel;
  final _MatchParticipant player;
  final bool isMvp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: player.isMe ? const Color(0x0FE94560) : const Color(0xFF141420),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: player.isMe ? const Color(0x33E94560) : const Color(0x0DFFFFFF),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  rankLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0x59FFFFFF),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Text(
                      player.username,
                      style: TextStyle(
                        color: player.isMe ? const Color(0xFFE94560) : Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (isMvp)
                      const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Text('👑 MVP', style: TextStyle(color: Color(0xFFFFD700), fontSize: 10)),
                      ),
                  ],
                ),
              ),
              Text(
                player.rating.toStringAsFixed(2),
                style: TextStyle(
                  color: _matchRtColor(player.rating),
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _MiniStat(label: 'K', value: player.kills.toString()),
              const SizedBox(width: 6),
              _MiniStat(label: 'D', value: player.deaths.toString()),
              const SizedBox(width: 6),
              _MiniStat(label: 'A', value: player.assists.toString()),
              const SizedBox(width: 6),
              _MiniStat(label: 'ADR', value: player.adr.toStringAsFixed(0)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                  )
                : null,
            color: active ? null : const Color(0xFF111111),
            borderRadius: BorderRadius.circular(12),
            border: active ? null : Border.all(color: const Color(0x141FFFFFF)),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : const Color(0x66FFFFFF),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LobbyPlayerCard extends StatelessWidget {
  const _LobbyPlayerCard({
    required this.player,
    required this.onReadyToggle,
    required this.myReady,
    required this.onRemove,
  });

  final _LobbyPlayer player;
  final VoidCallback? onReadyToggle;
  final bool myReady;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: player.isMe
              ? const Color(0x33E94560)
              : const Color(0x0DFFFFFF),
        ),
      ),
      child: Row(
        children: [
          _Avatar(
            letter: player.avatar,
            size: 38,
            color: player.isMe
                ? const Color(0xFFE94560)
                : const Color(0xFF4A90E2),
            online: 'online',
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player.isMe ? '${player.name} (ты)' : player.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _RankBadge(elo: player.elo, small: true),
                    const SizedBox(width: 6),
                    Text(
                      '${player.elo} ELO',
                      style: const TextStyle(
                        color: Color(0x4DFFFFFF),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (player.isMe)
            _MiniButton(
              label: myReady ? 'Готов ✓' : 'Готов?',
              onPressed: onReadyToggle ?? () {},
              style: myReady
                  ? const _MiniButtonStyle(
                      color: Color(0x1A4CAF50),
                      border: Color(0x334CAF50),
                      text: Color(0xFF4CAF50),
                    )
                  : const _MiniButtonStyle(
                      color: Color(0x0DFFFFFF),
                      border: Color(0x1AFFFFFF),
                      text: Color(0x80FFFFFF),
                    ),
            )
          else
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: player.ready
                        ? const Color(0x1A4CAF50)
                        : const Color(0x1AFFA032),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: player.ready
                          ? const Color(0x334CAF50)
                          : const Color(0x33FFA032),
                    ),
                  ),
                  child: Text(
                    player.ready ? 'Готов' : 'Ждём...',
                    style: TextStyle(
                      color: player.ready
                          ? const Color(0xFF4CAF50)
                          : const Color(0xFFFFA032),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (onRemove != null)
                  GestureDetector(
                    onTap: onRemove,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: const Color(0x1AE94560),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0x33E94560)),
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Color(0xFFE94560),
                        size: 16,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _EmptySlotCard extends StatelessWidget {
  const _EmptySlotCard({required this.onInvite});

  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onInvite,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0x050FFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: const Color(0x1AFFFFFF),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.add, color: Color(0xFFE94560)),
            SizedBox(width: 8),
            Text(
              'Пригласить игрока',
              style: TextStyle(color: Color(0x59FFFFFF), fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniButtonStyle {
  const _MiniButtonStyle({
    required this.color,
    required this.border,
    required this.text,
  });

  final Color color;
  final Color border;
  final Color text;
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.label, this.onPressed, this.style});

  final String label;
  final VoidCallback? onPressed;
  final _MiniButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    final resolved =
        style ??
        const _MiniButtonStyle(
          color: Color(0x1AE94560),
          border: Color(0x33E94560),
          text: Color(0xFFE94560),
        );
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: resolved.color,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: resolved.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: resolved.text,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _TabSwitch extends StatelessWidget {
  const _TabSwitch({
    required this.active,
    required this.tabs,
    required this.onChanged,
  });

  final String active;
  final Map<String, String> tabs;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final entries = tabs.entries.toList(growable: false);
    final activeIndex = entries.indexWhere((entry) => entry.key == active);
    final safeIndex = activeIndex < 0 ? 0 : activeIndex;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = constraints.maxWidth / entries.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                left: itemWidth * safeIndex,
                top: 0,
                bottom: 0,
                width: itemWidth,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFE94560), Color(0xFFA61E33)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55E94560),
                        blurRadius: 10,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: entries.map((entry) {
                  final isActive = entry.key == active;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(entry.key),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        alignment: Alignment.center,
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          style: TextStyle(
                            color: isActive ? Colors.white : const Color(0x66FFFFFF),
                            fontSize: isActive ? 11.4 : 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                          child: Text(entry.value, textAlign: TextAlign.center),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({required this.friend, this.onInviteToLobby});

  final _Friend friend;
  final VoidCallback? onInviteToLobby;

  @override
  Widget build(BuildContext context) {
    final statusLabel = {
      'online': 'Онлайн',
      'ingame': 'В матче',
      'offline': 'Офлайн',
    }[friend.status];
    final statusColor = {
      'online': const Color(0xFF4CAF50),
      'ingame': const Color(0xFFFFD700),
      'offline': const Color(0xFF555555),
    }[friend.status];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x0DFFFFFF))),
      ),
      child: Row(
        children: [
          _Avatar(
            letter: friend.avatar,
            size: 44,
            color: const Color(0xFF4A90E2),
            online: friend.status,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel ?? '',
                      style: TextStyle(color: statusColor, fontSize: 12),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      '·',
                      style: TextStyle(color: Color(0x4DFFFFFF), fontSize: 12),
                    ),
                    const SizedBox(width: 6),
                    _RankBadge(elo: friend.elo, small: true),
                  ],
                ),
              ],
            ),
          ),
          Row(
            children: [
              if (friend.status == 'online')
                _MiniButton(label: 'В лобби', onPressed: onInviteToLobby),
              const SizedBox(width: 8),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFF111111),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x141FFFFFF)),
                ),
                child: const Icon(
                  Icons.chat_bubble_outline,
                  color: Color(0x4DFFFFFF),
                  size: 16,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingRequestCard extends StatelessWidget {
  const _PendingRequestCard({
    required this.name,
    required this.avatar,
    required this.elo,
    required this.onAccept,
    required this.onReject,
  });

  final String name;
  final String avatar;
  final int elo;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x0DFFFFFF)),
      ),
      child: Row(
        children: [
          _Avatar(letter: avatar, size: 40, color: const Color(0xFF9C27B0)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                _RankBadge(elo: elo, small: true),
              ],
            ),
          ),
          Row(
            children: [
              GestureDetector(
                onTap: onAccept,
                child: const _ActionChip(label: '✓', color: Color(0xFF4CAF50)),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onReject,
                child: const _ActionChip(label: '✕', color: Color(0xFFE94560)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _QuickStat extends StatelessWidget {
  const _QuickStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border: Border(right: BorderSide(color: Color(0x0DFFFFFF))),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Color(0x59FFFFFF), fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: Text(
              label,
              style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11.5),
              maxLines: 1,
              overflow: TextOverflow.visible,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WinrateRingPainter extends CustomPainter {
  _WinrateRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final progressPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    final sweep = 2 * pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      sweep,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _WinrateRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class _StatGridCard extends StatelessWidget {
  const _StatGridCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x0DFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0x59FFFFFF),
              fontSize: 11,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementCard extends StatelessWidget {
  const _AchievementCard({required this.achievement});

  final _Achievement achievement;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: achievement.done
              ? const Color(0x33FFD700)
              : const Color(0x0DFFFFFF),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: achievement.done
                  ? const Color(0x1AFFD700)
                  : const Color(0x0DFFFFFF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                achievement.icon,
                style: const TextStyle(fontSize: 22),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  achievement.name,
                  style: TextStyle(
                    color: achievement.done
                        ? const Color(0xFFFFD700)
                        : Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  achievement.description,
                  style: const TextStyle(
                    color: Color(0x59FFFFFF),
                    fontSize: 12,
                  ),
                ),
                if (!achievement.done) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: achievement.progress / 100,
                      minHeight: 4,
                      backgroundColor: const Color(0x0FFFFFFF),
                      valueColor: const AlwaysStoppedAnimation(
                        Color(0xFFE94560),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (achievement.done)
            const Text('✓', style: TextStyle(color: Color(0xFFFFD700)))
          else
            Text(
              '${achievement.progress}%',
              style: const TextStyle(color: Color(0x4DFFFFFF), fontSize: 12),
            ),
        ],
      ),
    );
  }
}
