import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/floz_theme.dart';
import 'floz_logo.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

/// Refined Apple iOS 26 Liquid Glass onboarding screen shown when no subscription
/// is configured yet (default first-launch experience in the clean Android APK).
class EmptyHomeView extends StatelessWidget {
  const EmptyHomeView({
    super.key,
    required this.onOpenImport,
  });

  final VoidCallback onOpenImport;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
        child: Column(
          children: [
            Row(
              children: [
                const FlozWordmark(fontSize: 21),
                const Spacer(),
                PressScale(
                  scale: 0.90,
                  onTap: onOpenImport,
                  child: const LiquidGlass(
                    borderRadius: 14,
                    blur: 18,
                    tint: Color(0x22FFFFFF),
                    tintBottom: Color(0x0DFFFFFF),
                    rimColor: Color(0x48FFFFFF),
                    shadow: false,
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.add_rounded,
                      size: 21,
                      color: FlozColors.mintSoft,
                    ),
                  ),
                ),
              ],
            ),

            const Spacer(flex: 2),

            // Soft concentric Liquid Glass emblem with glowing vector Floz mark
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 176,
                  height: 176,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        FlozColors.mint.withValues(alpha: 0.22),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
                const LiquidGlass(
                  borderRadius: 99,
                  blur: 24,
                  emeraldGlow: true,
                  tint: Color(0x261B3328),
                  tintBottom: Color(0x100B1410),
                  rimColor: Color(0x52B5FFE2),
                  padding: EdgeInsets.all(32),
                  child: FlozLogoMark(size: 56),
                ),
              ],
            ),
            const SizedBox(height: 24),

            const Text(
              'Подключите FlozVPN',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: FlozColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'Добавьте ссылку подписки из @Flozvpnbot — локации, трафик и правила обхода подгрузятся сами.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.8,
                  color: FlozColors.secondary,
                  height: 1.42,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Primary emerald CTA
            PressScale(
              scale: 0.965,
              onTap: onOpenImport,
              child: SizedBox(
                width: double.infinity,
                height: 51,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(17),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF52F9B7),
                        FlozColors.mint,
                        Color(0xFF0284C7),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: FlozColors.mint.withValues(alpha: 0.34),
                        blurRadius: 22,
                        offset: const Offset(0, 7),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        color: Color(0xFF051810),
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Добавить подписку',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF051810),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Subtle glass helper pill for copying the official bot username
            PressScale(
              scale: 0.97,
              onTap: () {
                Clipboard.setData(const ClipboardData(text: '@Flozvpnbot'));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Ник @Flozvpnbot скопирован')),
                );
              },
              child: const LiquidGlass(
                borderRadius: 15,
                blur: 18,
                shadow: false,
                tint: Color(0x1C23312B),
                tintBottom: Color(0x10111916),
                rimColor: Color(0x30FFFFFF),
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.send_rounded,
                      size: 16,
                      color: FlozColors.mintSoft,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Скопировать @Flozvpnbot',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: FlozColors.mintSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const Spacer(flex: 2),

            // Clean 3-step quick start card
            const LiquidGlass(
              borderRadius: 22,
              blur: 20,
              tint: Color(0x1D22312B),
              tintBottom: Color(0x11101714),
              rimColor: Color(0x30FFFFFF),
              padding: EdgeInsets.symmetric(horizontal: 15, vertical: 14),
              child: Column(
                children: [
                  _StepRow(
                    num: '1',
                    text: 'Возьмите ссылку подписки в Telegram @Flozvpnbot',
                  ),
                  SizedBox(height: 10),
                  _StepRow(
                    num: '2',
                    text: 'Нажмите «Добавить подписку» и вставьте ссылку',
                  ),
                  SizedBox(height: 10),
                  _StepRow(
                    num: '3',
                    text: 'Выберите страну или автовыбор — и включайте VPN',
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

class _StepRow extends StatelessWidget {
  const _StepRow({required this.num, required this.text});

  final String num;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: FlozColors.mint.withValues(alpha: 0.16),
            border: Border.all(
              color: FlozColors.mint.withValues(alpha: 0.36),
              width: 0.8,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            num,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: FlozColors.mintSoft,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12.6,
              color: FlozColors.secondary,
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}
