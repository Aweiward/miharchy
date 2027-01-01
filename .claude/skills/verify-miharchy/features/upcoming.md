# Upcoming

The Upcoming screen (#446, Mihon's Upcoming): library manga still publishing whose next chapter is expected today or later, grouped under Today, Tomorrow or the date, soonest first.

## Sub-features
- The line above the list counts the library manga left out ("N library manga are left out: no estimate, past due, or finished."), or names the failure when a reload fails. With no manga to list, the same text stands in the middle of the view instead.
- `j`/`k` or the arrows move, `Enter` opens the manga detail, `r` reloads, `Esc`/`Backspace` go back to Updates. It reloads each time it shows.
- Core's `upcoming.list` answers `{ mangas: [{ id, title, thumbnailUrl, coverFile, nextUpdate, day }], leftOutCount }`: library manga with `remote_status` 1 (ongoing) or 4 (publishing finished; on hiatus, 6, is left out) and `state_chapter_next_update` at or after local midnight. The release period (`updates.md`, `manga.md`) sets `nextUpdate`.

## How to get to it (user POV)
Updates (`2`), then `c`. Or the palette's "Upcoming" (`root.run("view.upcoming")`).

## Seeding varied state
No route sets a manga's status or next update; write them into `$RUN/core/data/core.db` while core runs (ms):
```sh
sqlite3 <RUN>/core/data/core.db "UPDATE manga SET remote_status=1, state_chapter_next_update=$(date -d 'today 12:00' +%s)000 WHERE id=<A>; UPDATE manga SET remote_status=4, state_chapter_next_update=$(date -d 'tomorrow 12:00' +%s)000 WHERE id=<B>; UPDATE manga SET remote_status=2, state_chapter_next_update=$(date -d 'today 12:00' +%s)000 WHERE id=<C>; UPDATE manga SET remote_status=1, state_chapter_next_update=$(date -d 'yesterday 12:00' +%s)000 WHERE id=<D>"
```
A and B list (Today, Tomorrow); C (finished) and D (past due) make `leftOutCount` 2. A manga at status 6 (on hiatus) is left out too: on 2026-12-21 one due tomorrow did not list, while a status 4 one did.

## Driving it with drive.sh
```js
[
 [3000, function() { root.run("view.updates") }],
 [1000, function() { key("c") }],
 [2000, function() { log("list", upcomingView.entries.map(function(e) { return [e.title, e.day] })); log("head", [upcomingView.upcoming.state, upcomingView.headText]); grab("upcoming") }],
 [500, function() { key("j") }],
 [500, function() { log("cursor", upcomingView.cursor); key("Enter") }],
 [1500, function() { log("detail", [mangaDetail.open, mangaDetail.detail.manga.title]); key("Esc") }],
 [1500, function() { log("back", root.view); key("Esc") }],
 [800, function() { log("after", root.view); done() }]
]
```
Read back: `core.sh api upcoming.list '{}' | jq -c '{leftOutCount, m: [.mangas[] | [.id, .title, .day]]}'` must match `list`. Run on 2026-12-12 with the seed above on local-source manga: `[["Alpha","2026-12-12"],["Beta","2026-12-13"]]`, `leftOutCount` 2; `Enter` on the second row opened Beta; `Esc` closed the detail (view still `upcoming`), the next `Esc` went to `updates`.

## Gotchas
- A library update or a `manga.refresh` computes the next update and the status again: seed after it, not before.
- `Esc` from the detail lands back on Upcoming, not Updates.
- The day groups use local time; a seed at 12:00 keeps clear of midnight.
