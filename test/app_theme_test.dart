import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sherwood_flutter/core/app_theme.dart';

void main() {
  test('AppTheme.light() produce un ThemeData Material 3 valido', () {
    final tema = AppTheme.light();
    expect(tema.useMaterial3, isTrue);
    expect(tema.colorScheme.brightness, Brightness.light);
    expect(tema.colorScheme.secondary, AppTheme.brandBrown);
  });

  test('AppTheme.dark() produce un ThemeData Material 3 valido', () {
    final tema = AppTheme.dark();
    expect(tema.useMaterial3, isTrue);
    expect(tema.colorScheme.brightness, Brightness.dark);
    expect(tema.colorScheme.secondary, AppTheme.brandBrown);
  });

  test('brandGreen e brandBrown corrispondono ai colori estratti dal logo', () {
    expect(AppTheme.brandGreen, const Color(0xFF0F4003));
    expect(AppTheme.brandBrown, const Color(0xFF804823));
  });
}
