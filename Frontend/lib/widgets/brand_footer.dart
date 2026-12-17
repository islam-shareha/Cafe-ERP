import 'package:flutter/material.dart';
import '../theme.dart';

class BrandFooter extends StatelessWidget {
  final double logoHeight;
  const BrandFooter({super.key, this.logoHeight = 64});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.outlineVariant, width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/logo.png', height: logoHeight, fit: BoxFit.contain),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              '© ${DateTime.now().year} All Rights Reserved by ASCS Company',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.onSurfaceVariant,
                fontFamily: 'Cairo',
                fontSize: 12,
                letterSpacing: 0.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
