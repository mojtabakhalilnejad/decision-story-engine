import 'dart:convert';

import 'limits.dart';

/// `jsonDecode` silently keeps the last of two equal keys, so a reviewer and
/// the engine could read different stories. This rejects duplicate keys and
/// deep nesting first. Throws [FormatException] without quoting the source.
Object? decodeStrictJson(List<int> bytes) {
  final String source;
  try {
    source = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('not valid UTF-8');
  }
  _scan(source);
  try {
    return jsonDecode(source);
  } on FormatException catch (e) {
    throw FormatException('not valid JSON at offset ${e.offset}');
  }
}

/// Only has to be right for valid JSON: anything else fails in [jsonDecode].
void _scan(String source) {
  // One entry per open bracket: the keys of an object, or null for an array.
  final open = <Set<String>?>[];
  for (var i = 0; i < source.length; i++) {
    switch (source[i]) {
      case '{' || '[':
        open.add(source[i] == '{' ? {} : null);
        if (open.length > Limits.jsonDepth) {
          throw const FormatException('nested too deeply');
        }
      case '}' || ']':
        if (open.isNotEmpty) open.removeLast();
      case '"':
        final start = i;
        for (i++; i < source.length && source[i] != '"'; i++) {
          if (source[i] == r'\') i++;
        }
        if (i >= source.length) return;
        final end = i + 1;
        var next = end;
        while (next < source.length && ' \t\r\n'.contains(source[next])) {
          next++;
        }
        final keys = open.lastOrNull;
        if (keys == null || next >= source.length || source[next] != ':') {
          break;
        }
        final Object? key;
        try {
          key = jsonDecode(source.substring(start, end));
        } on FormatException {
          return;
        }
        if (!keys.add(key! as String)) {
          throw FormatException('duplicate key at offset $start');
        }
    }
  }
}
