import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/nori_crypto_link.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/nori_crypto_sheet.dart';

/// Base Apple macOS Liquid Glass centered dialog with frosted BackdropFilter
/// and smooth spring scale + fade presentation.
Future<T?> showMacGlassDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  double maxWidth = 440,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Закрыть',
    barrierColor: const Color(0x9A03060D),
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (_, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
        reverseCurve: Curves.easeInCubic,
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
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xE8132238), Color(0xF20A1220)],
                  ),
                  border: Border.all(
                    color: const Color(0x467DD3FC),
                    width: 1.0,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x7A000000),
                      blurRadius: 42,
                      offset: Offset(0, 18),
                    ),
                  ],
                ),
                child: builder(ctx),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Authentic macOS Sequoia/Tahoe centered alert sheet with frosted icon emblem.
Future<bool> showMacConfirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Отмена',
  bool destructive = false,
}) async {
  final accent = destructive ? FlozColors.coral : FlozColors.mint;
  final res = await showMacGlassDialog<bool>(
    context,
    maxWidth: 388,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.28),
                  accent.withValues(alpha: 0.10),
                ],
              ),
              border: Border.all(color: accent.withValues(alpha: 0.48), width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.25),
                  blurRadius: 20,
                  spreadRadius: -2,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 28, color: accent),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
              color: FlozColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.8,
              height: 1.42,
              color: FlozColors.secondary,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _MacDialogButton(
                  label: cancelLabel,
                  onTap: () => Navigator.of(ctx).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MacDialogButton(
                  label: confirmLabel,
                  primary: true,
                  accent: accent,
                  onTap: () => Navigator.of(ctx).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return res == true;
}

/// macOS Liquid Glass profile / subscription / Clash YAML / crypt2 import modal.
Future<void> showMacImportDialog(BuildContext context, FlozController ctrl) {
  return showMacGlassDialog<void>(
    context,
    maxWidth: 468,
    builder: (ctx) => _MacImportDialogBody(
      ctrl: ctrl,
      hostContext: context,
    ),
  );
}

class _MacImportDialogBody extends StatefulWidget {
  const _MacImportDialogBody({
    required this.ctrl,
    required this.hostContext,
  });

  final FlozController ctrl;
  final BuildContext hostContext;

  @override
  State<_MacImportDialogBody> createState() => _MacImportDialogBodyState();
}

class _MacImportDialogBodyState extends State<_MacImportDialogBody> {
  final _textCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _textCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim() ?? '';
    if (t.isNotEmpty && mounted) {
      setState(() {
        _textCtrl.text = t;
        _err = null;
      });
    }
  }

  Future<void> _submit() async {
    final raw = _textCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _err = 'Вставьте ссылку подписки, ключ или Clash YAML');
      return;
    }
    if (NoriCryptoLink.parseDeepLink(raw) != null) {
      Navigator.of(context).pop();
      if (widget.hostContext.mounted) {
        await handleNoriDeepLink(
          widget.hostContext,
          widget.ctrl,
          raw,
          customName: _nameCtrl.text.trim(),
        );
      }
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final msg = await widget.ctrl.importInput(
      raw,
      customName: _nameCtrl.text.trim(),
      allowCustomKeys: true,
    );
    if (mounted) Navigator.of(context).pop();
    if (widget.hostContext.mounted) {
      ScaffoldMessenger.of(widget.hostContext).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // macOS Sheet Header with icon crest & quick close pill
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0x3D38BDF8), Color(0x1A0284C7)],
                  ),
                  border: Border.all(
                    color: FlozColors.mint.withValues(alpha: 0.45),
                    width: 0.9,
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.add_link_rounded, size: 21, color: FlozColors.mint),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Добавить профиль',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.25,
                        color: FlozColors.ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Подписка, Clash YAML, ключ или nori://crypt2/',
                      style: TextStyle(fontSize: 12, color: FlozColors.secondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 18, color: FlozColors.secondary),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0x16FFFFFF),
                  minimumSize: const Size(30, 30),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Input label + Paste from Clipboard pill
          Row(
            children: [
              const Text(
                'Ссылка или конфигурация',
                style: TextStyle(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  color: FlozColors.mintSoft,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _pasteClipboard,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      color: FlozColors.mint.withValues(alpha: 0.16),
                      border: Border.all(
                        color: FlozColors.mint.withValues(alpha: 0.35),
                        width: 0.75,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.content_paste_rounded, size: 12.5, color: FlozColors.mint),
                        SizedBox(width: 5),
                        Text(
                          'Вставить',
                          style: TextStyle(
                            fontSize: 11.4,
                            fontWeight: FontWeight.w600,
                            color: FlozColors.mintSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          TextField(
            controller: _textCtrl,
            maxLines: 4,
            minLines: 3,
            style: const TextStyle(fontSize: 13, color: FlozColors.ink),
            decoration: const InputDecoration(
              hintText: 'https://... , vless://... , hy2://... , nori://crypt2/... или YAML',
              fillColor: Color(0x18FFFFFF),
            ),
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _nameCtrl,
            style: const TextStyle(fontSize: 13, color: FlozColors.ink),
            decoration: const InputDecoration(
              hintText: 'Название профиля (необязательно)',
              fillColor: Color(0x18FFFFFF),
            ),
          ),

          if (_err != null) ...[
            const SizedBox(height: 9),
            Text(
              _err!,
              style: const TextStyle(fontSize: 12, color: FlozColors.coral),
            ),
          ],

          const SizedBox(height: 18),
          const Divider(color: Color(0x18FFFFFF)),
          const SizedBox(height: 14),

          Row(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 14, color: FlozColors.tertiary),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Ключи хранятся локально в защищённом хранилище',
                  style: TextStyle(fontSize: 11.2, color: FlozColors.tertiary),
                ),
              ),
              const SizedBox(width: 10),
              _MacDialogButton(
                label: 'Отмена',
                onTap: _busy ? null : () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 8),
              _MacDialogButton(
                label: _busy ? 'Загрузка…' : 'Импортировать',
                primary: true,
                onTap: _busy ? null : _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MacDialogButton extends StatefulWidget {
  const _MacDialogButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.accent,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final Color? accent;

  @override
  State<_MacDialogButton> createState() => _MacDialogButtonState();
}

class _MacDialogButtonState extends State<_MacDialogButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.accent ?? FlozColors.mint;
    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            gradient: widget.primary
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      c.withValues(alpha: _hover ? 1.0 : 0.92),
                      Color.lerp(c, FlozColors.mintDeep, 0.35)!,
                    ],
                  )
                : null,
            color: widget.primary
                ? null
                : (_hover ? const Color(0x26FFFFFF) : const Color(0x16FFFFFF)),
            border: Border.all(
              color: widget.primary
                  ? c.withValues(alpha: 0.65)
                  : const Color(0x26FFFFFF),
              width: 0.85,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12.8,
              fontWeight: FontWeight.w600,
              color: widget.primary ? const Color(0xFF041320) : FlozColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}
