import 'package:flutter/material.dart';
import '../theme.dart';

enum UiverseAlertType { success, info, warning, error }

class UiverseAlertCard extends StatefulWidget {
  final UiverseAlertType type;
  final String message;
  final VoidCallback? onTap;
  final VoidCallback? onClose;

  const UiverseAlertCard({
    super.key,
    required this.type,
    required this.message,
    this.onTap,
    this.onClose,
  });

  @override
  State<UiverseAlertCard> createState() => _UiverseAlertCardState();
}

class _UiverseAlertCardState extends State<UiverseAlertCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = context.isDarkTheme;
    final (bg, hoverBg, border, text, iconColor, icon) = switch (widget.type) {
      UiverseAlertType.success => (
          c.successContainer,
          c.successContainer.withValues(alpha: 0.85),
          c.success,
          c.onSuccessContainer,
          c.success,
          Icons.check_circle_outline_rounded,
        ),
      UiverseAlertType.info => (
          isDark ? c.surfaceContainerHigh : c.surfaceContainerLow,
          isDark ? c.surfaceContainerHighest : c.surfaceContainer,
          c.info,
          c.onSurface,
          c.info,
          Icons.info_outline_rounded,
        ),
      UiverseAlertType.warning => (
          c.warningContainer,
          c.warningContainer.withValues(alpha: 0.85),
          c.warning,
          c.onWarningContainer,
          c.warning,
          Icons.warning_amber_rounded,
        ),
      UiverseAlertType.error => (
          isDark ? const Color(0xFF421015) : const Color(0xFFFEE2E2),
          isDark ? const Color(0xFF55161D) : const Color(0xFFFECACA),
          c.error,
          isDark ? c.error : const Color(0xFF7F1D1D),
          c.error,
          Icons.error_outline_rounded,
        ),
    };

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border.withValues(alpha: 0.65), width: 1),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.message,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: text,
                  ),
                ),
              ),
              if (widget.onClose != null)
                IconButton(
                  icon: Icon(Icons.close, size: 16, color: text),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: widget.onClose,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
