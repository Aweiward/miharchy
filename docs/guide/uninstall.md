# Uninstall

Remove Miharchy in this order. Each command names one file or one thing; none deletes a folder of your data.

1. Stop the server and disable it:

   ```sh
   systemctl --user disable --now miharchy-core
   ```

2. Remove the server unit and the app launcher entry. If you came from Suwayomi, also remove `~/.config/systemd/user/miharchy-server.service`:

   ```sh
   rm ~/.config/systemd/user/miharchy-core.service ~/.local/share/applications/miharchy.desktop
   systemctl --user daemon-reload
   ```

3. Open `~/.config/hypr/bindings.lua` and delete the two lines Setup added, the peek key and the next key. In them, `/home/you` is your home folder:

   ```lua
   o.bind("SUPER + M", "Miharchy peek", "'/home/you/.config/omarchy/plugins/miharchy/window/miharchy' peek")
   o.bind("SUPER + CTRL + M", "Miharchy next manga", "'/home/you/.config/omarchy/plugins/miharchy/window/miharchy' peek-next")
   ```

   If you moved a key, or added the line yourself with another key, the line still holds `miharchy' peek` or `miharchy' peek-next`. Delete it too.

4. If you added FlareSolverr, remove its container and then the image it ran:

   ```sh
   image=$(docker inspect -f '{{.Image}}' miharchy-flaresolverr)
   docker rm -f miharchy-flaresolverr
   docker image rm "$image"
   ```

5. Remove the plugin:

   ```sh
   omarchy plugin remove miharchy
   ```

These folders stay. Delete them yourself when you no longer want what they hold:

- `~/.config/miharchy`: the server's address and secret (`core.json`), your `keys.json` if you wrote one, and `server.json` from a Suwayomi install.
- `~/.local/share/miharchy`: the server's library, downloads, backups, settings and sync baselines (`core/`) and its build (`core-app/`, `core-src/`), and the native page view and WebView helper (`native/`). A Suwayomi install also left `suwayomi/` (with its password in `server.conf`), `helper/`, `sync-src/` and `sync/` there.
- Your sync folder: the phone backups and the backups Miharchy wrote for the phone.
- `~/Pictures/Miharchy`, or your "Save pages to" folder: the pages and reading cards you saved.
- `~/.gradle`: Gradle and the libraries the server build downloaded. Other projects may use it too.

Files under `$XDG_RUNTIME_DIR/miharchy` go at logout.

The packages Setup installed stay: `jdk-openjdk`, `qt6-websockets`, `qt6-webengine` if you built the WebView helper, and `syncthing` with its user service, plus `suwayomi-server-bin` if an older Miharchy installed it. Other programs may need them. Syncthing keeps the phone and the folder you paired, and keeps syncing them after you remove Miharchy. To stop that, open Syncthing's web page (`http://127.0.0.1:8384` unless you changed its address), then:

1. Next to your sync folder, choose Edit, then Remove. Removing the folder from Syncthing deletes none of its files.
2. Next to your phone, choose Edit, then Remove, unless you share other folders with it.
3. On the phone, remove the folder and the desktop from Syncthing-Fork's list too. Syncthing on the desktop cannot do that for you.

If you use Syncthing for nothing else, you can then stop its service:

```sh
systemctl --user disable --now syncthing
```
