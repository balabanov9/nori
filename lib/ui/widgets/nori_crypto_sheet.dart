import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../services/nori_crypto_link.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import 'apple_glass_dialog.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

/// Handles any incoming `nori://` deep link or pasted `nori://crypt1/...` URI.
/// Prompts for password when encrypted, then ALWAYS shows an Apple Glass
/// confirmation dialog before importing into [ctrl].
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
    payload = await showNoriDecryptDialog(
      context,
      encryptedUri: parsed.encryptedUri!,
      label: parsed.label,
    );
    if (payload == null) return null;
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
    message: payload.safeSummary,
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
        payload.fromEncrypted ? Icons.lock_open_rounded : Icons.link_rounded,
        size: 19,
        color: FlozColors.mintSoft,
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return null;

  final msg = await ctrl.importInput(
    payload.content,
    customName: effectiveName,
  );
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
  return msg;
}

/// Apple Liquid Glass modal dialog asking for the password to decrypt a `nori://crypt1/...` link.
Future<NoriDecryptedPayload?> showNoriDecryptDialog(
  BuildContext context, {
  required String encryptedUri,
  String? label,
}) async {
  final passCtrl = TextEditingController();
  bool obscure = true;
  bool busy = false;
  String? errorText;

  ModalRoute<dynamic>? route;
  final result = await showGeneralDialog<NoriDecryptedPayload>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Закрыть',
    barrierColor: const Color(0xA603060C),
    transitionDuration: const Duration(milliseconds: 240),
    transitionBuilder: (_, anim, _, child) {
      final c = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: c,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(c),
          child: RepaintBoundary(child: child),
        ),
      );
    },
    pageBuilder: (ctx, _, _) => StatefulBuilder(
      builder: (ctx, setState) {
        route = ModalRoute.of(ctx);
        Future<void> unlock() async {
          if (busy) return;
          final pwd = passCtrl.text;
          if (pwd.isEmpty) {
            setState(() => errorText = 'Введите пароль');
            return;
          }
          setState(() {
            busy = true;
            errorText = null;
          });
          try {
            final payload = await NoriCryptoLink.decrypt(
              uri: encryptedUri,
              password: pwd,
            );
            if (ctx.mounted && route?.isCurrent == true) {
              Navigator.of(ctx).pop(payload);
            }
          } on NoriCryptoException catch (e) {
            if (ctx.mounted) {
              setState(() {
                busy = false;
                errorText = e.message;
              });
            }
          } catch (_) {
            if (ctx.mounted) {
              setState(() {
                busy = false;
                errorText = 'Неверный пароль или повреждённая ссылка';
              });
            }
          }
        }

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Center(
              child: SingleChildScrollView(
                child: Material(
                  type: MaterialType.transparency,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 344),
                      child: LiquidGlass(
                        borderRadius: 30,
                        enableBlur: true,
                        blur: 16,
                        emeraldGlow: true,
                        tint: const Color(0xEB13233A),
                        tintBottom: const Color(0xF508111E),
                        rimColor: const Color(0x55CFEAFF),
                        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: FlozColors.mint.withValues(alpha: 0.16),
                                border: Border.all(
                                  color: FlozColors.mint.withValues(
                                    alpha: 0.42,
                                  ),
                                ),
                              ),
                              child: const Icon(
                                Icons.lock_rounded,
                                size: 19,
                                color: FlozColors.mintSoft,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Защищённая ссылка Nori',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.25,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              label != null && label.isNotEmpty
                                  ? 'Введите пароль, чтобы расшифровать «$label».'
                                  : 'Введите пароль для расшифровки ссылки AES-256-GCM.',
                              style: const TextStyle(
                                fontSize: 13.2,
                                height: 1.38,
                                color: Color(0xFFC6D8EE),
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
                                controller: passCtrl,
                                autofocus: true,
                                obscureText: obscure,
                                onSubmitted: (_) => unlock(),
                                style: const TextStyle(
                                  color: FlozColors.ink,
                                  fontSize: 14.5,
                                ),
                                decoration: InputDecoration(
                                  filled: false,
                                  hintText: 'Пароль',
                                  border: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      obscure
                                          ? Icons.visibility_off_rounded
                                          : Icons.visibility_rounded,
                                      size: 19,
                                      color: FlozColors.secondary,
                                    ),
                                    onPressed: () =>
                                        setState(() => obscure = !obscure),
                                  ),
                                ),
                              ),
                            ),
                            if (errorText != null) ...[
                              const SizedBox(height: 9),
                              Text(
                                errorText!,
                                style: const TextStyle(
                                  fontSize: 12.2,
                                  color: FlozColors.coral,
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Expanded(
                                  child: PressScale(
                                    scale: 0.955,
                                    onTap: busy
                                        ? null
                                        : () => Navigator.of(ctx).pop(),
                                    child: Container(
                                      height: 45,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        color: const Color(0x1EFFFFFF),
                                        border: Border.all(
                                          color: const Color(0x38FFFFFF),
                                          width: 0.9,
                                        ),
                                      ),
                                      child: const Text(
                                        'Отмена',
                                        style: TextStyle(
                                          fontSize: 14.2,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: PressScale(
                                    scale: 0.955,
                                    onTap: busy ? null : unlock,
                                    child: Container(
                                      height: 45,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        gradient: const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0xFF38BDF8),
                                            Color(0xFF0284C7),
                                          ],
                                        ),
                                        border: Border.all(
                                          color: const Color(0x55FFFFFF),
                                          width: 0.9,
                                        ),
                                      ),
                                      child: busy
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Text(
                                              'Расшифровать',
                                              style: TextStyle(
                                                fontSize: 14.2,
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
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
  await route?.completed;
  passCtrl.dispose();
  return result;
}

/// Built-in `nori://crypt1/...` encryptor bottom sheet (Options screen).
Future<void> showNoriEncryptSheet(BuildContext context) {
  final sourceCtrl = TextEditingController();
  final nameCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool obscure = true;
  bool busy = false;
  String? errorText;
  String? encryptedResult;

  ModalRoute<dynamic>? route;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x99030605),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        route = ModalRoute.of(ctx);
        Future<void> generate() async {
          if (busy) return;
          setSheetState(() {
            busy = true;
            errorText = null;
          });
          try {
            final uri = await NoriCryptoLink.encrypt(
              content: sourceCtrl.text,
              password: passCtrl.text,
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
                        onTap: () async {
                          final data = await Clipboard.getData(
                            Clipboard.kTextPlain,
                          );
                          if (ctx.mounted && data?.text != null) {
                            sourceCtrl.text = data!.text!;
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
                    'Создаёт nori://crypt1/... с AES-256-GCM и PBKDF2-HMAC-SHA256 (200 000 раундов).',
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
                  LiquidGlass(
                    borderRadius: 14,
                    blur: 10,
                    shadow: false,
                    tint: const Color(0x1EFFFFFF),
                    tintBottom: const Color(0x0AFFFFFF),
                    rimColor: const Color(0x34FFFFFF),
                    child: TextField(
                      controller: passCtrl,
                      obscureText: obscure,
                      style: const TextStyle(
                        color: FlozColors.ink,
                        fontSize: 13.8,
                      ),
                      decoration: InputDecoration(
                        filled: false,
                        hintText: 'Пароль для расшифровки',
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscure
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            size: 19,
                            color: FlozColors.secondary,
                          ),
                          onPressed: () =>
                              setSheetState(() => obscure = !obscure),
                        ),
                      ),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 9),
                    Text(
                      errorText!,
                      style: const TextStyle(
                        fontSize: 12.2,
                        color: FlozColors.coral,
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
                                  'Создать nori://crypt1/...',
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
    ),
  ).whenComplete(() async {
    await route?.completed;
    sourceCtrl.dispose();
    nameCtrl.dispose();
    passCtrl.dispose();
  });
}
