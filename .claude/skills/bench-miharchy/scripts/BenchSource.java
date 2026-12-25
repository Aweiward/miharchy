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
    // GETs through the source's own client, as a real source makes them (its HTTP cache included): one for the list,
    // which answers the page count, and one for each page's image URL.
    private String get(String path) {
        try (var r = getClient().newCall(new okhttp3.Request.Builder().url(getBaseUrl() + path).build()).execute()) {
            return r.body().string().trim();
        } catch (java.io.IOException e) { throw new RuntimeException(e); }
    }
    public Object getImageUrl(Page page, Continuation<? super String> c) {
        get(page.getUrl());
        return getBaseUrl() + "/page" + page.getUrl().substring("/url".length());
    }
    public Object getPageList(SChapter chapter, Continuation<? super List<Page>> c) {
        int n = Integer.parseInt(get("/list" + chapter.getUrl()));
        List<Page> out = new ArrayList<>();
        for (int i = 0; i < n; i++) out.add(new Page(i, "/url" + chapter.getUrl() + "/" + i, null, null));
        return out;
    }
    public String getMangaUrl(SManga manga) { return getBaseUrl() + manga.getUrl(); }
    public String getChapterUrl(SChapter chapter) { return getBaseUrl() + chapter.getUrl(); }
}
