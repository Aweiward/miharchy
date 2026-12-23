// The mock source of the bench's "net" fixture (fixture-net.py builds its jar): page lists and page images come from
// mocksite.py at $MIHARCHY_BENCH_SITE, through the source's own client, so the site counts every request core makes.
package miharchy.bench;

import eu.kanade.tachiyomi.source.model.*;
import java.util.*;
import kotlin.coroutines.Continuation;

public class BenchSource extends eu.kanade.tachiyomi.source.online.HttpSource {
    public String getName() { return "Bench Net"; }
    public String getLang() { return "en"; }
    public long getId() { return 4242L; }
    public boolean getSupportsLatest() { return false; }
    public String getBaseUrl() { return System.getenv("MIHARCHY_BENCH_SITE"); }
    public Object getPopularManga(int page, Continuation<? super MangasPage> c) { return new MangasPage(List.of(), false); }
    public Object getLatestUpdates(int page, Continuation<? super MangasPage> c) { return new MangasPage(List.of(), false); }
    public Object getSearchManga(int page, String query, FilterList filters, Continuation<? super MangasPage> c) { return new MangasPage(List.of(), false); }
    public Object getMangaUpdate(SManga manga, List<? extends SChapter> chapters, boolean d, boolean ch, Continuation<? super SMangaUpdate> c) { throw new IllegalStateException("not in the bench"); }
    // One GET for the list, as a real source makes: the site answers the page count.
    public Object getPageList(SChapter chapter, Continuation<? super List<Page>> c) {
        try (var in = new java.net.URI(getBaseUrl() + "/list" + chapter.getUrl()).toURL().openStream()) {
            int n = Integer.parseInt(new String(in.readAllBytes()).trim());
            List<Page> out = new ArrayList<>();
            for (int i = 0; i < n; i++) out.add(new Page(i, "", getBaseUrl() + "/page" + chapter.getUrl() + "/" + i, null));
            return out;
        } catch (Exception e) { throw new RuntimeException(e); }
    }
    public String getMangaUrl(SManga manga) { return getBaseUrl() + manga.getUrl(); }
    public String getChapterUrl(SChapter chapter) { return getBaseUrl() + chapter.getUrl(); }
}
