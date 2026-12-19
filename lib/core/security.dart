import 'models.dart';

class SecurityPolicy {
  static const _storageRootNames = <String>{
    'internal',
    'usb', 'usb0', 'usb1', 'usb2', 'usb3', 'usb4', 'usb5',
    'usb6', 'usb7', 'usb8', 'usb9',
    'external', 'external0', 'external1', 'external2', 'external3',
    'sdcard', 'userdata',
  };

  static String normalizeDevicePath(String path) {
    if (path.isEmpty || !path.startsWith('/') ||
        path.contains(String.fromCharCode(92)) || path.contains(String.fromCharCode(0))) {
      throw TvError('Путь должен быть абсолютным и не содержать управляющих символов');
    }
    final parts = <String>[];
    for (final part in path.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') throw TvError('Переход через .. запрещён');
      if (part.runes.any((r) => r < 32 || r == 127)) {
        throw TvError('В пути обнаружены управляющие символы');
      }
      parts.add(part);
    }
    return parts.isEmpty ? '/' : '/' + parts.join('/');
  }

  static bool isSafeStoragePath(String path) {
    final normalized = normalizeDevicePath(path);
    if (normalized == '/media') return true;
    return _storageRootNames.any((name) {
      final root = '/media/' + name;
      return normalized == root || normalized.startsWith(root + '/');
    });
  }

  static bool isStorageRoot(String path) {
    final normalized = normalizeDevicePath(path);
    return _storageRootNames.any((name) => normalized == '/media/' + name);
  }

  static bool isAllowedStorageEntry(
    String parent,
    String name, {
    required bool isDirectory,
    required bool allowUnsafeMode,
  }) {
    if (name.isEmpty || name == '.' || name == '..' ||
        name.contains('/') || name.contains(String.fromCharCode(92)) ||
        name.runes.any((r) => r < 32 || r == 127)) {
      return false;
    }
    if (allowUnsafeMode) return true;
    final parentPath = normalizeDevicePath(parent);
    if (parentPath == '/media') {
      return isDirectory && _storageRootNames.contains(name);
    }
    final candidate = parentPath == '/' ? '/' + name : parentPath + '/' + name;
    return isSafeStoragePath(candidate);
  }

  static String validateDevicePath(String path, {required bool allowUnsafeMode}) {
    final normalized = normalizeDevicePath(path);
    if (!allowUnsafeMode && !isSafeStoragePath(normalized)) {
      throw TvError('Безопасный режим разрешает доступ только к /media/internal и подключённым накопителям');
    }
    return normalized;
  }

  static String validateShellCommand(String command, {required bool allowUnsafeMode}) {
    if (command.trim().isEmpty) throw TvError('Пустая команда');
    if (command.length > 512) throw TvError('Команда превышает лимит 512 символов');
    if (allowUnsafeMode) return command;

    final tokens = _tokenize(command);
    if (tokens.isEmpty) throw TvError('Пустая команда');
    final executable = tokens.first;
    final args = tokens.skip(1).toList();

    bool onlyOptions(Set<String> allowed) =>
        args.isEmpty || args.every(allowed.contains);

    bool pathArguments({Set<String> options = const {}, bool requirePath = true}) {
      var pathCount = 0;
      for (final arg in args) {
        if (arg.startsWith('-')) {
          if (!options.contains(arg)) return false;
        } else {
          try {
            validateDevicePath(arg, allowUnsafeMode: false);
          } on TvError {
            return false;
          }
          pathCount++;
        }
      }
      return !requirePath || pathCount > 0;
    }

    final allowed = switch (executable) {
      'pwd' || 'whoami' || 'id' || 'uptime' || 'date' || 'free' || 'ps' =>
        args.isEmpty,
      'uname' => onlyOptions({'-a', '-r', '-m', '-s'}),
      'df' => onlyOptions({'-h', '-k', '-P'}),
      'getprop' => args.isEmpty ||
          (args.length == 1 && RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(args.single)),
      'ls' => pathArguments(options: {'-a', '-l', '-la', '-al', '-h', '-lh', '-lah', '-lha'}),
      'du' => pathArguments(options: {'-h', '-s', '-sh', '-hs'}),
      'stat' => pathArguments(),
      'cat' => args.isNotEmpty && args.every((arg) =>
          RegExp(r'\.(txt|log|json|xml|ini|cfg|conf|md|csv)$', caseSensitive: false).hasMatch(arg) &&
          _isSafePathToken(arg)),
      _ => false,
    };

    if (!allowed) {
      throw TvError(
        'Команда запрещена в безопасном режиме. Разрешены только команды просмотра '
        'системной информации и чтения текстовых файлов внутри хранилища. '
        'Pipes, перенаправления, скрипты и команды изменения системы заблокированы.',
      );
    }
    return command;
  }

  static List<String> shellPathArguments(String command, {required bool allowUnsafeMode}) {
    if (allowUnsafeMode) return const [];
    final tokens = _tokenize(command);
    if (tokens.isEmpty) return const [];
    if (!const {'ls', 'du', 'stat', 'cat'}.contains(tokens.first)) return const [];
    return tokens.skip(1).where((arg) => !arg.startsWith('-')).toList();
  }

  static bool _isSafePathToken(String path) {
    try {
      validateDevicePath(path, allowUnsafeMode: false);
      return true;
    } on TvError {
      return false;
    }
  }

  static List<String> _tokenize(String input) {
    final forbidden = ';|&><' + String.fromCharCode(96) +
        String.fromCharCode(36) + '(){}[]*?!' + String.fromCharCode(92);
    final result = <String>[];
    final token = StringBuffer();
    String? quote;
    var active = false;
    for (final rune in input.runes) {
      final char = String.fromCharCode(rune);
      if (rune < 32 || rune == 127 || forbidden.contains(char)) {
        throw TvError('Shell-операторы, перенаправления, подстановки и спецсимволы запрещены в безопасном режиме');
      }
      if (quote != null) {
        if (char == quote) {
          quote = null;
        } else {
          token.write(char);
        }
        active = true;
        continue;
      }
      if (char == "'" || char == '"') {
        quote = char;
        active = true;
      } else if (char.trim().isEmpty) {
        if (active) {
          result.add(token.toString());
          token.clear();
          active = false;
        }
      } else {
        token.write(char);
        active = true;
      }
    }
    if (quote != null) throw TvError('Незакрытая кавычка в команде');
    if (active) result.add(token.toString());
    if (result.any((part) => part.isEmpty) || result.length > 32) {
      throw TvError('Некорректная команда или слишком много аргументов');
    }
    return result;
  }
}
