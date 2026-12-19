enum DebloatCategory { video, music, iptv, tools }

class DebloatCatalogEntry {
  const DebloatCatalogEntry(this.id, this.category);
  final String id;
  final DebloatCategory category;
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
