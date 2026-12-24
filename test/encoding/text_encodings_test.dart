import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/encoding/text_encodings.dart';

Uint8List bytesOf(List<int> list) => Uint8List.fromList(list);

void main() {
  group('AppEncoding keys and labels', () {
    test('key roundtrip and l10n key format', () {
      for (final e in AppEncoding.values) {
        expect(AppEncodingX.fromKey(e.key), e);
        expect(e.l10nKey, 'encodings.${e.key}');
        expect(e.shortLabel, isNotEmpty);
      }
      expect(AppEncodingX.fromKey('unknown'), AppEncoding.utf8);
      expect(AppEncodingX.fromKey(null), AppEncoding.utf8);
    });
  });

  group('TextEncodingCodec encode/decode', () {
    test('UTF-8 and UTF-8 BOM roundtrip', () {
      const text = 'Hello, dünya! 😀';
      final plain = TextEncodingCodec.encode(text, AppEncoding.utf8);
      expect(plain, utf8.encode(text));
      expect(TextEncodingCodec.decode(plain, AppEncoding.utf8), text);

      final bom = TextEncodingCodec.encode(text, AppEncoding.utf8Bom);
      expect(bom.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(TextEncodingCodec.decode(bom, AppEncoding.utf8Bom), text);
      // Utf8Decoder ignores a leading BOM by itself.
      expect(TextEncodingCodec.decode(bom, AppEncoding.utf8), text);
    });

    test('UTF-16 LE/BE roundtrip with BOM and surrogate pairs', () {
      const text = 'Hello Əhəd 😀';
      for (final enc in [AppEncoding.utf16le, AppEncoding.utf16be]) {
        final encoded = TextEncodingCodec.encode(text, enc);
        final expectedBom = enc == AppEncoding.utf16le ? [0xFF, 0xFE] : [0xFE, 0xFF];
        expect(encoded.sublist(0, 2), expectedBom, reason: enc.name);
        expect(TextEncodingCodec.decode(encoded, enc), text, reason: enc.name);
        // Decoder tolerates a missing BOM by using the requested endianness.
        expect(
          TextEncodingCodec.decode(Uint8List.fromList(encoded.sublist(2)), enc),
          text,
          reason: enc.name,
        );
      }
    });

    test('UTF-32 LE/BE roundtrip, BOM detection and BOM-less heuristic', () {
      const text = 'Hello Əhəd 😀';
      for (final enc in [AppEncoding.utf32le, AppEncoding.utf32be]) {
        final encoded = TextEncodingCodec.encode(text, enc);
        final expectedBom =
            enc == AppEncoding.utf32le ? [0xFF, 0xFE, 0x00, 0x00] : [0x00, 0x00, 0xFE, 0xFF];
        expect(encoded.sublist(0, 4), expectedBom, reason: enc.name);
        expect(TextEncodingCodec.decode(encoded, enc), text, reason: enc.name);
        expect(TextEncodingCodec.detectBom(encoded), enc, reason: enc.name);
        // Decoder tolerates a missing BOM by using the requested endianness.
        expect(
          TextEncodingCodec.decode(Uint8List.fromList(encoded.sublist(4)), enc),
          text,
          reason: enc.name,
        );
      }
      // BOM-less ASCII text is recognised by its three NUL bytes per code unit.
      final le =
          TextEncodingCodec.encode('hello', AppEncoding.utf32le).sublist(4);
      final be =
          TextEncodingCodec.encode('hello', AppEncoding.utf32be).sublist(4);
      expect(TextEncodingCodec.detectBom(le), AppEncoding.utf32le);
      expect(TextEncodingCodec.detectBom(be), AppEncoding.utf32be);
      // Surrogate / out-of-range code points decode to the replacement char.
      expect(
        TextEncodingCodec.decode(
          bytesOf([0x00, 0xD8, 0x00, 0x00]),
          AppEncoding.utf32le,
        ),
        '\uFFFD',
      );
      expect(TextEncodingCodec.byteCount('abc', AppEncoding.utf32le), 4 + 12);
      expect(TextEncodingCodec.byteCount('abc', AppEncoding.utf32be), 4 + 12);
    });

    test('single-byte encodings roundtrip supported characters', () {
      const latin = 'café ÆØå';
      expect(TextEncodingCodec.decode(TextEncodingCodec.encode(latin, AppEncoding.iso8859_1),
          AppEncoding.iso8859_1), latin);
      expect(
        TextEncodingCodec.decode(
            bytesOf([0x41, 0xE9]), AppEncoding.iso8859_1),
        'Aé',
      );
      // Unsupported characters degrade to '?' instead of throwing.
      expect(
        TextEncodingCodec.decode(
            TextEncodingCodec.encode('€', AppEncoding.iso8859_1),
            AppEncoding.iso8859_1),
        '?',
      );

      const russian = 'Привет, мир! Ёё';
      expect(
        TextEncodingCodec.decode(
            TextEncodingCodec.encode(russian, AppEncoding.windows1251),
            AppEncoding.windows1251),
        russian,
      );

      const turkish = 'İstanbul Şğıüöç';
      expect(
        TextEncodingCodec.decode(
            TextEncodingCodec.encode(turkish, AppEncoding.windows1254),
            AppEncoding.windows1254),
        turkish,
      );
    });

    test('undefined Win-125x slots decode to replacement char', () {
      expect(TextEncodingCodec.decode(bytesOf([0x98]), AppEncoding.windows1251), '\uFFFD');
      expect(TextEncodingCodec.decode(bytesOf([0x81]), AppEncoding.windows1254), '\uFFFD');
      expect(TextEncodingCodec.decode(bytesOf([0x8D]), AppEncoding.windows1254), '\uFFFD');
    });

    test('UTF-8 invalid bytes decode with replacement instead of throwing', () {
      final decoded = TextEncodingCodec.decode(bytesOf([0x41, 0xFF, 0x42]), AppEncoding.utf8);
      expect(decoded.startsWith('A'), isTrue);
      expect(decoded.endsWith('B'), isTrue);
      expect(decoded.contains('\uFFFD'), isTrue);
    });

    test('UTF-16 odd trailing byte is ignored safely', () {
      final encoded = TextEncodingCodec.encode('AB', AppEncoding.utf16le);
      final odd = Uint8List.fromList([...encoded, 0x00]);
      expect(TextEncodingCodec.decode(odd, AppEncoding.utf16le), 'AB');
    });

    test('byteCount matches encoded length', () {
      expect(TextEncodingCodec.byteCount('abc', AppEncoding.utf8), 3);
      expect(TextEncodingCodec.byteCount('abc', AppEncoding.utf8Bom), 6);
      expect(TextEncodingCodec.byteCount('abc', AppEncoding.utf16le), 2 + 6);
      expect(TextEncodingCodec.byteCount('abc', AppEncoding.utf16be), 2 + 6);
      expect(TextEncodingCodec.byteCount('abc', AppEncoding.iso8859_1), 3);
    });
  });

  group('TextEncodingCodec.detectBom', () {
    test('detects BOM-prefixed encodings', () {
      expect(
        TextEncodingCodec.detectBom(
            TextEncodingCodec.encode('hi', AppEncoding.utf8Bom)),
        AppEncoding.utf8Bom,
      );
      expect(
        TextEncodingCodec.detectBom(
            TextEncodingCodec.encode('hi', AppEncoding.utf16le)),
        AppEncoding.utf16le,
      );
      expect(
        TextEncodingCodec.detectBom(
            TextEncodingCodec.encode('hi', AppEncoding.utf16be)),
        AppEncoding.utf16be,
      );
    });

    test('falls back to UTF-8 for BOM-less ASCII and non-UTF-16 data', () {
      expect(TextEncodingCodec.detectBom(bytesOf([0x48, 0x69])), AppEncoding.utf8);
      expect(TextEncodingCodec.detectBom(bytesOf([0x41, 0x42, 0x43, 0x44])),
          AppEncoding.utf8);
    });

    test('heuristic detects BOM-less UTF-16 LE and BE ASCII text', () {
      final le = TextEncodingCodec.encode('Hello world', AppEncoding.utf16le).sublist(2);
      final be = TextEncodingCodec.encode('Hello world', AppEncoding.utf16be).sublist(2);
      expect(TextEncodingCodec.detectBom(Uint8List.fromList(le)), AppEncoding.utf16le);
      expect(TextEncodingCodec.detectBom(Uint8List.fromList(be)), AppEncoding.utf16be);
    });
  });
}
