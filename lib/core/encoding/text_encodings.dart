import 'dart:convert';
import 'dart:typed_data';

/// Supported file character encodings (pure-Dart, zero native plugin issues).
enum AppEncoding {
  utf8,
  utf8Bom,
  utf16le,
  utf16be,
  utf32le,
  utf32be,
  iso8859_1,
  windows1251,
  windows1254,
}

extension AppEncodingX on AppEncoding {
  String get key {
    switch (this) {
      case AppEncoding.utf8:
        return 'utf8';
      case AppEncoding.utf8Bom:
        return 'utf8Bom';
      case AppEncoding.utf16le:
        return 'utf16le';
      case AppEncoding.utf16be:
        return 'utf16be';
      case AppEncoding.utf32le:
        return 'utf32le';
      case AppEncoding.utf32be:
        return 'utf32be';
      case AppEncoding.iso8859_1:
        return 'iso8859_1';
      case AppEncoding.windows1251:
        return 'windows1251';
      case AppEncoding.windows1254:
        return 'windows1254';
    }
  }

  String get l10nKey => 'encodings.$key';

  String get shortLabel {
    switch (this) {
      case AppEncoding.utf8:
        return 'UTF-8';
      case AppEncoding.utf8Bom:
        return 'UTF-8 BOM';
      case AppEncoding.utf16le:
        return 'UTF-16 LE';
      case AppEncoding.utf16be:
        return 'UTF-16 BE';
      case AppEncoding.utf32le:
        return 'UTF-32 LE';
      case AppEncoding.utf32be:
        return 'UTF-32 BE';
      case AppEncoding.iso8859_1:
        return 'ISO-8859-1';
      case AppEncoding.windows1251:
        return 'Win-1251';
      case AppEncoding.windows1254:
        return 'Win-1254';
    }
  }

  static AppEncoding fromKey(String? value) {
    return AppEncoding.values.firstWhere(
      (e) => e.key == value,
      orElse: () => AppEncoding.utf8,
    );
  }
}

class TextEncodingCodec {
  TextEncodingCodec._();

  /// Detect BOM when opening a raw file.
  static AppEncoding detectBom(Uint8List bytes) {
    // UTF-32 BOMs must be checked before UTF-16 LE: FF FE 00 00 starts with
    // the UTF-16 LE BOM prefix FF FE.
    if (bytes.length >= 4 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xFE &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x00) {
      return AppEncoding.utf32le;
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x00 &&
        bytes[1] == 0x00 &&
        bytes[2] == 0xFE &&
        bytes[3] == 0xFF) {
      return AppEncoding.utf32be;
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return AppEncoding.utf8Bom;
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return AppEncoding.utf16le;
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return AppEncoding.utf16be;
    }
    // BOM-less UTF-32 heuristic: ASCII-range text has three NUL bytes per
    // four-byte code unit. Must run before the UTF-16 heuristic.
    if (bytes.length >= 8 && bytes.length % 4 == 0) {
      final phaseZeros = [0, 0, 0, 0];
      for (var i = 0; i < bytes.length; i++) {
        if (bytes[i] == 0) phaseZeros[i % 4]++;
      }
      final quads = bytes.length ~/ 4;
      bool mostly(int z) => z > quads * 0.4;
      bool rarely(int z) => z < quads * 0.1;
      if (mostly(phaseZeros[1]) &&
          mostly(phaseZeros[2]) &&
          mostly(phaseZeros[3]) &&
          rarely(phaseZeros[0])) {
        return AppEncoding.utf32le;
      }
      if (mostly(phaseZeros[0]) &&
          mostly(phaseZeros[1]) &&
          mostly(phaseZeros[2]) &&
          rarely(phaseZeros[3])) {
        return AppEncoding.utf32be;
      }
    }
    // BOM-less UTF-16 heuristic: ASCII-range text has alternating NUL bytes.
    if (bytes.length >= 4 && bytes.length.isEven) {
      var evenZeros = 0;
      var oddZeros = 0;
      for (var i = 0; i < bytes.length; i++) {
        if (bytes[i] != 0) continue;
        if (i.isEven) {
          evenZeros++;
        } else {
          oddZeros++;
        }
      }
      final pairs = bytes.length ~/ 2;
      if (oddZeros > pairs * 0.4 && evenZeros < pairs * 0.1) {
        return AppEncoding.utf16le;
      }
      if (evenZeros > pairs * 0.4 && oddZeros < pairs * 0.1) {
        return AppEncoding.utf16be;
      }
    }
    return AppEncoding.utf8;
  }

