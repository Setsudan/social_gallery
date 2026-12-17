import 'package:flutter/material.dart';

/// App Theme Variant values.
enum AppThemeVariant { system, light, solar, dark, darkOled }

/// Resolve App Theme Variant.
AppThemeVariant resolveAppThemeVariant(
  AppThemeVariant stored,
  Brightness platform,
) {
  if (stored != AppThemeVariant.system) return stored;
  return platform == Brightness.dark
      ? AppThemeVariant.dark
      : AppThemeVariant.light;
}

/// App Theme Variant From String.
AppThemeVariant appThemeVariantFromString(String value) {
  return switch (value) {
    'light' => AppThemeVariant.light,
    'solar' => AppThemeVariant.solar,
    'dark' => AppThemeVariant.dark,
    'dark_oled' => AppThemeVariant.darkOled,
    _ => AppThemeVariant.system,
  };
}

/// App Theme Variant To String.
String appThemeVariantToString(AppThemeVariant variant) {
  return switch (variant) {
    AppThemeVariant.system => 'system',
    AppThemeVariant.light => 'light',
    AppThemeVariant.solar => 'solar',
    AppThemeVariant.dark => 'dark',
    AppThemeVariant.darkOled => 'dark_oled',
  };
}
