import 'package:flutter/material.dart';

import '../../services/announcement_service.dart';
import '../../theme/floz_theme.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

Future<void> showFlozAnnouncementSheet(
  BuildContext context, {
  required ServiceAnnouncement announcement,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Закрыть',
    barrierColor: const Color(0xB8020504),
    transitionDuration: const Duration(milliseconds: 260),
    transitionBuilder: (_, anim, __, child) {
      final c = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      );
      return FadeTransition(
        opacity: c,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(c),
          child: RepaintBoundary(child: child),
        ),
      );
    },
    pageBuilder: (ctx, _, __) {
      final isCrit = announcement.severity == 'critical';
      final isWarn = announcement.severity == 'warn';
      final accent = isCrit
          ? FlozColors.coral
          : isWarn
              ? FlozColors.amber
              : FlozColors.mint;
      final icon = isCrit
          ? Icons.error_outline_rounded
          : isWarn
              ? Icons.build_rounded
              : Icons.notifications_active_rounded;
      final badgeText = isCrit
          ? 'Срочно'
          : isWarn
              ? 'Техработы'
              : 'Уведомление';
      final dt = announcement.createdAt;
      final timeStr = dt.year > 2020
          ? '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')} · ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
          : '';

      return Center(
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: LiquidGlass(
                borderRadius: 28,
                enableBlur: false,
                shadow: false,
                tint: const Color(0xF214211C),
                tintBottom: const Color(0xFA090F0C),
                rimColor: accent.withValues(alpha: 0.42),
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent.withValues(alpha: 0.16),
                        border: Border.all(color: accent.withValues(alpha: 0.55)),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, size: 27, color: accent),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: accent.withValues(alpha: 0.35)),
                      ),
                      child: Text(
                        timeStr.isNotEmpty ? '$badgeText · $timeStr' : badgeText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Text(
                      announcement.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      announcement.body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: FlozColors.secondary,
                        height: 1.42,
                      ),
                    ),
                    const SizedBox(height: 20),
                    PressScale(
                      scale: 0.96,
                      onTap: () => Navigator.of(ctx).pop(),
                      child: Container(
                        width: double.infinity,
                        height: 46,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'Понятно',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF041320),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
