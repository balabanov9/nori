import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/nori_crypto_link.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import 'apple_glass_dialog.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

Future<String?> handleNoriDeepLink(
  BuildContext context,
  FlozController ctrl,
  String rawUri, {
  String? customName,
}) async {
  final parsed = NoriCryptoLink.parseDeepLink(rawUri);
  if (parsed == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Не удалось распознать ссылку Nori')),
    );
    return null;
  }

  NoriDecryptedPayload? payload;
  if (parsed.isEncrypted) {
    try {
      payload = await NoriCryptoLink.decrypt(uri: parsed.encryptedUri!);
    } on NoriCryptoException catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      return null;
    }
  } else {
    payload = parsed.directPayload;
  }
  if (payload == null || !context.mounted) return null;

  final effectiveName = (customName ?? '').trim().isNotEmpty
      ? customName!.trim()
      : payload.name;

  final confirmed = await showFlozAppleDialog<bool>(
    context: context,
    title: payload.dialogTitle,
    message:
        payload.fromEncrypted &&
            payload.kind == NoriLinkKind.subscription &&
            ctrl.settings.sendHwid
        ? '${payload.safeSummary}\nПровайдер получит идентификатор и модель устройства.'
        : payload.safeSummary,
    secondaryLabel: 'Отмена',
    secondaryValue: false,
    primaryLabel: 'Импортировать',
    primaryValue: true,
    leading: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: FlozColors.mint.withValues(alpha: 0.16),
        border: Border.all(color: FlozColors.mint.withValues(alpha: 0.42)),
      ),
      alignment: Alignment.center,
      child: Icon(
        payload.fromEncrypted ? Icons.lock_rounded : Icons.link_rounded,
        size: 19,
        color: FlozColors.mintSoft,
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return null;

  final msg = await ctrl.importInput(
    payload.content,
    customName: effectiveName,
    locked: payload.fromEncrypted,
  );
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
  return msg;
}

