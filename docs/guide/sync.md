# Sync with Mihon, TachiyomiSY or Komikku

The sync works with Mihon and with Mihon-compatible apps, such as TachiyomiSY and Komikku. The steps below use Mihon's menu names.

1. In Mihon, turn on automatic backups (More → Settings → Data and storage).
2. Mihon writes automatic backups to the `autobackup` folder inside its storage location (shown on the same screen). Share that `autobackup` folder itself with the desktop sync folder, for example with Syncthing.
3. Click **Sync** in the left nav rail (which shows a live status dot when running, held, or failed), or press `s` in the window or the mark's popup, to sync. Miharchy merges the newest phone backup and writes `miharchy-<time>.tachibk` into the sync folder.
4. In Mihon, restore the newest `miharchy-*.tachibk`: More → Settings → Data and storage → Restore backup.

Settings → Phone sync shows the age of the last phone backup, whether the phone restored the newest desktop backup, and what is left to do. Click the row (or press Enter) to list the changes a restore brings and the ones to repeat by hand, with clickable **Apply**, **Restore**, and **Close** buttons in the Sync and Restore panels. The mark's popup says when the phone is behind (three phone backups since a desktop change, with no restore) or sent no backup for over 3 days.

A Mihon restore only adds: it cannot remove a manga from the library, take it out of every category, mark a chapter unread, remove a bookmark or lower the last page read. After a sync the window lists those changes. Repeat them on the phone.

What transfers, and what does not:

- Extensions do not transfer. Install them on each side.
- Downloads stay on the device that downloaded them.
- Custom covers do not transfer.
- Settings that only a fork has are lost: saved searches, hidden categories, the Feed, the library grouping and merged entries.
- A restore only adds, on either side, as the paragraph above says.
