import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';

/// Pure-Dart developer utilities: Base64, URL encoding, hashing, and hex color parsing.
class DevUtils {
  DevUtils._();

  static String base64EncodeText(String input) {
    return base64.encode(utf8.encode(input));
  }

  /// Throws FormatException if input is not valid Base64.
  static String base64DecodeText(String input) {
    final cleaned = input.replaceAll(RegExp(r'\s+'), '');
    final bytes = base64.decode(cleaned);
    return utf8.decode(bytes, allowMalformed: false);
  }

  static String urlEncodeText(String input) => Uri.encodeComponent(input);

  /// Throws ArgumentError if input contains malformed percent escapes.
  static String urlDecodeText(String input) => Uri.decodeComponent(input);

  static String sha256Hash(String input) =>
      sha256.convert(utf8.encode(input)).toString();

  static String sha1Hash(String input) =>
      sha1.convert(utf8.encode(input)).toString();

  static String md5Hash(String input) =>
      md5.convert(utf8.encode(input)).toString();

  static final RegExp _hexPattern =
      RegExp(r'#([0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b');

  /// Parses CSS-style hex colors: `#RGB`, `#RRGGBB` or `#RRGGBBAA`.
  /// Returns null when no valid hex color token is present.
  static Color? parseHexColor(String raw) {
    final m = _hexPattern.firstMatch(raw.trim());
    if (m == null) return null;
    var hex = m.group(1)!;
    if (hex.length == 3) {
      hex = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
    }
    if (hex.length == 6) {
      // Opaque by default.
      hex = '${hex}FF';
    }
    // Input order is RRGGBBAA (CSS); Flutter's Color takes AARRGGBB.
    final rgba = int.tryParse(hex, radix: 16);
    if (rgba == null) return null;
    final r = (rgba >> 24) & 0xFF;
    final g = (rgba >> 16) & 0xFF;
    final b = (rgba >> 8) & 0xFF;
    final a = rgba & 0xFF;
    return Color.fromARGB(a, r, g, b);
  }

  /// Formats a color as uppercase `#RRGGBB`, or `#RRGGBBAA` when translucent.
  static String toHexString(Color color) {
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);
    final a = (color.a * 255).round().clamp(0, 255);
    final rgb = '#'
        '${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
    if (a == 255) return rgb.toUpperCase();
    return '$rgb${a.toRadixString(16).padLeft(2, '0')}'.toUpperCase();
  }

  static List<String> findHexColors(String source) {
    final seen = <String>{};
    for (final m in _hexPattern.allMatches(source)) {
      seen.add(m.group(0)!.toUpperCase());
      if (seen.length >= 24) break;
    }
    return seen.toList();
  }
}
