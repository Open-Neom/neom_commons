import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:neom_core/domain/model/neom/neom_session_post_data.dart';
import 'package:sint/sint.dart';

/// Exclusive, verified Cámara Neom Session Post Card rendered both:
/// 1. As the live preview inside Cámara Neom's "Compartir tu sesión" composer,
/// 2. As a rich achievement card in the Cyberneom Timeline (`PostType.neomSession`).
///
/// Regular text posts cannot forge this format; every metric (duration, Hz,
/// nearest musical note, binaural beat, Propiarmonía OM count & harmony,
/// coherence, breath cycles, sound layers, and unlocked achievements) is
/// captured directly from the practitioner's live session.
class NeomSessionPostCard extends StatelessWidget {
  final NeomSessionPostData data;
  final bool compactPreview;
  final VoidCallback? onTuneTap;

  const NeomSessionPostCard({
    super.key,
    required this.data,
    this.compactPreview = false,
    this.onTuneTap,
  });

  @override
  Widget build(BuildContext context) {
    final isEs = (Sint.locale?.languageCode ?? 'es') == 'es';
    final primary = Color(data.primaryColorValue);
    final glow = Color(data.glowColorValue);
    final pad = compactPreview ? 12.0 : 15.0;

    return Container(
      key: const ValueKey('neom-session-post-card'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF0E1326), primary, 0.22)!,
            const Color(0xFF0A0D1A),
            Color.lerp(const Color(0xFF0A0D1A), glow, 0.10)!,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: glow.withValues(alpha: 0.42),
          width: 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.18),
            blurRadius: 20,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── 1. Verified Session Header + Symbol Orb ──
            Row(
              children: [
                _SessionSymbolOrb(
                  glyph: data.symbolGlyph,
                  primary: primary,
                  glow: glow,
                  size: compactPreview ? 40 : 46,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isEs ? 'Sesión Cámara Neom' : 'Neom Chamber Session',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: compactPreview ? 13.5 : 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: glow.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: glow.withValues(alpha: 0.48),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.verified_rounded,
                                  size: 11,
                                  color: glow,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  isEs ? 'VERIFICADA' : 'VERIFIED',
                                  style: TextStyle(
                                    color: glow,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          NeomSessionPostData.neuroStateLabel(
                            data.neuroState,
                            isEs: isEs,
                          ),
                          if (data.visualScene.isNotEmpty) data.visualScene,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            SizedBox(height: compactPreview ? 10 : 12),

            // ── 2. Hero Telemetry Grid (Duration · Frequency & Note · Beat & Coherence) ──
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    icon: Icons.timer_outlined,
                    accent: const Color(0xFF64B5F6),
                    label: isEs ? 'DURACIÓN' : 'DURATION',
                    value: data.formattedDuration,
                    sub: data.hasBreathTelemetry
                        ? '${data.detectedBreathRpm.toStringAsFixed(1)} rpm'
                        : data.breathCycles > 0
                        ? (isEs
                              ? '${data.breathCycles} resp.'
                              : '${data.breathCycles} breaths')
                        : (isEs ? 'Práctica viva' : 'Live session'),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.waves_rounded,
                    accent: glow,
                    label: isEs ? 'FRECUENCIA' : 'FREQUENCY',
                    value: '${data.formattedFrequency} Hz',
                    sub: data.musicalNote.isNotEmpty
                        ? '♪ ${data.musicalNote}'
                        : (isEs ? 'Tono raíz' : 'Root tone'),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.auto_graph_rounded,
                    accent: const Color(0xFFCE93D8),
                    label: data.beatHz > 0
                        ? (isEs ? 'BINAURAL' : 'BINAURAL')
                        : (isEs ? 'COHERENCIA' : 'COHERENCE'),
                    value: data.beatHz > 0
                        ? 'Δ ${data.formattedBeat} Hz'
                        : '${data.coherencePercent}%',
                    sub: data.beatHz > 0 && data.coherencePercent > 0
                        ? '${data.coherencePercent}% ${isEs ? 'coherencia' : 'coherence'}'
                        : (isEs ? 'Tono puro' : 'Pure tone'),
                  ),
                ),
              ],
            ),

