import 'dart:convert';

enum DebloatCategory { video, music, iptv, tools }

class DebloatCatalogEntry {
  const DebloatCatalogEntry(
    this.id,
    this.category, {
    this.custom = false,
  });

  final String id;
  final DebloatCategory category;
  final bool custom;

  Map<String, String> toJson() => {
    'id': id,
    'category': category.name,
  };
}

const customDebloatListVersion = 1;

void validateCustomDebloatEntry(DebloatCatalogEntry entry) {
  final id = entry.id.trim();
  if (id != entry.id ||
      !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,255}$').hasMatch(id)) {
    throw FormatException('Invalid package ID: $id');
  }
  final normalized = id.toLowerCase();
  if (normalized.startsWith('com.webos.') ||
      normalized.startsWith('com.palm.') ||
      normalized.startsWith('com.lge.') ||
      normalized.startsWith('org.webosbrew.')) {
    throw FormatException('System package IDs cannot be added: $id');
  }
  if (!DebloatCategory.values.contains(entry.category)) {
    throw FormatException('Unknown category for $id');
  }
}

List<DebloatCatalogEntry> parseCustomDebloatList(String source) {
  if (utf8.encode(source).length > 1024 * 1024) {
    throw const FormatException('Custom Debloat list exceeds 1 MB');
  }
  final decoded = jsonDecode(source);
  if (decoded is! Map ||
      decoded['version'] != customDebloatListVersion ||
      decoded['apps'] is! List) {
    throw const FormatException(
      'Expected JSON object with version: 1 and an apps array',
    );
  }
  final rows = decoded['apps'] as List;
  if (rows.length > 500) {
    throw const FormatException('Custom Debloat list may contain at most 500 entries');
  }

  final entries = <DebloatCatalogEntry>[];
  final ids = <String>{};
  for (final raw in rows) {
    if (raw is! Map) {
      throw const FormatException('Each custom list item must be an object');
    }
    final rawId = raw['id'];
    final rawCategory = raw['category'];
    if (rawId is! String || rawCategory is! String) {
      throw const FormatException('Each custom list item needs string id and category fields');
    }
    final id = rawId.trim();
    final categoryName = rawCategory.trim().toLowerCase();
    final category = DebloatCategory.values
        .where((value) => value.name == categoryName)
        .firstOrNull;
    if (category == null) {
      throw FormatException('Unknown category for $id: $categoryName');
    }
    final entry = DebloatCatalogEntry(id, category, custom: true);
    validateCustomDebloatEntry(entry);
    if (!ids.add(id.toLowerCase())) {
      throw FormatException('Duplicate package ID: $id');
    }
    entries.add(entry);
  }
  return entries;
}

String encodeCustomDebloatList(List<DebloatCatalogEntry> entries) {
  return const JsonEncoder.withIndent('  ').convert({
    'version': customDebloatListVersion,
    'apps': entries.map((entry) => entry.toJson()).toList(),
  });
}

/// Curated, optional third-party apps commonly found on LG webOS TVs.
/// Entries are shown only when the exact ID is installed and the TV marks
/// the package as removable. Built-in LG/system apps are not part of this list.
const debloatCatalog = <DebloatCatalogEntry>[
  // Video and streaming.
  DebloatCatalogEntry('netflix', DebloatCategory.video),
  DebloatCatalogEntry('Netflix', DebloatCategory.video),
  DebloatCatalogEntry('amazon', DebloatCategory.video),
  DebloatCatalogEntry('com.disney.disneyplus-prod', DebloatCategory.video),
  DebloatCatalogEntry('com.wbd.stream', DebloatCategory.video),
  DebloatCatalogEntry('com.hbo.hbomax', DebloatCategory.video),
  DebloatCatalogEntry('com.discovery.dplus', DebloatCategory.video),
  DebloatCatalogEntry('com.cbs-all-access.webapp.prod', DebloatCategory.video),
  DebloatCatalogEntry('com.peacock.tv', DebloatCategory.video),
  DebloatCatalogEntry('com.plutotv.app', DebloatCategory.video),
  DebloatCatalogEntry('hulu', DebloatCategory.video),
  DebloatCatalogEntry('com.movenetworks.app.sling-tv-sling-production', DebloatCategory.video),
  DebloatCatalogEntry('cdp-30', DebloatCategory.video),
  DebloatCatalogEntry('com.tubitv.ott.tubi', DebloatCategory.video),
  DebloatCatalogEntry('imdbtv', DebloatCategory.video),
  DebloatCatalogEntry('com.funimation.webapp', DebloatCategory.video),
  DebloatCatalogEntry('com.britbox.webos', DebloatCategory.video),
  DebloatCatalogEntry('com.viki.lg', DebloatCategory.video),
  DebloatCatalogEntry('com.amcplus1.app', DebloatCategory.video),
  DebloatCatalogEntry('com.starz.app.starz-lgtv', DebloatCategory.video),
  DebloatCatalogEntry('vix', DebloatCategory.video),
  DebloatCatalogEntry('vudu', DebloatCategory.video),

  // Music and audio.
  DebloatCatalogEntry('spotify-beehive', DebloatCategory.music),
  DebloatCatalogEntry('com.apple.applemusic', DebloatCategory.music),
  DebloatCatalogEntry('com.theadelab.amclient-lg', DebloatCategory.music),
  DebloatCatalogEntry('pandora.lgerp.app', DebloatCategory.music),
  DebloatCatalogEntry('sir.12465.3738', DebloatCategory.music),

  // IPTV players; removing an app does not cancel the provider subscription.
  DebloatCatalogEntry('siptv', DebloatCategory.iptv),
  DebloatCatalogEntry('smartstb', DebloatCategory.iptv),
  DebloatCatalogEntry('com.smartone-iptv.app', DebloatCategory.iptv),
  DebloatCatalogEntry('com.iptvsmarters.app', DebloatCategory.iptv),
  DebloatCatalogEntry('com.duplexiptv.app', DebloatCategory.iptv),
  DebloatCatalogEntry('com.ssiptv.app', DebloatCategory.iptv),

  // Other third-party apps.
  DebloatCatalogEntry('amazon.alexa', DebloatCategory.tools),
  DebloatCatalogEntry('amazon.alexa.view', DebloatCategory.tools),
  DebloatCatalogEntry('com.apple.appletv.web', DebloatCategory.tools),
  DebloatCatalogEntry('com.apple.appletv', DebloatCategory.tools),
  DebloatCatalogEntry('com.tiktok.app.tv', DebloatCategory.tools),
  DebloatCatalogEntry('tv.twitch.tv.starshot.lg', DebloatCategory.tools),
  DebloatCatalogEntry('de.2kit.castbrowserlg', DebloatCategory.tools),
  DebloatCatalogEntry('com.instantbits.cast.webvideo', DebloatCategory.tools),
  DebloatCatalogEntry('com.comcast.app', DebloatCategory.tools),
];
