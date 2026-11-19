import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Central spacing / sizing / border-radius scale. Values that should scale with
/// screen size use screenutil (`.h`, `.r`); fixed design tokens stay raw.
class AppSize {
  AppSize._();

  static double get appHorizontalPadding => 16.h;
  static double get appSize4 => 4;
  static double get appSize6 => 6;
  static double get appSize8 => 8;
  static double get appSize10 => 10;
  static double get appSize12 => 12;
  static double get appSize14 => 14;
  static double get appSize16 => 16;
  static double get appSize20 => 20;
  static double get appSize24 => 24;
  static double get appSize25 => 25;
  static double get appSize30 => 30;
  static double get appSize32 => 32;
  static double get appSize36 => 36;
  static double get appSize40 => 40;
  static double get appSize48 => 48;
  static double get appSize56 => 56;
  static double get appSize60 => 60;
  static double get appSize80 => 80;
  static double get appSize85 => 85;
  static double get appSize350 => 350;

  //* BORDER RADIUS
  static double get appGlobalRadius => 8.r;
  static double get appBR_2 => 2.r;
  static double get appBR_4 => 4.r;
  static double get appBR_8 => 8.r;
  static double get appBR_10 => 10.r;
  static double get appBR_12 => 12.r;
  static double get appBR_16 => 16.r;
  static double get appBR_22 => 22.r;
  static double get appBR_28 => 28.r;
  static double get appBR_32 => 32.r;
  static double get appBR_100 => 100.r;
}
