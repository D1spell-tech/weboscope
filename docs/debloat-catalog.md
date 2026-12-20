# Debloat catalogue

## Where the built-in list comes from

The built-in package-ID catalogue is maintained manually in
`lib/core/debloat_catalog.dart`. The app does not download this list from a
server or automatically synchronize it with Tellyscope or another debloat
project. Entries are common third-party webOS package IDs and are not an
exhaustive inventory of every app that can exist on every model or region.

The list is a matching aid, not an uninstall allowlist. On the selected TV,
Weboscope compares exact package IDs with the full
`com.webos.applicationManager/listApps` inventory. An app must be installed
and the TV must explicitly report `removable=true`; system apps are locked.
A custom entry cannot override the TV's removability metadata or these safety
checks.

## Custom list format

Users can add one app at a time in the Debloat screen or import a JSON file.
The custom list is stored in the phone app's local preferences and applies to
all TVs configured in Weboscope. An entry appears only on a TV where the
exact app ID is installed.

Example:

```json
{
  "version": 1,
  "apps": [
    {
      "id": "org.example.player",
      "category": "video"
    },
    {
      "id": "org.example.radio",
      "category": "music"
    }
  ]
}
```

Supported categories are `video`, `music`, `iptv` and `tools`. A list may
contain at most 500 entries and its JSON file must be no larger than 1 MiB.
Package IDs must contain only letters, digits, dots, underscores or hyphens.
System namespaces (`com.webos.`, `com.palm.`, `com.lge.` and
`org.webosbrew.`) are rejected. Duplicate IDs and IDs already in the
built-in catalogue are rejected.

The screen can copy the current custom list as JSON for backup or sharing.
Importing a file replaces the current custom list; it does not change the
built-in catalogue.

## Important

Adding an ID to a catalogue does not remove or hide an app by itself. It only
makes the installed app visible in Debloat. Uninstall is enabled only when the
TV reports the app as removable and does not identify it as a system app.
Removing an installed app may delete its data and is not reversible from
Weboscope; it may need to be reinstalled from the LG Content Store or an IPK.
