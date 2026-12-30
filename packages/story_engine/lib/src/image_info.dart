import 'dart:typed_data';

typedef ImageInfo = ({int width, int height});

/// Reads the size of a still PNG or WebP from its header. Returns null for any
/// other format, a truncated header or an animation.
ImageInfo? readImageInfo(Uint8List bytes) => _png(bytes) ?? _webp(bytes);

bool _tag(Uint8List b, int offset, String tag) {
  if (offset + tag.length > b.length) return false;
  for (var i = 0; i < tag.length; i++) {
    if (b[offset + i] != tag.codeUnitAt(i)) return false;
  }
  return true;
}

ImageInfo? _png(Uint8List b) {
  if (b.length < 45 || b[0] != 0x89 || !_tag(b, 1, 'PNG\r\n\x1a\n')) {
    return null;
  }
  final data = ByteData.sublistView(b);
  if (!_tag(b, 12, 'IHDR')) return null;
  var offset = 8;
  var complete = false;
  while (offset + 12 <= b.length) {
    final length = data.getUint32(offset);
    if (_tag(b, offset + 4, 'acTL')) return null;
    if (_tag(b, offset + 4, 'IEND')) {
      complete = offset + 12 == b.length;
      break;
    }
    offset += 12 + length;
  }
  if (!complete) return null;
  return (width: data.getUint32(16), height: data.getUint32(20));
}

ImageInfo? _webp(Uint8List b) {
  if (b.length < 30 || !_tag(b, 0, 'RIFF') || !_tag(b, 8, 'WEBP')) return null;
  final data = ByteData.sublistView(b);
  if (data.getUint32(4, Endian.little) + 8 != b.length) return null;
  int u16(int at) => data.getUint16(at, Endian.little);
  int u24(int at) => u16(at) | b[at + 2] << 16;
  if (_tag(b, 12, 'VP8 ')) {
    if (b[23] != 0x9d || b[24] != 0x01 || b[25] != 0x2a) return null;
    return (width: u16(26) & 0x3fff, height: u16(28) & 0x3fff);
  }
  if (_tag(b, 12, 'VP8L')) {
    if (b[20] != 0x2f) return null;
    final bits = data.getUint32(21, Endian.little);
    return (width: (bits & 0x3fff) + 1, height: (bits >> 14 & 0x3fff) + 1);
  }
  if (_tag(b, 12, 'VP8X')) {
    if (b[20] & 0x02 != 0) return null;
    return (width: u24(24) + 1, height: u24(27) + 1);
  }
  return null;
}