Future<void> showNoriEncryptSheet(BuildContext context) {
  final sourceCtrl = TextEditingController();
  final nameCtrl = TextEditingController();
  final recipientCtrl = TextEditingController();
  bool bound = false;
  bool busy = false;
  String? errorText;
  String? encryptedResult;

  ModalRoute<dynamic>? route;
  final isDesktopWide = MediaQuery.sizeOf(context).width >= 720;
  Widget buildBody(BuildContext ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        route = ModalRoute.of(ctx);
        Future<void> generate() async {
          if (busy) return;
          setSheetState(() {
            busy = true;
            encryptedResult = null;
            errorText = null;
          });
          try {
            final uri = await NoriCryptoLink.encrypt(
              content: sourceCtrl.text,
              recipient: bound ? recipientCtrl.text : null,
              name: nameCtrl.text,
            );
            if (ctx.mounted) {
              setSheetState(() {
                busy = false;
                encryptedResult = uri;
              });
            }
          } on NoriCryptoException catch (e) {
            if (ctx.mounted) {
              setSheetState(() {
                busy = false;
                errorText = e.message;
              });
            }
          } catch (_) {
            if (ctx.mounted) {
              setSheetState(() {
                busy = false;
                errorText = 'Не удалось зашифровать ссылку';
              });
            }
          }
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            12,
            12,
            MediaQuery.of(ctx).viewInsets.bottom +
                MediaQuery.viewPaddingOf(ctx).bottom +
                16,
          ),
          child: LiquidGlass(
            borderRadius: 30,
            enableBlur: false,
            emeraldGlow: true,
            tint: const Color(0xEE112035),
            tintBottom: const Color(0xF6070D17),
            rimColor: const Color(0x5AFFFFFF),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: const Color(0x40FFFFFF),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(
                        Icons.enhanced_encryption_rounded,
                        color: FlozColors.mint,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Зашифровать ссылку',
                          style: TextStyle(
                            fontSize: 18.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      PressScale(
                        scale: 0.92,
                        onTap: busy
                            ? null
                            : () async {
                                final data = await Clipboard.getData(
                                  Clipboard.kTextPlain,
                                );
                                if (ctx.mounted && data?.text != null) {
                                  sourceCtrl.text = data!.text!;
                                  setSheetState(() => encryptedResult = null);
                                }
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: FlozColors.mint.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: FlozColors.mint.withValues(alpha: 0.30),
                            ),
                          ),
                          child: const Text(
                            'Вставить',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: FlozColors.mintSoft,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Без пароля. Получатель сможет подключаться, но не увидит параметры в Nori. Обычную ссылку можно переслать.',
                    style: TextStyle(
                      fontSize: 12.6,
                      color: FlozColors.secondary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  LiquidGlass(
                    borderRadius: 14,
                    blur: 10,
                    shadow: false,
                    tint: const Color(0x1EFFFFFF),
                    tintBottom: const Color(0x0AFFFFFF),
                    rimColor: const Color(0x34FFFFFF),
                    child: TextField(
                      controller: sourceCtrl,
                      enabled: !busy,
                      onChanged: (_) =>
                          setSheetState(() => encryptedResult = null),
                      maxLines: 3,
                      minLines: 1,
                      style: const TextStyle(
                        color: FlozColors.ink,
                        fontSize: 13.5,
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        hintText: 'https://..., vless://, hy2://, trojan://, vmess://, ss://',
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  LiquidGlass(
                    borderRadius: 14,
                    blur: 10,
                    shadow: false,
                    tint: const Color(0x1EFFFFFF),
                    tintBottom: const Color(0x0AFFFFFF),
                    rimColor: const Color(0x34FFFFFF),
                    child: TextField(
                      controller: nameCtrl,
                      enabled: !busy,
                      onChanged: (_) =>
                          setSheetState(() => encryptedResult = null),
                      style: const TextStyle(
                        color: FlozColors.ink,
                        fontSize: 13.8,
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        hintText: 'Название (необязательно)',
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Только для одного устройства',
                      style: TextStyle(fontSize: 14),
                    ),
                    activeTrackColor: FlozColors.mint,
                    value: bound,
                    onChanged: busy
                        ? null
                        : (v) => setSheetState(() {
                            bound = v;
                            encryptedResult = null;
                          }),
                  ),
                  if (bound)
                    TextField(
                      controller: recipientCtrl,
                      enabled: !busy,
                      onChanged: (_) =>
                          setSheetState(() => encryptedResult = null),
                      decoration: const InputDecoration(
                        hintText: 'Код получателя N2-…',
                      ),
                    ),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        final code = await NoriCryptoLink.deviceCode();
                        await Clipboard.setData(ClipboardData(text: code));
                        if (ctx.mounted)
                          setSheetState(
                            () => errorText =
                                'Код скопирован. Передайте его отправителю.',
                          );
                      } catch (_) {
                        if (ctx.mounted)
                          setSheetState(
                            () =>
                                errorText = 'Не удалось создать код устройства',
                          );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Скопировать мой код устройства'),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 9),
                    Text(
                      errorText!,
                      style: TextStyle(
                        fontSize: 12.2,
                        color: errorText!.startsWith('Код скопирован')
                            ? FlozColors.mintSoft
                            : FlozColors.coral,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  PressScale(
                    scale: 0.97,
                    onTap: busy ? null : generate,
                    child: SizedBox(
                      width: double.infinity,
                      height: 47,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(15),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF0284C7),
                              FlozColors.mint,
                              Color(0xFF7DD3FC),
                            ],
                          ),
                        ),
                        child: Center(
                          child: busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.3,
                                    color: Color(0xFF041320),
                                  ),
                                )
                              : const Text(
                                  'Создать защищённую ссылку',
                                  style: TextStyle(
                                    fontSize: 14.8,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF041320),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  if (encryptedResult != null) ...[
                    const SizedBox(height: 14),
                    LiquidGlass(
                      borderRadius: 15,
                      blur: 10,
                      shadow: false,
                      tint: const Color(0x1838BDF8),
                      tintBottom: const Color(0x0E0284C7),
                      rimColor: FlozColors.mint.withValues(alpha: 0.42),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Готовая ссылка',
                            style: TextStyle(
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              color: FlozColors.mintSoft,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            encryptedResult!,
                            maxLines: 4,
                            style: const TextStyle(
                              fontSize: 11.8,
                              color: FlozColors.ink,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 10),
                          PressScale(
                            scale: 0.96,
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(text: encryptedResult!),
                              );
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Крипто-ссылка скопирована'),
                                ),
                              );
                            },
                            child: Container(
                              width: double.infinity,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: FlozColors.mint.withValues(alpha: 0.20),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: FlozColors.mint.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.copy_rounded,
                                    size: 15,
                                    color: FlozColors.mintSoft,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Скопировать',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: FlozColors.mintSoft,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  final Future<void> dialogFuture = isDesktopWide
      ? showGeneralDialog<void>(
          context: context,
          barrierDismissible: true,
          barrierLabel: 'Закрыть',
          barrierColor: const Color(0x9A03060D),
          transitionDuration: const Duration(milliseconds: 220),
          transitionBuilder: (_, anim, _, child) {
            final curved = CurvedAnimation(
              parent: anim,
              curve: const Cubic(0.22, 1.0, 0.36, 1.0),
            );
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
                child: child,
              ),
            );
          },
          pageBuilder: (ctx, _, _) => Center(
            child: Material(
              type: MaterialType.transparency,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 468, maxHeight: 620),
                child: SingleChildScrollView(child: buildBody(ctx)),
              ),
            ),
          ),
        )
      : showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: const Color(0x99030605),
          builder: buildBody,
        );
  return dialogFuture.whenComplete(() async {
    await route?.completed;
    sourceCtrl.dispose();
    nameCtrl.dispose();
    recipientCtrl.dispose();
  });
}
