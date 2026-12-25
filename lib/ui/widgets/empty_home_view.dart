import 'package:flutter/material.dart';

import '../../theme/floz_theme.dart';
import 'floz_logo.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

/// Refined Apple iOS 26 Liquid Glass onboarding screen shown when no subscription
/// is configured yet.
class EmptyHomeView extends StatelessWidget {
  const EmptyHomeView({
    super.key,
    required this.onOpenImport,
  });

  final VoidCallback onOpenImport;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(22, 12, 22, 98 + (bottomInset > 0 ? 6 : 0)),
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

                      const Spacer(flex: 3),

                      // Soft concentric Liquid Glass emblem with glowing vector Nori mark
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
                                  FlozColors.mint.withValues(alpha: 0.24),
                                  FlozColors.mintDeep.withValues(alpha: 0.08),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          const LiquidGlass(
                            borderRadius: 99,
                            blur: 24,
                            emeraldGlow: true,
                            tint: Color(0x28132640),
                            tintBottom: Color(0x1408111F),
                            rimColor: Color(0x58BAE6FD),
                            padding: EdgeInsets.all(30),
                            child: FlozLogoMark(size: 56),
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),

                      const Text(
                        'Подключите подписку',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: FlozColors.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'Вставьте ссылку от провайдера —\nлокации и трафик подгрузятся сами.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: FlozColors.secondary,
                            height: 1.42,
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Primary Nori Sapphire × Ice Cyan CTA
                      PressScale(
                        scale: 0.965,
                        onTap: onOpenImport,
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xFF0284C7),
                                  FlozColors.mint,
                                  Color(0xFF7DD3FC),
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: FlozColors.mint.withValues(alpha: 0.30),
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
                                  color: Color(0xFF041320),
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Добавить подписку',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF041320),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      const Spacer(flex: 3),

                      // Clean 3-step quick start card
                      const LiquidGlass(
                        borderRadius: 22,
                        blur: 20,
                        tint: Color(0x1E152236),
                        tintBottom: Color(0x120A1220),
                        rimColor: Color(0x30FFFFFF),
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                        child: Column(
                          children: [
                            _StepRow(
                              num: '1',
                              text: 'Скопируйте ссылку подписки у вашего провайдера',
                            ),
                            SizedBox(height: 11),
                            _StepRow(
                              num: '2',
                              text: 'Нажмите «Добавить подписку» и вставьте её',
                            ),
                            SizedBox(height: 11),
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
              ),
            ),
          );
        },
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
              fontSize: 12.8,
              color: FlozColors.secondary,
              height: 1.28,
            ),
          ),
        ),
      ],
    );
  }
}
