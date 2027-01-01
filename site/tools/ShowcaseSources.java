// Showcase extension: four offline open-licensed sources backed by $MIHARCHY_SHOWCASE_ASSETS
// (catalog.tsv, chapters.tsv, catalog/). Every image request is answered from disk in the
// OkHttp interceptor and never calls chain.proceed(), so zero requests leave 127.0.0.1.
package miharchy.showcase;

import android.content.Context;
import androidx.preference.*;
import eu.kanade.tachiyomi.source.*;
import eu.kanade.tachiyomi.source.model.*;
import eu.kanade.tachiyomi.source.online.HttpSource;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import kotlin.coroutines.Continuation;
import okhttp3.*;

public class ShowcaseSources implements SourceFactory {
    static final String SITE = "https://showcase.invalid";
    static final int PAGE = 40;

    static Path root() {
        String env = System.getenv("MIHARCHY_SHOWCASE_ASSETS");
        if (env == null || env.isEmpty()) throw new IllegalStateException("MIHARCHY_SHOWCASE_ASSETS is not set");
        return Path.of(env);
    }

    static int stageRank(String s) {
        if (s == null || s.isEmpty()) return 3;
        switch (s.trim()) {
            case "A": return 0;
            case "B": return 1;
            case "C": return 2;
            default: return 3;
        }
    }

    static int activeStage() {
        try {
            Path f = root().resolve("stage");
            if (Files.isRegularFile(f)) return stageRank(Files.readString(f, StandardCharsets.UTF_8));
        } catch (IOException ignored) {}
        return 3;
    }

    static long anchorMs() {
        try {
            Path f = root().resolve("anchor_ms");
            if (Files.isRegularFile(f)) return Long.parseLong(Files.readString(f, StandardCharsets.UTF_8).trim());
        } catch (Exception ignored) {}
        return System.currentTimeMillis();
    }

    static void logNet(String line) {
        String p = System.getenv("MIHARCHY_SHOWCASE_NETLOG");
        if (p == null || p.isEmpty()) return;
        try {
            Path path = Path.of(p);
            if (path.getParent() != null) Files.createDirectories(path.getParent());
            Files.writeString(path, line + "\n", StandardCharsets.UTF_8, StandardOpenOption.CREATE, StandardOpenOption.APPEND);
        } catch (IOException ignored) {}
    }

    public List<Source> createSources() {
        return List.of(new Showcase(8001L, "open-comics-archive", "Open Comics Archive", "en"));
    }

    public static class FreeCulture implements SourceFactory {
        public FreeCulture() {}
        public List<Source> createSources() {
            return List.of(new Showcase(8002L, "free-culture-press", "Free Culture Press", "en"));
        }
    }

    public static class PublicDomain implements SourceFactory {
        public PublicDomain() {}
        public List<Source> createSources() {
            return List.of(new Showcase(8003L, "public-domain-vault", "Public Domain Vault", "en"));
        }
    }

    public static class QuadrinhosLivres implements SourceFactory {
        public QuadrinhosLivres() {}
        public List<Source> createSources() {
            return List.of(new Showcase(8004L, "quadrinhos-livres", "Quadrinhos Livres", "pt-BR"));
        }
    }

    static class Select extends Filter.Select<String> { Select(String name, String... values) { super(name, values, 0); } }
    static class Tri extends Filter.TriState { Tri(String name) { super(name, 0); } }
    static class Check extends Filter.CheckBox { Check(String name) { super(name, false); } }
    static class Group extends Filter.Group<Filter<?>> { Group(String name, List<Filter<?>> rows) { super(name, rows); } }
    static class Sort extends Filter.Sort { Sort(String name, String... values) { super(name, values, new Filter.Sort.Selection(0, false)); } }

