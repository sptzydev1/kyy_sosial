import 'package:flutter/material.dart';

Color withAlphaFraction(Color color, double fraction) {
  final clamped = fraction.clamp(0.0, 1.0);
  return color.withAlpha((clamped * 255).round());
}
