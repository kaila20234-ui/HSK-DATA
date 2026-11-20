part of '../main.dart';

class AppSpacing {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x6 = 24;
  static const double x8 = 32;
}

class AppRadius {
  static const double small = 12;
  static const double medium = 16;
  static const double large = 24;
  static const double pill = 999;
}

class AppSize {
  static const double touchTarget = 48;
  static const double serviceIcon = 44;
  static const double transactionIcon = 44;
  static const double balanceAmount = 30;
  static const double smallIcon = 16;
  static const double mediumIcon = 20;
  static const double largeIcon = 24;
  static const double statusIcon = 12;
  static const double cardHandleWidth = 40;
  static const double cardHandleHeight = 4;
  static const double balanceDecoration = 168;
  static const double balanceCardShadowBlur = 22;
  static const double emptyStateIcon = 34;
  static const double brandMark = 52;
  static const double loadingMark = 76;
  static const double loadingTitleWidth = 220;
  static const double loadingTitleHeight = 20;
  static const double loadingDescriptionWidth = 280;
  static const double loadingDescriptionHeight = 14;
  static const double loadingButtonHeight = 54;
  static const double avatarRadius = 34;
  static const double profileAvatarRadius = 48;
  static const double profileOptionIcon = 32;
  static const double servicePlanIcon = 42;
  static const double walletSummaryDivider = 50;
  static const double contentMaxWidth = 440;
  static const double loadingContentMaxWidth = 340;
  static const double dividerThickness = 1;
  static const double focusedBorderWidth = 1.5;
}

class AppMotion {
  static Duration duration(BuildContext context, Duration full) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : full;
  }
}
