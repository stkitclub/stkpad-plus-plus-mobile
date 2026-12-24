import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stkpad_mobile/core/tools/dev_utils.dart';

void main() {
  group('DevUtils encoding', () {
    test('base64 roundtrip handles unicode and whitespace', () {
      const input = 'Texnologiya hər kəs üçün! 🚀';
      final encoded = DevUtils.base64EncodeText(input);
      expect(DevUtils.base64DecodeText(encoded), input);
      expect(DevUtils.base64DecodeText(' $encoded\n'), input);
    });

    test('base64 rejects malformed input', () {
      expect(() => DevUtils.base64DecodeText('***not-base64***'),
          throwsFormatException);
    });

    test('url encoding roundtrip and malformed escape', () {
      const input = 'a b/c?d=ə&f';
      final encoded = DevUtils.urlEncodeText(input);
      expect(encoded, isNot(contains(' ')));
      expect(DevUtils.urlDecodeText(encoded), input);
      expect(() => DevUtils.urlDecodeText('%E0%A4%A'), throwsArgumentError);
    });
  });

  group('DevUtils hashing', () {
    test('known digest values', () {
      expect(DevUtils.sha256Hash('abc'),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(DevUtils.sha1Hash('abc'),
          'a9993e364706816aba3e25717850c26c9cd0d89d');
      expect(DevUtils.md5Hash('abc'), '900150983cd24fb0d6963f7d28e17f72');
    });
  });

  group('DevUtils hex colors', () {
    test('parses CSS #RGB, #RRGGBB and #RRGGBBAA', () {
      expect(DevUtils.parseHexColor('#fff'), const Color(0xFFFFFFFF));
      expect(DevUtils.parseHexColor('color: #0071FE;'), const Color(0xFF0071FE));
      expect(DevUtils.parseHexColor('#FF000080'), const Color(0x80FF0000));
      expect(DevUtils.parseHexColor('no color here'), isNull);
      expect(DevUtils.parseHexColor('#12'), isNull);
    });

    test('formats uppercase #RRGGBB and keeps alpha when translucent', () {
      expect(DevUtils.toHexString(const Color(0xFFABCDEF)), '#ABCDEF');
      expect(DevUtils.toHexString(const Color(0xFF0071FE)), '#0071FE');
      expect(DevUtils.toHexString(const Color(0x800071FE)), '#0071FE80');
      expect(DevUtils.toHexString(const Color(0x00000000)), '#00000000');
    });

    test('finds unique colors case-insensitively', () {
      const source = 'a #fff b #FFFFFF c #0071fe d #abc e #abc';
      final found = DevUtils.findHexColors(source);
      expect(found, containsAll(['#FFF', '#0071FE', '#ABC']));
      expect(found.where((c) => c == '#ABC').length, 1);
    });
  });
}
