# Next chapters for offline reading

Press `d` on the Library (or click **Download** on the selection bar or `…` menu) to download the next chapters of many manga at once, for example before a trip. The command acts on the selected manga. With no selection, it acts on every manga the category tab shows. To do the same for every manga in Up next, open the palette (`:`) and run "Download next chapters of Up next". Open the download queue anytime from **Downloads** (with its live queue count badge) in the left nav rail or with `D`.

A menu opens with the rows of a manga's download menu (`U`): the next chapter, the next 2, 5, 10 or 25, a number you type, all unread chapters, or all bookmarked chapters. The menu opens on the row you chose last time.

1. Miharchy fetches the chapter list of each manga from its source, one manga at a time.
2. For each manga, it takes the next unread chapters by that manga's chapter filters and excluded scanlators.
3. It queues only the chapters that are not on disk yet. A manga whose next chapters are on disk already gets nothing.
4. The download queue opens.

"Next 2" means the next 2 unread chapters, so a chapter already on disk counts toward the 2. A manga's `U` menu uses the same rule. Downloaded only has no effect on the choice. If a source fails to give its chapter list, Miharchy uses the chapters the server already has.

The download queue groups rows by source with clickable controls to pause, resume, reorder, cancel, or clear. Under **Settings → Downloads & folders**, configure **Sources downloading at once** and **Pages downloading at once per chapter** to download several sources and pages at once.

The download queue shows one summary line for the last download of this kind, for example "Next 2 chapters of Action: 38 on disk, 4 failed". The line counts only the chapters this download queued, plus each manga whose chapter list could not be fetched. Under the line, each such manga shows why it failed, and each failed chapter shows its reason in its row. Press `r` on the summary line to queue all its failed chapters again, or `r` on one failed row to retry that chapter. When no chapter of the download is queued or downloading any more, a desktop notification gives the same summary, once. The summary lives in the window only: closing the window drops it, and the server keeps downloading.
