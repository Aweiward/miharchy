# Peek

Press `SUPER + M` from any workspace. Miharchy opens over it as a peek, on the next chapter of the first manga in Up next. Up next lists your library manga in this order:

1. A manga whose next chapter you left half read.
2. A manga you started that has at most 5 unread chapters.
3. A manga with an unread update from the last 7 days.

Inside the first two groups, the manga you read last comes first; in the third, the newest update. Up next leaves out a manga whose source is not installed, and a manga you hid on History until it gets a new update. Each manga's chapter filters pick its next chapter.

Press `SUPER + M` again to hide it. Switching workspaces hides it too, and the next press brings it back on the same page.

Press `SUPER + CTRL + M` to show the peek on the next manga in Up next, at its next chapter. Each press moves one manga on, and after the last manga it starts again at the first. With the reader closed, the first press opens the second manga. The keys walk Up next in the order it had at your first press, so the manga you just read does not jump back to the front. If the reader shows a manga that is not in Up next, the key opens the first manga.

- The peek lives on its own Hyprland special workspace, `special:miharchy`, like Omarchy's scratchpad.
- If the window is already open on a normal workspace, the key focuses it there and resumes. It never moves a window you placed.
- With nothing left to read, the peek opens the Library with its search.
- From a terminal: `~/.config/omarchy/plugins/miharchy/window/miharchy peek`, or `peek-next` for the next manga.

Up next also appears as a card row at the top of the [Library](library.md) view and in the mark's popup (which lists the first 3 manga above the new chapters). Each row shows the next chapter and why the manga is there: the page you reached ("p. 4 / 20"), the chapters left ("3 left"), or the age of its newest update ("new 2d"). Press Enter or click a row to open that chapter in the peek. `SUPER + CTRL + M` then goes on from that manga.

**Catch-up.** A peek reads at most 3 chapters of one manga in a row. After the third, the reader stops on the chapter transition page, says "Caught up on 3 chapters" and names the next manga in Up next. Click **Continue** (or press `c`) to go on with this manga anyway, or click **Next manga** (or press `n`) to open the next manga, as `SUPER + CTRL + M` would. Every peek that opens a manga, `n`, `SUPER + CTRL + M` and the popup's Up next rows too, starts a new count. Change the number, or turn it off, with the Settings row "Catch-up". A chapter counts when you read on past its end, in Incognito mode too. A chapter you open from the Library, Updates, History or the popup's new chapters is a normal read and never stops.