            // ── 3. Propiarmonía / OM Chant Highlight Strip ──
            if (data.hasOmming) ...[
              const SizedBox(height: 9),
              Container(
                key: const ValueKey('neom-session-omming-strip'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF00E676).withValues(alpha: 0.16),
                      const Color(0xFF5CE1E6).withValues(alpha: 0.10),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF00E676).withValues(alpha: 0.42),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'ॐ',
                          style: TextStyle(
                            color: Color(0xFF69F0AE),
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            data.omCount > 0
                                ? (isEs
                                      ? '${data.omCount} ${data.omCount == 1 ? 'canto OM' : 'cantos OM'} · ${data.formattedOmmingTime} (${data.ommingPercent}%)'
                                      : '${data.omCount} OM ${data.omCount == 1 ? 'chant' : 'chants'} · ${data.formattedOmmingTime} (${data.ommingPercent}%)')
                                : (isEs
                                      ? 'Propiarmonía · ${data.formattedOmmingTime} (${data.ommingPercent}%)'
                                      : 'Propiarmonía · ${data.formattedOmmingTime} (${data.ommingPercent}%)'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (data.vocalHarmonyPercent > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E676)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${data.vocalHarmonyPercent}% ${isEs ? 'armonía' : 'harmony'}',
                              style: const TextStyle(
                                color: Color(0xFF69F0AE),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (data.ommingPercent > 0) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (data.ommingPercent / 100.0).clamp(0.06, 1.0),
                          minHeight: 4,
                          backgroundColor: Colors.white12,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF69F0AE),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // ── 3b. Measured Breathing Rate Telemetry Strip ──
            if (data.hasBreathTelemetry) ...[
              const SizedBox(height: 8),
              Container(
                key: const ValueKey('neom-session-breath-strip'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF4FC3F7).withValues(alpha: 0.14),
                      const Color(0xFF80DEEA).withValues(alpha: 0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF4FC3F7).withValues(alpha: 0.38),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.air_rounded,
                      color: Color(0xFF4FC3F7),
                      size: 16,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        data.detectedBreathCount > 0
                            ? (isEs
                                  ? 'Respiración · ${data.detectedBreathRpm.toStringAsFixed(1)} resp/min (${data.detectedBreathCount} ciclos)'
                                  : 'Breathing · ${data.detectedBreathRpm.toStringAsFixed(1)} bpm (${data.detectedBreathCount} cycles)')
                            : (isEs
                                  ? 'Respiración · ${data.detectedBreathRpm.toStringAsFixed(1)} resp/min'
                                  : 'Breathing · ${data.detectedBreathRpm.toStringAsFixed(1)} breaths/min'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (data.breathSensorSource.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4FC3F7).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          switch (data.breathSensorSource) {
                            'webcam' => isEs ? 'Cámara' : 'Camera',
                            'mic+webcam' => isEs ? 'Mic + Cám' : 'Mic + Cam',
                            _ => 'Mic',
                          },
                          style: const TextStyle(
                            color: Color(0xFF81D4FA),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // ── 4. Active Sound Layers Strip ──
            if (data.soundLayers.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (final layer in data.soundLayers)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.graphic_eq_rounded,
                            size: 11,
                            color: glow.withValues(alpha: 0.85),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            layer,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],

            // ── 5. Unlocked Session Achievements / Logros ──
            if (data.achievements.isNotEmpty) ...[
              const SizedBox(height: 9),
              Wrap(
                key: const ValueKey('neom-session-achievements'),
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final badgeId in data.achievements)
                    _AchievementBadge(
                      label: NeomSessionPostData.achievementLabel(
                        badgeId,
                        isEs: isEs,
                      ),
                      accent: _badgeColor(badgeId),
                      icon: _badgeIcon(badgeId),
                    ),
                ],
              ),
            ],

            // ── 6. Practitioner's Feeling + Personal Session Note ──
            if (data.feelingAfter.isNotEmpty || data.note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.32),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (data.feelingAfter.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: data.note.isNotEmpty ? 5 : 0,
                        ),
                        child: Text(
                          data.feelingAfter,
                          style: TextStyle(
                            color: glow,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (data.note.isNotEmpty)
                      Text(
                        data.note,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // ── 7. Interactive Community CTA (Timeline only) ──
            if (onTuneTap != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: InkWell(
                  key: const ValueKey('neom-session-tune-cta'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: onTuneTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: glow.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: glow.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.waves_rounded, size: 14, color: glow),
                        const SizedBox(width: 5),
                        Text(
                          data.hasFullTemplate
                              ? (isEs
                                    ? 'Sintonizar sesión · ${data.formattedFrequency} Hz →'
                                    : 'Tune session · ${data.formattedFrequency} Hz →')
                              : (isEs
                                    ? 'Sintonizar ${data.formattedFrequency} Hz →'
                                    : 'Tune ${data.formattedFrequency} Hz →'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static Color _badgeColor(String id) => switch (id) {
    'om_master' || 'om_voice' || 'harmonic_voice' => const Color(0xFF69F0AE),
    'sacred_marathon' || 'deep_practice' => const Color(0xFFFFD54F),
    'deep_coherence' => const Color(0xFF64FFDA),
    'conscious_breath' => const Color(0xFF4FC3F7),
    'sound_architect' => const Color(0xFFCE93D8),
    'sacred_tuning' => const Color(0xFFFFB74D),
    _ => const Color(0xFF80D8FF),
  };

  static IconData _badgeIcon(String id) => switch (id) {
    'om_master' || 'om_voice' => Icons.self_improvement_rounded,
    'harmonic_voice' => Icons.graphic_eq_rounded,
    'sacred_marathon' || 'deep_practice' => Icons.workspace_premium_rounded,
    'deep_coherence' => Icons.bolt_rounded,
    'conscious_breath' => Icons.air_rounded,
    'sound_architect' => Icons.layers_rounded,
    'sacred_tuning' => Icons.music_note_rounded,
    _ => Icons.auto_awesome_rounded,
  };
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final String sub;

  const _MetricTile({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accent.withValues(alpha: 0.85),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontFamily: 'Courier',
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementBadge extends StatelessWidget {
  final String label;
  final Color accent;
  final IconData icon;

  const _AchievementBadge({
    required this.label,
    required this.accent,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.48)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionSymbolOrb extends StatelessWidget {
  final String glyph;
  final Color primary;
  final Color glow;
  final double size;

  const _SessionSymbolOrb({
    required this.glyph,
    required this.primary,
    required this.glow,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            glow.withValues(alpha: 0.32),
            primary.withValues(alpha: 0.22),
            Colors.black.withValues(alpha: 0.55),
          ],
        ),
        border: Border.all(color: glow.withValues(alpha: 0.65), width: 1.2),
        boxShadow: [
          BoxShadow(color: glow.withValues(alpha: 0.28), blurRadius: 12),
        ],
      ),
      child: glyph == '👁'
          ? CustomPaint(
              size: Size.square(size * 0.58),
              painter: _SessionEyePainter(color: Colors.white, glow: glow),
            )
          : Text(
              glyph,
              style: TextStyle(
                color: Colors.white,
                fontSize: glyph.length > 2 ? size * 0.30 : size * 0.46,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
    );
  }
}

class _SessionEyePainter extends CustomPainter {
  final Color color;
  final Color glow;
  const _SessionEyePainter({required this.color, required this.glow});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final hw = size.width * 0.48;
    final hh = size.height * 0.28;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    final path = Path()
      ..moveTo(-hw, 0)
      ..quadraticBezierTo(0, -hh * 1.42, hw, 0)
      ..quadraticBezierTo(0, hh * 1.42, -hw, 0)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = glow.withValues(alpha: 0.5)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = color,
    );
    canvas.drawCircle(
      Offset.zero,
      hh * 0.68,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = glow,
    );
    canvas.drawCircle(Offset.zero, hh * 0.30, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SessionEyePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.glow != glow;
}
