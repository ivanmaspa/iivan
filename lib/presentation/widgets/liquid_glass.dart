import 'dart:ui';

import 'package:flutter/material.dart';

enum LiquidGlassVariant {
  regular,
  frosted,
  clear,
}

/// Живой градиентный фон с мягкими световыми пятнами,
/// на котором раскрывается преломление Liquid Glass (в стиле Glisse).
class LiquidMeshBackground extends StatelessWidget {
  final Widget child;

  const LiquidMeshBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF070B14),
                Color(0xFF0C1424),
                Color(0xFF090D18),
              ],
            ),
          ),
        ),
        Positioned(
          top: -90,
          left: -60,
          child: _GlowOrb(
            size: 280,
            color: const Color(0xFF00D2FF).withOpacity(0.16),
          ),
        ),
        Positioned(
          top: 180,
          right: -80,
          child: _GlowOrb(
            size: 260,
            color: const Color(0xFF7B61FF).withOpacity(0.14),
          ),
        ),
        Positioned(
          bottom: -70,
          left: 40,
          child: _GlowOrb(
            size: 240,
            color: const Color(0xFF00FFA3).withOpacity(0.10),
          ),
        ),
        child,
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withOpacity(0.0)],
          ),
        ),
      ),
    );
  }
}

/// Базовый материал Liquid Glass (frosted blur + specular rim light + inner lens glow).
class LiquidGlassContainer extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final LiquidGlassVariant variant;
  final Color? tintColor;
  final double blurSigma;

  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.padding,
    this.margin,
    this.variant = LiquidGlassVariant.regular,
    this.tintColor,
    this.blurSigma = 22,
  });

  @override
  Widget build(BuildContext context) {
    final baseTint = tintColor ?? Colors.white;
    final fillOpacity = switch (variant) {
      LiquidGlassVariant.regular => 0.09,
      LiquidGlassVariant.frosted => 0.14,
      LiquidGlassVariant.clear => 0.05,
    };

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  baseTint.withOpacity(fillOpacity + 0.06),
                  baseTint.withOpacity(fillOpacity * 0.65),
                  Colors.black.withOpacity(0.18),
                ],
              ),
              border: Border.all(
                width: 1.0,
                color: Colors.white.withOpacity(0.22),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Стеклянная пилюля / кнопка с бликом по краю.
class LiquidGlassPill extends StatelessWidget {
  final Widget child;
  final bool selected;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const LiquidGlassPill({
    super.key,
    required this.child,
    this.selected = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: selected
                ? [
                    const Color(0xFF00D2FF).withOpacity(0.32),
                    const Color(0xFF00FFA3).withOpacity(0.18),
                  ]
                : [
                    Colors.white.withOpacity(0.12),
                    Colors.white.withOpacity(0.04),
                  ],
          ),
          border: Border.all(
            color: selected
                ? const Color(0xFF00E5FF).withOpacity(0.65)
                : Colors.white.withOpacity(0.20),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Плавающая стеклянная нижняя панель навигации в стиле Glisse / iOS Liquid Glass.
class LiquidGlassNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const LiquidGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const items = [
      (icon: Icons.chat_bubble_outline_rounded, active: Icons.chat_bubble_rounded, label: 'Чат'),
      (icon: Icons.hub_outlined, active: Icons.hub_rounded, label: 'Модели'),
      (icon: Icons.tune_rounded, active: Icons.tune_rounded, label: 'Движок'),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: LiquidGlassContainer(
          borderRadius: 999,
          blurSigma: 26,
          variant: LiquidGlassVariant.frosted,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (i) {
              final item = items[i];
              final selected = i == currentIndex;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: selected
                          ? Colors.white.withOpacity(0.16)
                          : Colors.transparent,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          selected ? item.active : item.icon,
                          size: 20,
                          color: selected
                              ? const Color(0xFF7CF7FF)
                              : Colors.white70,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w400,
                            color: selected ? Colors.white : Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
