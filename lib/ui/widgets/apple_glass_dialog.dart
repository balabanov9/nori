import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/floz_theme.dart';
import 'press_scale.dart';

const kUnofficialNoticeKey = 'nori_welcome_notice_v1_seen';

/// Resets the one-time welcome notice so it can be previewed again (Developer Mode).
Future<void> resetUnofficialNotice() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(kUnofficialNoticeKey);
}

/// Apple iOS 26 Liquid Glass alert dialog styled in Nori's Deep Sapphire & Ice Cyan palette.
/// Features 32px rounded corners, frosted glass refraction, bright specular rim,
/// left-aligned bold title + crisp body copy, and side-by-side pill action buttons.
Future<T?> showFlozAppleDialog<T>({
  required BuildContext context,
  required String title,
  required String message,
  required String primaryLabel,
  required T primaryValue,
  String? secondaryLabel,
  T? secondaryValue,
  bool primaryDestructive = false,
  bool barrierDismissible = true,
  Widget? leading,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Закрыть',
    barrierColor: const Color(0xA603060C),
    transitionDuration: const Duration(milliseconds: 240),
    transitionBuilder: (_, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
          child: RepaintBoundary(child: child),
        ),
      );
    },
    pageBuilder: (ctx, _, _) => SafeArea(
      child: Center(
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 332),
              child: FlozAppleGlassCard(
                title: title,
                message: message,
                leading: leading,
                primaryLabel: primaryLabel,
                onPrimary: () => Navigator.of(ctx).pop(primaryValue),
                secondaryLabel: secondaryLabel,
                onSecondary: secondaryLabel == null
                    ? null
                    : () => Navigator.of(ctx).pop(secondaryValue),
                primaryDestructive: primaryDestructive,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class FlozAppleGlassCard extends StatelessWidget {
  const FlozAppleGlassCard({
    super.key,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.primaryDestructive = false,
    this.leading,
  });

  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool primaryDestructive;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final primaryColors = primaryDestructive
        ? const [Color(0xFFF46D80), Color(0xFFBE2E45)]
        : const [Color(0xFF38BDF8), Color(0xFF0284C7)];
    final primaryGlow = primaryDestructive
        ? const Color(0x4DF46D80)
        : const Color(0x5238BDF8);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: const [
          BoxShadow(
            color: Color(0x70000000),
            blurRadius: 36,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xD9192B44),
                  Color(0xEB0B1524),
                ],
              ),
              border: Border.all(
                color: const Color(0x55CFEAFF),
                width: 0.9,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(height: 12),
                ],
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13.8,
                    height: 1.42,
                    color: Color(0xFFC6D8EE),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (secondaryLabel != null) ...[
                      Expanded(
                        child: PressScale(
                          scale: 0.955,
                          onTap: onSecondary,
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x28FFFFFF),
                                  Color(0x14FFFFFF),
                                ],
                              ),
                              border: Border.all(
                                color: const Color(0x3DFFFFFF),
                                width: 0.9,
                              ),
                            ),
                            child: Text(
                              secondaryLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: PressScale(
                        scale: 0.955,
                        onTap: onPrimary,
                        child: Container(
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: primaryColors,
                            ),
                            border: Border.all(
                              color: const Color(0x55FFFFFF),
                              width: 0.9,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: primaryGlow,
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Text(
                            primaryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the one-time Nori open-source welcome dialog in Apple iOS 26 sapphire glass style.
Future<void> maybeShowUnofficialNotice(
  BuildContext context, {
  required VoidCallback onOpenAbout,
  bool force = false,
}) async {
  final prefs = await SharedPreferences.getInstance();
  if (!force && prefs.getBool(kUnofficialNoticeKey) == true) return;
  if (!context.mounted) return;

  final action = await showFlozAppleDialog<String>(
    context: context,
    title: 'Добро пожаловать в Nori',
    message:
        'Независимый open-source VPN-клиент на базе Xray-core. Не связан с официальными приложениями сторонних сервисов; распространяется под лицензией MIT.',
    secondaryLabel: 'О проекте',
    secondaryValue: 'about',
    primaryLabel: 'Начать',
    primaryValue: 'ok',
    barrierDismissible: true,
    leading: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: FlozColors.mint.withValues(alpha: 0.16),
        border: Border.all(color: FlozColors.mint.withValues(alpha: 0.42)),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.code_rounded,
        size: 19,
        color: FlozColors.mintSoft,
      ),
    ),
  );

  await prefs.setBool(kUnofficialNoticeKey, true);
  if (action == 'about' && context.mounted) {
    onOpenAbout();
  }
}
