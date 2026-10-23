part of '../main.dart';

class AppTextStyles {
  static const display = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: -1,
  );

  static const setupHeadline = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
  );

  static const headline = TextStyle(
    fontSize: 25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
  );

  static const title = TextStyle(fontSize: 19, fontWeight: FontWeight.w700);
  static const titleSmall = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  static const bodyLarge = TextStyle(fontSize: 16, height: 1.4);
  static const body = TextStyle(fontSize: 14, height: 1.4);
  static const bodySmall = TextStyle(fontSize: 12, height: 1.4);
  static const label = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
  static const labelSmall = TextStyle(fontSize: 12);
  static const navigationLabel = TextStyle(fontSize: 11);
  static const balance = TextStyle(
    color: _walletForeground,
    fontSize: AppSize.balanceAmount,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.7,
  );
}