    static class Entry {
        final String source, slug, title, cover, author, artist, genre, format, license, description;
        final int status, order;
        Entry(String[] f, int order) {
            this.source = f[0]; this.slug = f[1]; this.title = f[2]; this.cover = f[3];
            this.author = f[4]; this.artist = f[5]; this.genre = f[6]; this.format = f[7];
            this.status = Integer.parseInt(f[8]); this.license = f[9]; this.description = f[10].replace("\\n", "\n");
            this.order = order;
        }
        SManga toSManga() {
            SManga m = SManga.Companion.create();
            m.setUrl("/m/" + slug);
            m.setTitle(title);
            m.setThumbnail_url(SITE + "/" + cover);
            m.setAuthor(author);
            m.setArtist(artist);
            m.setGenre(genre);
            m.setDescription(description);
            m.setStatus(status);
            m.setInitialized(true);
            return m;
        }
    }

    static class ChapterRow {
        final String slug, name, stage;
        final double number;
        final long daysAgo;
        final List<String> pages;
        ChapterRow(String[] f) {
            this.slug = f[0];
            this.number = Double.parseDouble(f[1]);
            this.name = f[2];
            this.stage = f[3];
            this.daysAgo = Long.parseLong(f[4]);
            this.pages = f.length > 5 && !f[5].isEmpty() ? Arrays.asList(f[5].split("\\|")) : List.of();
        }
    }

    static class Showcase extends HttpSource implements ConfigurableSource {
        final long id;
        final String slug, name, lang;

        Showcase(long id, String slug, String name, String lang) {
            this.id = id; this.slug = slug; this.name = name; this.lang = lang;
        }

        public long getId() { return id; }
        public String getName() { return name; }
        public String getLang() { return lang; }
        public boolean getSupportsLatest() { return true; }
        public String getBaseUrl() { return SITE; }
        public boolean getSupportsRelatedMangas() { return true; }

        public OkHttpClient getClient() {
            return new OkHttpClient.Builder().addInterceptor(chain -> {
                Request req = chain.request();
                String host = req.url().host();
                if (!"showcase.invalid".equals(host)) {
                    logNet("BLOCKED " + req.url());
                    throw new IOException("ShowcaseSources blocked non-local request: " + req.url());
                }
                String rel = req.url().encodedPath().substring(1);
                Path file = root().resolve(rel).normalize();
                if (!file.startsWith(root().normalize()) || !Files.isRegularFile(file)) {
                    logNet("LOCAL_DISK 404 " + rel);
                    return new Response.Builder().request(req).protocol(Protocol.HTTP_1_1).code(404).message("Not Found")
                        .body(ResponseBody.create(new byte[0], MediaType.parse("text/plain"))).build();
                }
                byte[] body = Files.readAllBytes(file);
                String mime = rel.endsWith(".png") ? "image/png" : rel.endsWith(".webp") ? "image/webp" : "image/jpeg";
                logNet("LOCAL_DISK 200 " + rel);
                return new Response.Builder().request(req).protocol(Protocol.HTTP_1_1).code(200).message("OK")
                    .body(ResponseBody.create(body, MediaType.parse(mime))).build();
            }).build();
        }

        List<Entry> entries() {
            try {
                List<Entry> out = new ArrayList<>();
                int idx = 0;
                for (String line : Files.readAllLines(root().resolve("catalog.tsv"), StandardCharsets.UTF_8)) {
                    if (line.isEmpty() || line.startsWith("#")) continue;
                    String[] f = line.split("\t", -1);
                    if (f.length >= 11 && f[0].equals(slug)) out.add(new Entry(f, idx++));
                }
                return out;
            } catch (IOException e) { throw new RuntimeException(e); }
        }

