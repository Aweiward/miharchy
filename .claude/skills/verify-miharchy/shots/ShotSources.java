// The shots' mock extension: four sources over the generated catalog in $MIHARCHY_SHOTS (catalog.tsv, covers/, pages/).
// The client answers every request from those files, so no request leaves the machine.
package miharchy.shots;

import android.content.Context;
import androidx.preference.*;
import eu.kanade.tachiyomi.source.*;
import eu.kanade.tachiyomi.source.model.*;
import eu.kanade.tachiyomi.source.online.HttpSource;
import java.nio.file.*;
import java.util.*;
import kotlin.coroutines.Continuation;
import okhttp3.*;

public class ShotSources implements SourceFactory {
    static final Path ROOT = Path.of(System.getenv("MIHARCHY_SHOTS"));
    static final String SITE = "https://shots.invalid";
    static final int PAGE = 40;

    public List<Source> createSources() {
        return List.of(new Shot(7001L, "Paper Lantern", "en", 0), new Shot(7002L, "Ember Scans", "en", 25),
            new Shot(7003L, "Harbor Comics", "es", 50), new Shot(7004L, "Fog Archive", "en", -1));
    }

    static class Select extends Filter.Select<String> { Select(String name, String... values) { super(name, values, 0); } }
    static class Text extends Filter.Text { Text(String name) { super(name, ""); } }
    static class Tri extends Filter.TriState { Tri(String name) { super(name, 0); } }
    static class Check extends Filter.CheckBox { Check(String name) { super(name, false); } }
    static class Group extends Filter.Group<Filter<?>> { Group(String name, List<Filter<?>> rows) { super(name, rows); } }
    static class Sort extends Filter.Sort { Sort(String name, String... values) { super(name, values, new Filter.Sort.Selection(0, false)); } }

    public static class TinTheater implements SourceFactory {
        public TinTheater() {}
        public List<Source> createSources() { return List.of(new Shot(7005L, "Tin Theater", "en", 70)); }
    }

    static class Shot extends HttpSource implements ConfigurableSource {
        final long id;
        final String name, lang;
        final int from;   // where this source starts in the catalog; -1: the source that always fails

        Shot(long id, String name, String lang, int from) { this.id = id; this.name = name; this.lang = lang; this.from = from; }

        public long getId() { return id; }
        public String getName() { return name; }
        public String getLang() { return lang; }
        public boolean getSupportsLatest() { return true; }
        public String getBaseUrl() { return SITE; }
        public boolean getSupportsRelatedMangas() { return true; }

        public OkHttpClient getClient() {
            return new OkHttpClient.Builder().addInterceptor(chain -> {
                byte[] body = Files.readAllBytes(ROOT.resolve(chain.request().url().encodedPath().substring(1)));
                return new Response.Builder().request(chain.request()).protocol(Protocol.HTTP_1_1).code(200).message("OK")
                    .body(ResponseBody.create(body, MediaType.parse("image/jpeg"))).build();
            }).build();
        }

        List<SManga> catalog() {
            if (from < 0) throw new IllegalStateException("HTTP error 503");
            try {
                List<SManga> all = new ArrayList<>();
                for (String line : Files.readAllLines(ROOT.resolve("catalog.tsv"))) {
                    String[] f = line.split("\t");
                    SManga m = SManga.Companion.create();
                    m.setUrl(f[0]); m.setTitle(f[1]); m.setThumbnail_url(SITE + "/covers/" + f[2]); m.setAuthor(f[3]);
                    m.setGenre(f[4]); m.setDescription(f[5]); m.setStatus(1); m.setInitialized(true);
                    all.add(m);
                }
                Collections.rotate(all, -from);
                return all;
            } catch (java.io.IOException e) { throw new RuntimeException(e); }
        }

        MangasPage page(List<SManga> all, int page) {
            int a = Math.min(all.size(), (page - 1) * PAGE), b = Math.min(all.size(), page * PAGE);
            return new MangasPage(new ArrayList<>(all.subList(a, b)), b < all.size());
        }

        public Object getPopularManga(int page, Continuation<? super MangasPage> c) { return page(catalog(), page); }
        public Object getLatestUpdates(int page, Continuation<? super MangasPage> c) {
            List<SManga> all = catalog();
            Collections.reverse(all);
            return page(all, page);
        }
        public Object getSearchManga(int page, String query, FilterList filters, Continuation<? super MangasPage> c) {
            List<SManga> hits = new ArrayList<>(catalog());
            hits.removeIf(m -> !m.getTitle().toLowerCase().contains(query.toLowerCase()));
            return page(hits, page);
        }
        public Object fetchRelatedMangaList(SManga manga, Continuation<? super List<? extends SManga>> c) { return catalog().subList(5, 17); }

        public Object getMangaUpdate(SManga manga, List<? extends SChapter> old, boolean details, boolean chapters, Continuation<? super SMangaUpdate> c) {
            SManga found = manga;
            for (SManga m : catalog()) if (m.getUrl().equals(manga.getUrl())) found = m;
            List<SChapter> list = new ArrayList<>();
            for (int n = manga.getUrl().equals("/m/050") ? 0 : 24; n > 0; n--) {
                SChapter ch = SChapter.Companion.create();
                ch.setUrl(manga.getUrl() + "/" + n); ch.setName("Chapter " + n); ch.setChapter_number(n);
                ch.setScanlator(n % 3 == 0 ? "Lamp Room" : "Night Ferry");
                ch.setDate_upload(1767000000000L + n * 1209600000L);
                list.add(ch);
            }
            return new SMangaUpdate(found, list);
        }

        public Object getPageList(SChapter chapter, Continuation<? super List<Page>> c) {
            List<Page> out = new ArrayList<>();
            for (int i = 0; i < 12; i++) out.add(new Page(i, "", String.format("%s/pages/%03d.jpg", SITE, i), null));
            return out;
        }

        public FilterList getFilterList() {
            List<Filter<?>> genres = new ArrayList<>();
            for (String g : List.of("Adventure", "Comedy", "Drama", "Fantasy", "Mystery", "Slice of life")) genres.add(new Tri(g));
            return new FilterList(List.of(new Filter.Header("Filters do not combine with every search"), new Text("Author"),
                new Select("Format", "Any", "Series", "One shot", "Long strip"), new Sort("Sort by", "Popularity", "Latest", "Title"),
                new Filter.Separator(""), new Check("Only completed"), new Group("Genres", genres)));
        }

        public void setupPreferenceScreen(PreferenceScreen screen) {
            Context context = screen.getContext();
            ListPreference quality = new ListPreference(context);
            quality.setKey("quality"); quality.setTitle("Image quality"); quality.setSummary("%s");
            quality.setEntries(new CharSequence[] {"Original", "Data saver"}); quality.setEntryValues(new CharSequence[] {"full", "saver"});
            quality.setDefaultValue("full");
            SwitchPreferenceCompat titles = new SwitchPreferenceCompat(context);
            titles.setKey("titles"); titles.setTitle("Use original titles"); titles.setSummary("Shows each manga under its first title"); titles.setDefaultValue(true);
            EditTextPreference group = new EditTextPreference(context);
            group.setKey("group"); group.setTitle("Hidden group"); group.setSummary("Chapters of this group stay out of the list"); group.setDefaultValue("");
            screen.addPreference(quality); screen.addPreference(titles); screen.addPreference(group);
        }

        public String getMangaUrl(SManga manga) { return SITE + "/title" + manga.getUrl(); }
        public String getChapterUrl(SChapter chapter) { return SITE + "/chapter" + chapter.getUrl(); }
    }
}