  static String decode(Uint8List bytes, AppEncoding encoding) {
    switch (encoding) {
      case AppEncoding.utf8:
        return utf8.decode(bytes, allowMalformed: true);
      case AppEncoding.utf8Bom:
        final offset = (bytes.length >= 3 &&
                bytes[0] == 0xEF &&
                bytes[1] == 0xBB &&
                bytes[2] == 0xBF)
            ? 3
            : 0;
        return utf8.decode(bytes.sublist(offset), allowMalformed: true);
      case AppEncoding.utf16le:
        return _decodeUtf16(bytes, littleEndian: true);
      case AppEncoding.utf16be:
        return _decodeUtf16(bytes, littleEndian: false);
      case AppEncoding.utf32le:
        return _decodeUtf32(bytes, littleEndian: true);
      case AppEncoding.utf32be:
        return _decodeUtf32(bytes, littleEndian: false);
      case AppEncoding.iso8859_1:
        return latin1.decode(bytes, allowInvalid: true);
      case AppEncoding.windows1251:
        return _decodeSingleByte(bytes, _win1251High);
      case AppEncoding.windows1254:
        return _decodeSingleByte(bytes, _win1254High);
    }
  }

  static Uint8List encode(String text, AppEncoding encoding) {
    switch (encoding) {
      case AppEncoding.utf8:
        return Uint8List.fromList(utf8.encode(text));
      case AppEncoding.utf8Bom:
        final body = utf8.encode(text);
        return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...body]);
      case AppEncoding.utf16le:
        return _encodeUtf16(text, littleEndian: true);
      case AppEncoding.utf16be:
        return _encodeUtf16(text, littleEndian: false);
      case AppEncoding.utf32le:
        return _encodeUtf32(text, littleEndian: true);
      case AppEncoding.utf32be:
        return _encodeUtf32(text, littleEndian: false);
      case AppEncoding.iso8859_1:
        return Uint8List.fromList(
          text.codeUnits.map((c) => c <= 0xFF ? c : 0x3F).toList(),
        );
      case AppEncoding.windows1251:
        return _encodeSingleByte(text, _win1251Reverse);
      case AppEncoding.windows1254:
        return _encodeSingleByte(text, _win1254Reverse);
    }
  }

  static int byteCount(String text, AppEncoding encoding) =>
      encode(text, encoding).length;

  static String _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
    var start = 0;
    if (bytes.length >= 2) {
      if (littleEndian && bytes[0] == 0xFF && bytes[1] == 0xFE) start = 2;
      if (!littleEndian && bytes[0] == 0xFE && bytes[1] == 0xFF) start = 2;
    }
    final units = <int>[];
    for (var i = start; i + 1 < bytes.length; i += 2) {
      final unit = littleEndian
          ? (bytes[i] | (bytes[i + 1] << 8))
          : ((bytes[i] << 8) | bytes[i + 1]);
      units.add(unit);
    }
    return String.fromCharCodes(units);
  }

  static Uint8List _encodeUtf16(String text, {required bool littleEndian}) {
    final out = BytesBuilder(copy: false);
    if (littleEndian) {
      out.add([0xFF, 0xFE]);
    } else {
      out.add([0xFE, 0xFF]);
    }
    for (final unit in text.codeUnits) {
      final lo = unit & 0xFF;
      final hi = (unit >> 8) & 0xFF;
      if (littleEndian) {
        out.add([lo, hi]);
      } else {
        out.add([hi, lo]);
      }
    }
    return out.toBytes();
  }

  static String _decodeUtf32(Uint8List bytes, {required bool littleEndian}) {
    var start = 0;
    if (bytes.length >= 4) {
      if (littleEndian &&
          bytes[0] == 0xFF &&
          bytes[1] == 0xFE &&
          bytes[2] == 0x00 &&
          bytes[3] == 0x00) {
        start = 4;
      }
      if (!littleEndian &&
          bytes[0] == 0x00 &&
          bytes[1] == 0x00 &&
          bytes[2] == 0xFE &&
          bytes[3] == 0xFF) {
        start = 4;
      }
    }
    final codePoints = <int>[];
    for (var i = start; i + 3 < bytes.length; i += 4) {
      final cp = littleEndian
          ? (bytes[i] |
              (bytes[i + 1] << 8) |
              (bytes[i + 2] << 16) |
              (bytes[i + 3] << 24))
          : ((bytes[i] << 24) |
              (bytes[i + 1] << 16) |
              (bytes[i + 2] << 8) |
              bytes[i + 3]);
      if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) {
        codePoints.add(0xFFFD);
      } else {
        codePoints.add(cp);
      }
    }
    return String.fromCharCodes(codePoints);
  }

  static Uint8List _encodeUtf32(String text, {required bool littleEndian}) {
    final out = BytesBuilder(copy: false);
    if (littleEndian) {
      out.add([0xFF, 0xFE, 0x00, 0x00]);
    } else {
      out.add([0x00, 0x00, 0xFE, 0xFF]);
    }
    for (final cp in text.runes) {
      if (littleEndian) {
        out.add([
          cp & 0xFF,
          (cp >> 8) & 0xFF,
          (cp >> 16) & 0xFF,
          (cp >> 24) & 0xFF,
        ]);
      } else {
        out.add([
          (cp >> 24) & 0xFF,
          (cp >> 16) & 0xFF,
          (cp >> 8) & 0xFF,
          cp & 0xFF,
        ]);
      }
    }
    return out.toBytes();
  }

  static String _decodeSingleByte(Uint8List bytes, List<int> highTable) {
    final buffer = StringBuffer();
    for (final b in bytes) {
      if (b < 0x80) {
        buffer.writeCharCode(b);
      } else {
        final mapped = highTable[b - 0x80];
        // Undefined C1 slots (e.g. 0x98 in Win-1251) become U+FFFD, not controls.
        buffer.writeCharCode(mapped >= 0x80 && mapped <= 0x9F ? 0xFFFD : mapped);
      }
    }
    return buffer.toString();
  }

  static Uint8List _encodeSingleByte(String text, Map<int, int> reverse) {
    final out = Uint8List(text.length);
    for (var i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code < 0x80) {
        out[i] = code;
      } else {
        out[i] = reverse[code] ?? 0x3F; // '?'
      }
    }
    return out;
  }

  // Windows-1251 (0x80..0xFF)
  static const List<int> _win1251High = [
    0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021,
    0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F,
    0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x0098, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F,
    0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7,
    0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407,
    0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7,
    0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457,
    0x0410, 0x0411, 0x0412, 0x0413, 0x0414, 0x0415, 0x0416, 0x0417,
    0x0418, 0x0419, 0x041A, 0x041B, 0x041C, 0x041D, 0x041E, 0x041F,
    0x0420, 0x0421, 0x0422, 0x0423, 0x0424, 0x0425, 0x0426, 0x0427,
    0x0428, 0x0429, 0x042A, 0x042B, 0x042C, 0x042D, 0x042E, 0x042F,
    0x0430, 0x0431, 0x0432, 0x0433, 0x0434, 0x0435, 0x0436, 0x0437,
    0x0438, 0x0439, 0x043A, 0x043B, 0x043C, 0x043D, 0x043E, 0x043F,
    0x0440, 0x0441, 0x0442, 0x0443, 0x0444, 0x0445, 0x0446, 0x0447,
    0x0448, 0x0449, 0x044A, 0x044B, 0x044C, 0x044D, 0x044E, 0x044F,
  ];

  // Windows-1254 (Turkish, 0x80..0xFF)
  static const List<int> _win1254High = [
    0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D, 0x008E, 0x008F,
    0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x009E, 0x0178,
    0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
    0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
    0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
    0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
    0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
    0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
    0x011E, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7,
    0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x0130, 0x015E, 0x00DF,
    0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
    0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
    0x011F, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7,
    0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x0131, 0x015F, 0x00FF,
  ];

  static final Map<int, int> _win1251Reverse = {
    for (var i = 0; i < _win1251High.length; i++) _win1251High[i]: i + 0x80,
  };

  static final Map<int, int> _win1254Reverse = {
    for (var i = 0; i < _win1254High.length; i++) _win1254High[i]: i + 0x80,
  };
}