        List<ChapterRow> chaptersFor(String mangaSlug) {
            try {
                int maxStage = activeStage();
                List<ChapterRow> out = new ArrayList<>();
                for (String line : Files.readAllLines(root().resolve("chapters.tsv"), StandardCharsets.UTF_8)) {
                    if (line.isEmpty() || line.startsWith("#")) continue;
                    String[] f = line.split("\t", -1);
                    if (f.length >= 6 && f[0].equals(mangaSlug) && stageRank(f[3]) <= maxStage) {
                        out.add(new ChapterRow(f));
                    }
                }
                return out;
            } catch (IOException e) { throw new RuntimeException(e); }
        }

        MangasPage page(List<Entry> all, int page) {
            int a = Math.min(all.size(), (page - 1) * PAGE), b = Math.min(all.size(), page * PAGE);
            List<SManga> out = new ArrayList<>();
            for (Entry e : all.subList(a, b)) out.add(e.toSManga());
            return new MangasPage(out, b < all.size());
        }

        public Object getPopularManga(int page, Continuation<? super MangasPage> c) { return page(entries(), page); }

        public Object getLatestUpdates(int page, Continuation<? super MangasPage> c) {
            List<Entry> all = new ArrayList<>(entries());
            Collections.reverse(all);
            return page(all, page);
        }

        public Object getSearchManga(int page, String query, FilterList filters, Continuation<? super MangasPage> c) {
            List<Entry> hits = new ArrayList<>(entries());
            if (query != null && !query.isBlank()) {
                String q = query.toLowerCase(Locale.ROOT);
                hits.removeIf(e -> !e.title.toLowerCase(Locale.ROOT).contains(q) && !e.author.toLowerCase(Locale.ROOT).contains(q));
            }
            String formatWant = "Any";
            String licenseWant = "Any";
            boolean onlyCompleted = false;
            int sortIdx = 0;
            boolean sortAsc = false;
            List<String> incGenres = new ArrayList<>();
            List<String> excGenres = new ArrayList<>();
            if (filters != null) {
                for (Filter<?> flt : filters) {
                    if (flt instanceof Select) {
                        Select sel = (Select) flt;
                        String val = sel.getValues()[sel.getState()];
                        if ("Format".equals(sel.getName())) formatWant = val;
                        if ("License".equals(sel.getName())) licenseWant = val;
                    } else if (flt instanceof Check) {
                        Check chk = (Check) flt;
                        if ("Only completed".equals(chk.getName())) onlyCompleted = Boolean.TRUE.equals(chk.getState());
                    } else if (flt instanceof Sort) {
                        Sort srt = (Sort) flt;
                        Filter.Sort.Selection st = srt.getState();
                        if (st != null) { sortIdx = st.getIndex(); sortAsc = st.getAscending(); }
                    } else if (flt instanceof Group) {
                        Group grp = (Group) flt;
                        for (Filter<?> child : grp.getState()) {
                            if (child instanceof Tri) {
                                Tri t = (Tri) child;
                                if (t.isIncluded()) incGenres.add(t.getName().toLowerCase(Locale.ROOT));
                                if (t.isExcluded()) excGenres.add(t.getName().toLowerCase(Locale.ROOT));
                            }
                        }
                    }
                }
            }
            final String fWant = formatWant, lWant = licenseWant;
            final boolean comp = onlyCompleted;
            hits.removeIf(e -> {
                if (!"Any".equals(fWant) && !e.format.equalsIgnoreCase(fWant)) return true;
                if ("CC0 / CC BY / CC BY-SA".equals(lWant) && !e.license.contains("CC")) return true;
                if ("Public Domain".equals(lWant) && !e.license.toLowerCase(Locale.ROOT).contains("public domain")) return true;
                if (comp && e.status != 2) return true;
                String gl = e.genre.toLowerCase(Locale.ROOT);
                for (String g : incGenres) if (!gl.contains(g)) return true;
                for (String g : excGenres) if (gl.contains(g)) return true;
                return false;
            });
            if (sortIdx == 1) {
                hits.sort(Comparator.comparing(e -> e.title.toLowerCase(Locale.ROOT)));
                if (!sortAsc) Collections.reverse(hits);
            } else if (sortIdx == 2) {
                hits.sort(Comparator.comparingInt(e -> chaptersFor(e.slug).size()));
                if (!sortAsc) Collections.reverse(hits);
            } else if (sortAsc) {
                Collections.reverse(hits);
            }
            return page(hits, page);
        }

