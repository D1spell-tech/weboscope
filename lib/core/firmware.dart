String? firmwareVersionFromSystemInfo(Map<String, dynamic> info) {
  final direct = info['firmwareVersion']?.toString().trim();
  if (direct != null && direct.isNotEmpty && direct.toLowerCase() != 'null') {
    return direct;
  }

  final major = info['major_ver']?.toString().trim();
  final minor = info['minor_ver']?.toString().trim();
  if (major != null &&
      minor != null &&
      RegExp(r'^\d{1,2}$').hasMatch(major) &&
      RegExp(r'^\d{1,3}(?:\.\d{1,3})?$').hasMatch(minor)) {
    return major.padLeft(2, '0') + '.' + minor;
  }
  return null;
}

String? webOsVersionFromSystemInfo(Map<String, dynamic> info) {
  for (final key in ['sdkVersion', 'webOSVersion', 'webosVersion']) {
    final value = info[key]?.toString().trim();
    if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
      return value;
    }
  }
  return null;
}

String? modelNameFromSystemInfo(Map<String, dynamic> info) {
  for (final key in ['modelName', 'model_name']) {
    final value = info[key]?.toString().trim();
    if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
      return value;
    }
  }
  return null;
}
