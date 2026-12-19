# Weboscope security model

## Default mode

The default mode is safe mode. Its state is stored as a local application preference and defaults to disabled for unrestricted access (safe mode on) when no preference exists.

- The shell uses an allowlist of read-only commands. It rejects command chaining, pipes, redirections, substitutions, shell scripts, unknown executables and writes.
- Paths entered into allowlisted shell commands must be absolute and resolve inside internal storage or a recognized USB storage root.
- The SFTP browser is limited to `/media/internal` and recognized USB/external storage roots. It rejects traversal segments, checks resolved paths, and does not display symbolic links.
- Recursive folder deletion and deletion of a storage root are disabled.

The Debloat page changes the webOS launcher block-list only. It does not uninstall app packages. Restore operations remove only entries recorded in Weboscope's per-device journal; entries hidden by other tools are left unchanged.

## Advanced mode

The collapsed **Advanced settings** section at the bottom of Settings contains the opt-in switch. It is off by default and enabling it requires confirmation. When enabled, arbitrary shell commands run as root and the file browser can navigate outside the safe storage roots. This mode should remain off unless the operator understands the consequences.

The separate unencrypted-WS option is also kept inside this collapsed section and requires confirmation before enabling.

## Important limitation

Weboscope connects to the television's SSH server as `root`. The app-level restrictions protect operations initiated through Weboscope's normal UI; they are not an operating-system sandbox and cannot restrict another SSH client that authenticates to the same root account. Keep SSH access on a trusted LAN and protect the root credentials.