        public Object fetchRelatedMangaList(SManga manga, Continuation<? super List<? extends SManga>> c) {
            List<SManga> out = new ArrayList<>();
            for (Entry e : entries()) {
                if (!("/m/" + e.slug).equals(manga.getUrl())) out.add(e.toSManga());
                if (out.size() >= 6) break;
            }
            return out;
        }

        public Object getMangaUpdate(SManga manga, List<? extends SChapter> old, boolean details, boolean chapters, Continuation<? super SMangaUpdate> c) {
            String mSlug = manga.getUrl().startsWith("/m/") ? manga.getUrl().substring(3) : manga.getUrl();
            SManga found = manga;
            for (Entry e : entries()) if (e.slug.equals(mSlug)) { found = e.toSManga(); break; }
            long anchor = anchorMs();
            List<ChapterRow> rows = chaptersFor(mSlug);
            // Mihon expects newest chapters first in getChapterList.
            rows.sort((a, b) -> Double.compare(b.number, a.number));
            List<SChapter> list = new ArrayList<>();
            for (ChapterRow r : rows) {
                SChapter ch = SChapter.Companion.create();
                ch.setUrl("/c/" + mSlug + "/" + (int) r.number);
                ch.setName(r.name);
                ch.setChapter_number((float) r.number);
                ch.setScanlator(name);
                ch.setDate_upload(anchor - r.daysAgo * 86_400_000L);
                list.add(ch);
            }
            return new SMangaUpdate(found, list);
        }

        public Object getPageList(SChapter chapter, Continuation<? super List<Page>> c) {
            // url: /c/<slug>/<num>
            String[] parts = chapter.getUrl().split("/");
            if (parts.length < 4) return List.of();
            String mSlug = parts[2];
            int num = Integer.parseInt(parts[3]);
            for (ChapterRow r : chaptersFor(mSlug)) {
                if ((int) r.number == num) {
                    List<Page> out = new ArrayList<>();
                    for (int i = 0; i < r.pages.size(); i++) {
                        out.add(new Page(i, "", SITE + "/" + r.pages.get(i), null));
                    }
                    return out;
                }
            }
            return List.of();
        }

        public FilterList getFilterList() {
            List<Filter<?>> genres = new ArrayList<>();
            for (String g : List.of("Adventure", "Classic", "Comedy", "Drama", "Educational", "Fantasy", "Mystery", "Sci-Fi", "Slice of Life")) {
                genres.add(new Tri(g));
            }
            return new FilterList(List.of(
                new Filter.Header("Open-licensed & public domain catalog"),
                new Select("Format", "Any", "Series", "One shot", "Long strip"),
                new Select("License", "Any", "CC0 / CC BY / CC BY-SA", "Public Domain"),
                new Sort("Sort by", "Popularity", "Title", "Chapters"),
                new Filter.Separator(""),
                new Check("Only completed"),
                new Group("Genres", genres)
            ));
        }

        public void setupPreferenceScreen(PreferenceScreen screen) {
            Context context = screen.getContext();
            ListPreference quality = new ListPreference(context);
            quality.setKey("quality"); quality.setTitle("Image quality"); quality.setSummary("%s");
            quality.setEntries(new CharSequence[] {"Original", "Balanced"}); quality.setEntryValues(new CharSequence[] {"full", "balanced"});
            quality.setDefaultValue("full");
            screen.addPreference(quality);
        }

        public String getMangaUrl(SManga manga) { return SITE + "/title" + manga.getUrl(); }
        public String getChapterUrl(SChapter chapter) { return SITE + "/chapter" + chapter.getUrl(); }
    }
}
