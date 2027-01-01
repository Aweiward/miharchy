# Moving from Suwayomi

Miharchy 1.1 and older ran Suwayomi-Server. Miharchy now runs its own server, miharchy-core (ADR 0009). Two optional Setup steps move you over. Open Setup from **Settings → Setup** (clickable button) or with `:` then Setup. See [Setup](setup.md) for the other steps.

1. Move from Suwayomi (optional): if you used Miharchy 1.1 or older with Suwayomi-Server, copies its library, extensions, downloads, settings and sync state into miharchy-core, once. It only reads Suwayomi.
2. Stop Suwayomi (optional): stops and disables the old `miharchy-server` user service. The `suwayomi-server-bin` package and its data stay; remove them yourself (see Uninstall).

The `suwayomi-server-bin` package and its data stay on your disk. Remove them yourself: [Uninstall](uninstall.md) names the folders.
