import 'dart:convert';

class LunaJsonBatch {
  const LunaJsonBatch({required this.messages, required this.remainder});

  final List<Map<String, dynamic>> messages;
  final String remainder;
}

/// Extract complete JSON objects from luna-send output.
///
/// luna-send versions differ in whether they print compact one-line JSON or
/// indented multi-line JSON. Text before and after documents is ignored.
LunaJsonBatch extractLunaJsonObjects(String input) {
  final messages = <Map<String, dynamic>>[];
  var start = -1;
  var depth = 0;
  var inString = false;
  var escaped = false;

  for (var i = 0; i < input.length; i++) {
    final char = input[i];

    if (start < 0) {
      if (char == '{') {
        start = i;
        depth = 1;
        inString = false;
        escaped = false;
      }
      continue;
    }

    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (char == '\\') {
        escaped = true;
      } else if (char == '"') {
        inString = false;
      }
      continue;
    }

    if (char == '"') {
      inString = true;
    } else if (char == '{') {
      depth++;
    } else if (char == '}') {
      depth--;
      if (depth == 0) {
        try {
          final decoded = jsonDecode(input.substring(start, i + 1));
          if (decoded is Map) {
            messages.add(decoded.cast<String, dynamic>());
          }
        } catch (_) {
          // Ignore non-JSON brace groups in diagnostic output.
        }
        start = -1;
      }
    }
  }

  return LunaJsonBatch(
    messages: messages,
    remainder: start < 0 ? '' : input.substring(start),
  );
}
