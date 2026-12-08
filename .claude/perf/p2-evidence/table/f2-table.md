# Final table f2 (summarize.py, rep 0 out). Labels p2-fin-f2-<arm>. Arms: base 61a02ae, e327 e327a78, head 32c7d9f native, qml HEAD MIHARCHY_NATIVE_PAGES=0, nomod HEAD with no module, uhead HEAD + Updates head of rows.

```
| scenario | metric | p2-fin-f2-base | p2-fin-f2-e327 | p2-fin-f2-head | p2-fin-f2-qml | p2-fin-f2-nomod | p2-fin-f2-uhead |
|---|---|---|---|---|---|---|---|
| coldstart-2000 | coldstart.firstFrame | 375 (366–408) | 375 (372–411) | 251 (246–294) | 254 (245–284) | 287 (247–297) | n/a |
| coldstart-2000 | coldstart.rows | 877 (871–885) | 709 (698–713) | 521 (512–534) | 522 (512–529) | 524 (518–536) | n/a |
| coldstart-2000 | coldstart.whole | 877 (871–885) | 709 (698–713) | 521 (512–534) | 522 (512–529) | 524 (518–536) | n/a |
| coldstart-2000 | coldstart.rowsAtDriver | 877 (871–885) | 724 (712–727) | 534 (524–547) | 528 (520–539) | 530 (526–544) | n/a |
| coldstart-2000 | coldstart.covers | 3303 (3289–3324) | 2988 (2983–3021) | 2192 (2166–2216) | 2188 (2155–2206) | 2166 (2151–2213) | n/a |
| coldstart-2000 | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) |
| coldstart-2000 | fsync max ms (worst rep) | 0 | 0 | 13 (12–21) | 24 (23–26) | 15 (15–18) | n/a |
| coldstart-2000 | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | 0 | n/a |
| coldstart-2000w | coldstart.firstFrame | 376 (374–415) | 375 (373–380) | 269 (247–289) | 286 (240–307) | 248 (239–286) | n/a |
| coldstart-2000w | coldstart.rows | 885 (881–891) | 722 (720–734) | 521 (516–544) | 521 (519–544) | 522 (516–538) | n/a |
| coldstart-2000w | coldstart.whole | 885 (881–891) | 722 (720–734) | 521 (516–544) | 521 (519–544) | 522 (516–538) | n/a |
| coldstart-2000w | coldstart.rowsAtDriver | 885 (881–891) | 800 (796–811) | 538 (532–560) | 534 (530–554) | 535 (527–550) | n/a |
| coldstart-2000w | coldstart.covers | 3316 (3299–3372) | 1022 (1015–1030) | 837 (828–858) | 828 (826–845) | 831 (825–853) | n/a |
| coldstart-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) |
| coldstart-2000w | fsync max ms (worst rep) | 0 | 0 | 26 (24–39) | 13 (13–17) | 18 (15–21) | n/a |
| coldstart-2000w | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | 0 | n/a |
| coldstart-5000w | coldstart.firstFrame | 377 (370–405) | 385 (377–420) | 252 (240–282) | 245 (229–281) | 246 (236–279) | n/a |
| coldstart-5000w | coldstart.rows | 1454 (1438–1456) | 1035 (1025–1064) | 749 (746–768) | 753 (746–762) | 748 (745–781) | n/a |
| coldstart-5000w | coldstart.whole | 1454 (1438–1456) | 1035 (1025–1064) | 749 (746–768) | 753 (746–762) | 748 (745–781) | n/a |
| coldstart-5000w | coldstart.rowsAtDriver | 1454 (1438–1456) | 1125 (1109–1155) | 776 (772–791) | 771 (762–781) | 765 (761–798) | n/a |
| coldstart-5000w | coldstart.covers | 3804 (3777–3876) | 1343 (1332–1378) | 1064 (1055–1083) | 1067 (1057–1076) | 1057 (1053–1102) | n/a |
| coldstart-5000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) |
| coldstart-5000w | fsync max ms (worst rep) | 0 | 0 | 22 (22–39) | 45 (21–52) | 43 (23–52) | n/a |
| coldstart-5000w | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | 0 | n/a |
| library-scroll-2000 | libraryScroll.interval.p50 | 7.21 (6.99–7.81) | 6.02 (6.01–6.03) | 6.02 (6.01–6.02) | 6.01 (6.01–6.02) | n/a | n/a |
| library-scroll-2000 | libraryScroll.interval.p99 | 431 (393–474) | 6.35 (6.26–6.51) | 6.37 (6.33–6.62) | 6.32 (6.24–6.62) | n/a | n/a |
| library-scroll-2000 | libraryScroll.dropped | 93 (90–101) | 2 (1–4) | 3 (2–4) | 1 (1–4) | n/a | n/a |
| library-scroll-2000 | libraryScroll.frames | 234 (227–243) | 1651 | 1651 | 1651 | n/a | n/a |
| library-scroll-2000 | libraryScroll.blankSamples | 18 (17–19) | 99 (98–99) | 98 | 98 | n/a | n/a |
| library-scroll-2000 | libraryScroll.readyAtEnd | 0 | 0 | 0 | 0 | n/a | n/a |
| library-scroll-2000 | rss.all.rss.max | 3146124 (3116260–3387728) | 326764 (321600–328572) | 317352 (314564–317896) | 317704 (316568–320464) | n/a | n/a |
| library-scroll-2000 | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| library-scroll-2000 | fsync max ms (worst rep) | 0 | 0 | 20 (18–21) | 15 (13–17) | n/a | n/a |
| library-scroll-2000 | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | n/a |
| library-scroll-2000w | libraryScroll.interval.p50 | 7.10 (6.73–7.63) | 6.02 (6.02–6.03) | 6.02 (6.01–6.02) | 6.02 (6.02–6.02) | n/a | n/a |
| library-scroll-2000w | libraryScroll.interval.p99 | 362 (329–430) | 9.71 (9.46–9.94) | 9.29 (8.93–9.44) | 9.50 (9.41–11) | n/a | n/a |
| library-scroll-2000w | libraryScroll.dropped | 96 (91–101) | 14 (12–15) | 10 (9–11) | 14 (13–18) | n/a | n/a |
| library-scroll-2000w | libraryScroll.frames | 241 (223–249) | 1651 | 1651 | 1651 | n/a | n/a |
| library-scroll-2000w | libraryScroll.blankSamples | 18 (17–18) | 0 | 0 | 0 | n/a | n/a |
| library-scroll-2000w | libraryScroll.readyAtEnd | 0 | 68 | 68 | 68 | n/a | n/a |
| library-scroll-2000w | rss.all.rss.max | 3346244 (3093172–3470492) | 431540 (429292–434380) | 438868 (435980–439564) | 440968 (438708–443024) | n/a | n/a |
| library-scroll-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| library-scroll-2000w | fsync max ms (worst rep) | 0 | 0 | 16 (13–19) | 14 (13–34) | n/a | n/a |
| library-scroll-2000w | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | n/a |
| library-scroll-5000w | libraryScroll.interval.p50 | 8.79 (8.00–9.43) | 6.02 (6.01–6.02) | 6.02 (6.02–6.02) | 6.02 (6.02–6.02) | n/a | n/a |
| library-scroll-5000w | libraryScroll.interval.p99 | 352 (304–420) | 10 (9.93–11) | 9.45 (9.18–9.61) | 10 (9.76–10) | n/a | n/a |
| library-scroll-5000w | libraryScroll.dropped | 126 (113–176) | 18 (15–20) | 9 (9–11) | 17 (15–17) | n/a | n/a |
| library-scroll-5000w | libraryScroll.frames | 268 (254–419) | 1651 | 1651 | 1651 | n/a | n/a |
| library-scroll-5000w | libraryScroll.blankSamples | 19 (18–29) | 0 | 0 | 0 | n/a | n/a |
| library-scroll-5000w | libraryScroll.readyAtEnd | 0 | 68 | 68 | 68 | n/a | n/a |
| library-scroll-5000w | rss.all.rss.max | 3386316 (3116252–3581604) | 580104 (578128–584720) | 559992 (558288–574556) | 551360 (545420–559836) | n/a | n/a |
| library-scroll-5000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| library-scroll-5000w | fsync max ms (worst rep) | 0 | 0 | 25 (25–27) | 37 (30–44) | n/a | n/a |
| library-scroll-5000w | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | n/a |
| opentrace-ltr-2000w | opentrace.readerOpen | 11 (10–17) | 10 (9.79–14) | 9.27 (8.40–14) | 8.55 (8.47–14) | 8.91 (8.44–14) | n/a |
| opentrace-ltr-2000w | opentrace.pagesListed | 23 (22–41) | 31 (27–31) | 21 (20–23) | 21 (21–24) | 21 (20–22) | n/a |
| opentrace-ltr-2000w | opentrace.fileWritten | 75 (60–78) | 45 (42–47) | n/a | 37 (34–38) | 35 (33–37) | n/a |
| opentrace-ltr-2000w | opentrace.scanned | 170 (114–180) | 66 (63–130) | 50 (50–56) | 55 (53–119) | 83 (54–118) | n/a |
| opentrace-ltr-2000w | opentrace.decoded | 197 (176–223) | 105 (80–145) | n/a | 70 (69–134) | 119 (70–134) | n/a |
| opentrace-ltr-2000w | opentrace.shown | 197 (176–223) | 105 (80–145) | 56 (56–62) | 70 (69–134) | 119 (70–134) | n/a |
| opentrace-ltr-2000w | opentrace.surface | 0 | 0 | 1 | 0 | 0 | n/a |
| opentrace-ltr-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) |
| opentrace-ltr-2000w | fsync max ms (worst rep) | 7.49 (7.31–7.95) | 7.45 (7.25–8.51) | 22 (13–27) | 13 (13–26) | 24 (13–36) | n/a |
| opentrace-ltr-2000w | fsync in window max ms (worst rep) | 7.49 (7.31–7.95) | 7.45 (7.25–8.51) | 7.49 (7.41–7.55) | 7.45 (5.41–7.92) | 7.41 (7.28–9.88) | n/a |
| opentrace-webtoon-2000 | opentrace.readerOpen | 11 (9.83–14) | 227 (217–244) | 10 (8.30–14) | 9.42 (8.73–17) | n/a | n/a |
| opentrace-webtoon-2000 | opentrace.pagesListed | 21 (20–23) | 238 (223–256) | 20 (20–21) | 21 (20–34) | n/a | n/a |
| opentrace-webtoon-2000 | opentrace.fileWritten | 26 (26–33) | 243 (229–266) | n/a | 34 (26–40) | n/a | n/a |
| opentrace-webtoon-2000 | opentrace.scanned | 66 (65–69) | 278 (263–297) | 50 (44–50) | 67 (57–78) | n/a | n/a |
| opentrace-webtoon-2000 | opentrace.decoded | 92 (91–95) | 303 (289–323) | n/a | 88 (82–104) | n/a | n/a |
| opentrace-webtoon-2000 | opentrace.shown | 92 (91–95) | 303 (289–323) | 56 (56–62) | 88 (82–104) | n/a | n/a |
| opentrace-webtoon-2000 | opentrace.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| opentrace-webtoon-2000 | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| opentrace-webtoon-2000 | fsync max ms (worst rep) | 8.90 (6.62–10) | 7.38 (7.26–7.50) | 22 (18–23) | 20 (19–22) | n/a | n/a |
| opentrace-webtoon-2000 | fsync in window max ms (worst rep) | 8.90 (6.62–10) | 7.38 (7.26–7.50) | 7.46 (5.37–7.94) | 7.41 (5.64–7.55) | n/a | n/a |
| opentrace-webtoon-2000w | opentrace.readerOpen | 14 (9.80–15) | 10 (10–14) | 8.59 (8.11–15) | 8.55 (8.07–15) | n/a | n/a |
| opentrace-webtoon-2000w | opentrace.pagesListed | 20 (20–21) | 27 (25–42) | 21 (20–21) | 21 (20–40) | n/a | n/a |
| opentrace-webtoon-2000w | opentrace.fileWritten | 26 (26–34) | 36 (34–48) | n/a | 26 (26–45) | n/a | n/a |
| opentrace-webtoon-2000w | opentrace.scanned | 64 (62–73) | 68 (67–84) | 50 (45–56) | 58 (57–81) | n/a | n/a |
| opentrace-webtoon-2000w | opentrace.decoded | 90 (88–99) | 94 (89–106) | n/a | 83 (80–104) | n/a | n/a |
| opentrace-webtoon-2000w | opentrace.shown | 90 (88–99) | 94 (89–106) | 56 (51–68) | 83 (80–104) | n/a | n/a |
| opentrace-webtoon-2000w | opentrace.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| opentrace-webtoon-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| opentrace-webtoon-2000w | fsync max ms (worst rep) | 7.31 (5.22–7.68) | 7.46 (7.21–9.78) | 17 (13–32) | 14 (13–28) | n/a | n/a |
| opentrace-webtoon-2000w | fsync in window max ms (worst rep) | 7.31 (5.22–7.68) | 7.46 (7.21–9.78) | 7.55 (7.36–7.94) | 7.40 (7.36–9.75) | n/a | n/a |
| paged-ltr-2000 | open.ms | 221 (182–240) | 335 (306–370) | 47 (43–50) | 130 (66–136) | n/a | n/a |
| paged-ltr-2000 | open.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-ltr-2000 | turns.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-ltr-2000 | turns.native.decodes | n/a | n/a | 205 (205–206) | n/a | n/a | n/a |
| paged-ltr-2000 | turns.native.fetches | n/a | n/a | 206 | n/a | n/a | n/a |
| paged-ltr-2000 | turns.paced.p50 | 1.26 (1.24–1.33) | 1.29 (1.26–1.32) | 0.71 (0.68–0.74) | 1.04 (1.02–1.05) | n/a | n/a |
| paged-ltr-2000 | turns.paced.p99 | 3.03 (2.12–5.06) | 1.78 (1.70–2.12) | 1.14 (1.08–1.21) | 1.76 (1.55–5.07) | n/a | n/a |
| paged-ltr-2000 | turns.paced.max | 3.03 (2.12–5.06) | 1.78 (1.70–2.12) | 1.14 (1.08–1.21) | 1.76 (1.55–5.07) | n/a | n/a |
| paged-ltr-2000 | turns.pacedSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000 | turns.burst.p99 | 3.67 (1.44–5.11) | 1.49 (1.46–4.85) | 0.73 (0.69–0.88) | 4.34 (1.18–4.56) | n/a | n/a |
| paged-ltr-2000 | turns.burstSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000 | turns.sweep.p99 | 1.61 (1.55–1.66) | 1.60 (1.51–1.87) | 0.86 (0.78–1.84) | 1.42 (1.34–1.49) | n/a | n/a |
| paged-ltr-2000 | turns.sweepSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000 | turns.failed | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000 | turns.jank.paced.p99 | 13 (13–14) | 13 (13–15) | 6.13 (6.06–10) | 14 (13–14) | n/a | n/a |
| paged-ltr-2000 | turns.jank.pacedJanky | 1 | 3 (2–3) | 0 (0–1) | 2 (2–3) | n/a | n/a |
| paged-ltr-2000 | turns.jank.burstJanky | 1 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000 | turns.jank.sweepJanky | 4 | 4 | 0 | 4 | n/a | n/a |
| paged-ltr-2000 | rss.phases.sweep.rss.max | 554808 (542128–563360) | 383592 (376316–392884) | 352092 (346060–371452) | 367816 (362208–386032) | n/a | n/a |
| paged-ltr-2000 | rss.phases.sweep.rss.median | 515168 (513184–516412) | 366436 (361656–368672) | 331948 (326440–340356) | 351892 (348588–356932) | n/a | n/a |
| paged-ltr-2000 | rss.phases.sweep.vram.max | 214648 (199952–221156) | 202568 (200560–202612) | 228996 (226944–231880) | 203060 (200532–211992) | n/a | n/a |
| paged-ltr-2000 | rss.phases.sweep.pagefiles.max | 163111400 (163056314–163111400) | 27190717 | 21902008 | 26589548 | n/a | n/a |
| paged-ltr-2000 | rss.phases.sweep.core.max | 338512 (330392–354740) | 499820 (487700–536368) | 412604 (398012–417500) | 406412 (399420–417588) | n/a | n/a |
| paged-ltr-2000 | runs (errors) | 5 (0) | 5 (0) | 15 (0) | 5 (0) | 0 (0) | 0 (0) |
| paged-ltr-2000 | fsync max ms (worst rep) | 7.41 (5.34–8.57) | 7.36 (6.75–7.49) | 19 (13–24) | 17 (16–18) | n/a | n/a |
| paged-ltr-2000 | fsync in window max ms (worst rep) | 7.41 (5.34–8.57) | 7.36 (6.75–7.49) | 7.37 (5.44–9.88) | 7.50 (7.22–10) | n/a | n/a |
| paged-ltr-2000w | open.ms | 202 (172–233) | 114 (103–117) | 45 (43–57) | 104 (68–130) | n/a | n/a |
| paged-ltr-2000w | open.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-ltr-2000w | turns.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-ltr-2000w | turns.native.decodes | n/a | n/a | 205 (205–206) | n/a | n/a | n/a |
| paged-ltr-2000w | turns.native.fetches | n/a | n/a | 206 | n/a | n/a | n/a |
| paged-ltr-2000w | turns.paced.p50 | 1.26 (1.25–1.32) | 1.30 (1.27–1.35) | 0.72 (0.71–0.75) | 1.04 (1.02–1.09) | n/a | n/a |
| paged-ltr-2000w | turns.paced.p99 | 2.45 (1.93–5.43) | 1.80 (1.63–2.00) | 1.19 (1.11–3.12) | 1.71 (1.49–2.86) | n/a | n/a |
| paged-ltr-2000w | turns.paced.max | 2.45 (1.93–5.43) | 1.80 (1.63–2.00) | 1.19 (1.11–3.12) | 1.71 (1.49–2.86) | n/a | n/a |
| paged-ltr-2000w | turns.pacedSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000w | turns.burst.p99 | 4.49 (1.36–5.36) | 1.52 (1.47–2.22) | 0.81 (0.70–4.68) | 1.67 (1.13–2.34) | n/a | n/a |
| paged-ltr-2000w | turns.burstSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000w | turns.sweep.p99 | 1.70 (1.60–1.97) | 1.69 (1.62–1.84) | 1.30 (0.88–1.76) | 1.32 (1.20–1.41) | n/a | n/a |
| paged-ltr-2000w | turns.sweepSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000w | turns.failed | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000w | turns.jank.paced.p99 | 13 (13–14) | 13 (13–15) | 6.12 (6.06–7.28) | 18 (14–18) | n/a | n/a |
| paged-ltr-2000w | turns.jank.pacedJanky | 1 (1–2) | 2 (2–3) | 0 | 2 (2–3) | n/a | n/a |
| paged-ltr-2000w | turns.jank.burstJanky | 1 | 0 | 0 | 0 | n/a | n/a |
| paged-ltr-2000w | turns.jank.sweepJanky | 4 | 4 (4–5) | 0 | 4 | n/a | n/a |
| paged-ltr-2000w | rss.phases.sweep.rss.max | 559004 (550448–583984) | 383812 (377212–394688) | 375312 (367676–388384) | 368324 (364980–378840) | n/a | n/a |
| paged-ltr-2000w | rss.phases.sweep.rss.median | 514912 (512648–518064) | 366068 (361724–367148) | 349368 (344220–358868) | 353212 (350800–360328) | n/a | n/a |
| paged-ltr-2000w | rss.phases.sweep.vram.max | 205152 (200364–219096) | 201084 (200516–202572) | 228996 (226944–229012) | 200536 (200528–202584) | n/a | n/a |
| paged-ltr-2000w | rss.phases.sweep.pagefiles.max | 163111400 | 27190717 | 22503177 | 27190717 | n/a | n/a |
| paged-ltr-2000w | rss.phases.sweep.core.max | 348164 (329736–371148) | 232104 (222980–242080) | 217528 (209432–226912) | 215452 (207344–221836) | n/a | n/a |
| paged-ltr-2000w | runs (errors) | 5 (0) | 5 (0) | 15 (0) | 5 (0) | 0 (0) | 0 (0) |
| paged-ltr-2000w | fsync max ms (worst rep) | 7.37 (5.26–9.59) | 7.21 (5.31–7.36) | 17 (13–21) | 21 (20–21) | n/a | n/a |
| paged-ltr-2000w | fsync in window max ms (worst rep) | 7.37 (5.26–9.59) | 7.21 (5.31–7.36) | 7.54 (5.52–10) | 7.40 (7.23–7.92) | n/a | n/a |
| paged-rtl-2000w | open.ms | 187 (172–227) | 112 (76–119) | 45 (43–59) | 126 (68–133) | n/a | n/a |
| paged-rtl-2000w | open.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-rtl-2000w | turns.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-rtl-2000w | turns.native.decodes | n/a | n/a | 205 (205–206) | n/a | n/a | n/a |
| paged-rtl-2000w | turns.native.fetches | n/a | n/a | 206 | n/a | n/a | n/a |
| paged-rtl-2000w | turns.paced.p50 | 1.27 (1.21–1.30) | 1.29 (1.26–1.30) | 0.73 (0.71–0.75) | 1.05 (1.03–1.08) | n/a | n/a |
| paged-rtl-2000w | turns.paced.p99 | 2.74 (1.68–3.29) | 1.96 (1.63–2.43) | 1.18 (1.11–4.32) | 2.13 (1.73–3.95) | n/a | n/a |
| paged-rtl-2000w | turns.paced.max | 2.74 (1.68–3.29) | 1.96 (1.63–2.43) | 1.18 (1.11–4.32) | 2.13 (1.73–3.95) | n/a | n/a |
| paged-rtl-2000w | turns.pacedSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-rtl-2000w | turns.burst.p99 | 1.52 (1.37–1.58) | 4.70 (1.52–5.44) | 0.76 (0.69–3.85) | 4.16 (1.16–5.03) | n/a | n/a |
| paged-rtl-2000w | turns.burstSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-rtl-2000w | turns.sweep.p99 | 1.53 (1.50–1.68) | 1.54 (1.52–1.64) | 1.13 (0.77–2.25) | 1.32 (1.23–1.64) | n/a | n/a |
| paged-rtl-2000w | turns.sweepSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-rtl-2000w | turns.failed | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-rtl-2000w | turns.jank.paced.p99 | 13 (13–14) | 14 (13–14) | 6.12 (6.05–8.63) | 13 (13–18) | n/a | n/a |
| paged-rtl-2000w | turns.jank.pacedJanky | 1 | 3 (2–3) | 0 | 2 (2–3) | n/a | n/a |
| paged-rtl-2000w | turns.jank.burstJanky | 1 | 0 | 0 | 0 | n/a | n/a |
| paged-rtl-2000w | turns.jank.sweepJanky | 4 | 4 (4–5) | 0 (0–1) | 4 (4–5) | n/a | n/a |
| paged-rtl-2000w | rss.phases.sweep.rss.max | 558800 (541332–561412) | 385360 (382324–394340) | 374012 (369404–382764) | 379900 (372556–389944) | n/a | n/a |
| paged-rtl-2000w | rss.phases.sweep.rss.median | 516972 (511360–520640) | 364304 (362060–364504) | 351920 (345292–359824) | 355684 (353308–359688) | n/a | n/a |
| paged-rtl-2000w | rss.phases.sweep.vram.max | 201996 (198364–217464) | 201092 (201080–218632) | 228996 (226948–249040) | 202576 (200524–202580) | n/a | n/a |
| paged-rtl-2000w | rss.phases.sweep.pagefiles.max | 163111400 (163068779–163111400) | 27190717 | 22503177 | 27190717 | n/a | n/a |
| paged-rtl-2000w | rss.phases.sweep.core.max | 363048 (336956–363972) | 224920 (220784–233044) | 214096 (208004–222112) | 218904 (209836–224036) | n/a | n/a |
| paged-rtl-2000w | runs (errors) | 5 (0) | 5 (0) | 15 (0) | 5 (0) | 0 (0) | 0 (0) |
| paged-rtl-2000w | fsync max ms (worst rep) | 7.38 (5.59–7.43) | 7.39 (7.04–8.75) | 21 (15–23) | 20 (20–21) | n/a | n/a |
| paged-rtl-2000w | fsync in window max ms (worst rep) | 7.38 (5.59–7.43) | 7.39 (7.04–8.75) | 7.54 (5.59–9.99) | 7.35 (7.21–9.29) | n/a | n/a |
| paged-vertical-2000w | open.ms | 184 (170–214) | 115 (113–152) | 45 (44–61) | 66 (64–102) | n/a | n/a |
| paged-vertical-2000w | open.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-vertical-2000w | turns.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| paged-vertical-2000w | turns.native.decodes | n/a | n/a | 205 (205–206) | n/a | n/a | n/a |
| paged-vertical-2000w | turns.native.fetches | n/a | n/a | 206 | n/a | n/a | n/a |
| paged-vertical-2000w | turns.paced.p50 | 1.25 (1.22–1.30) | 1.30 (1.29–1.31) | 0.71 (0.70–0.74) | 1.07 (1.00–1.08) | n/a | n/a |
| paged-vertical-2000w | turns.paced.p99 | 2.16 (1.63–3.94) | 2.24 (1.76–2.44) | 1.18 (1.10–4.18) | 4.17 (2.21–6.19) | n/a | n/a |
| paged-vertical-2000w | turns.paced.max | 2.16 (1.63–3.94) | 2.24 (1.76–2.44) | 1.18 (1.10–4.18) | 4.17 (2.21–6.19) | n/a | n/a |
| paged-vertical-2000w | turns.pacedSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-vertical-2000w | turns.burst.p99 | 1.55 (1.41–4.29) | 1.50 (1.38–1.71) | 0.76 (0.71–2.75) | 1.14 (1.11–5.19) | n/a | n/a |
| paged-vertical-2000w | turns.burstSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-vertical-2000w | turns.sweep.p99 | 1.53 (1.51–1.57) | 1.56 (1.55–1.86) | 1.29 (0.81–3.43) | 1.31 (1.27–1.47) | n/a | n/a |
| paged-vertical-2000w | turns.sweepSlow | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-vertical-2000w | turns.failed | 0 | 0 | 0 | 0 | n/a | n/a |
| paged-vertical-2000w | turns.jank.paced.p99 | 13 (13–14) | 15 (13–15) | 6.09 (6.06–6.16) | 18 (14–18) | n/a | n/a |
| paged-vertical-2000w | turns.jank.pacedJanky | 1 (1–2) | 3 (3–4) | 0 | 2 (2–3) | n/a | n/a |
| paged-vertical-2000w | turns.jank.burstJanky | 1 | 0 | 0 | 0 | n/a | n/a |
| paged-vertical-2000w | turns.jank.sweepJanky | 4 | 4 | 0 (0–1) | 4 (4–5) | n/a | n/a |
| paged-vertical-2000w | rss.phases.sweep.rss.max | 558648 (554112–590280) | 386204 (385768–400312) | 374036 (370080–395040) | 370220 (368044–378636) | n/a | n/a |
| paged-vertical-2000w | rss.phases.sweep.rss.median | 516232 (513020–518540) | 367160 (365316–371492) | 354972 (347920–365080) | 352972 (351844–354292) | n/a | n/a |
| paged-vertical-2000w | rss.phases.sweep.vram.max | 204864 (200412–221148) | 202576 (200528–212272) | 228992 (226948–238528) | 200532 (199000–213352) | n/a | n/a |
| paged-vertical-2000w | rss.phases.sweep.pagefiles.max | 163111400 (163068779–163111400) | 27190717 | 22503177 | 27190717 | n/a | n/a |
| paged-vertical-2000w | rss.phases.sweep.core.max | 352236 (314856–371648) | 234096 (226516–251064) | 213928 (207560–221428) | 211748 (211188–218520) | n/a | n/a |
| paged-vertical-2000w | runs (errors) | 5 (0) | 5 (0) | 15 (0) | 5 (0) | 0 (0) | 0 (0) |
| paged-vertical-2000w | fsync max ms (worst rep) | 7.13 (5.38–7.84) | 7.35 (5.36–7.68) | 18 (13–22) | 21 (18–22) | n/a | n/a |
| paged-vertical-2000w | fsync in window max ms (worst rep) | 7.13 (5.38–7.84) | 7.35 (5.36–7.68) | 7.48 (7.29–8.73) | 7.43 (7.15–7.97) | n/a | n/a |
| slowsave-2000w | slowsave.idle.p99 | 4.75 (4.49–5.36) | 7.58 (7.46–8.56) | 7.28 (7.14–9.37) | 8.34 (6.65–11) | n/a | n/a |
| slowsave-2000w | slowsave.idle.max | 4.75 (4.49–5.36) | 7.58 (7.46–8.56) | 7.28 (7.14–9.37) | 8.34 (6.65–11) | n/a | n/a |
| slowsave-2000w | slowsave.save.saveMs | 4048 (4046–4049) | 4046 (4044–4050) | 4039 (4032–4040) | 4039 (4039–4042) | n/a | n/a |
| slowsave-2000w | slowsave.save.fetches.n | 1 | 1 | 1402 (1386–1411) | 1403 (1395–1412) | n/a | n/a |
| slowsave-2000w | slowsave.save.fetches.p99 | 3999 (3996–4000) | 3998 (3996–4002) | 6.06 (5.89–6.22) | 5.99 (5.91–6.38) | n/a | n/a |
| slowsave-2000w | slowsave.save.fetches.max | 3999 (3996–4000) | 3998 (3996–4002) | 8.40 (7.05–8.82) | 8.09 (7.53–9.16) | n/a | n/a |
| slowsave-2000w | slowsave.checkpoint.saveMs | 6129 (6122–6136) | 6131 (6125–6132) | 6116 (6110–6116) | 6113 (4115–6122) | n/a | n/a |
| slowsave-2000w | slowsave.checkpoint.fetches.n | 10 (9–10) | 6 | 2332 (2299–2338) | 2337 (1552–2344) | n/a | n/a |
| slowsave-2000w | slowsave.checkpoint.fetches.p99 | 6035 (6030–6040) | 6042 (6037–6046) | 5.55 (5.50–5.76) | 5.61 (5.34–5.70) | n/a | n/a |
| slowsave-2000w | slowsave.checkpoint.fetches.max | 6035 (6030–6040) | 6042 (6037–6046) | 8.55 (7.36–10) | 12 (8.96–14) | n/a | n/a |
| slowsave-2000w | slowsave.idle2.p99 | 3.61 (3.38–5.76) | 6.58 (5.88–7.42) | 5.80 (5.11–5.85) | 5.71 (5–7.87) | n/a | n/a |
| slowsave-2000w | slowsave.upnext.fetches.n | n/a | n/a | 1028 (1017–1039) | 1030 (1017–1043) | n/a | n/a |
| slowsave-2000w | slowsave.upnext.fetches.p50 | n/a | n/a | 2.00 (1.96–2.01) | 1.99 (1.96–2.04) | n/a | n/a |
| slowsave-2000w | slowsave.upnext.fetches.p99 | n/a | n/a | 6.89 (6.72–7.16) | 6.46 (6.28–7.18) | n/a | n/a |
| slowsave-2000w | slowsave.upnext.fetches.max | n/a | n/a | 8.29 (8.12–9.90) | 8.38 (8.10–10) | n/a | n/a |
| slowsave-2000w | slowsave.updates.fetches.n | n/a | n/a | 98 (96–101) | 99 (93–103) | n/a | n/a |
| slowsave-2000w | slowsave.updates.fetches.p99 | n/a | n/a | 7.94 (6.91–9.04) | 8.79 (7.02–8.85) | n/a | n/a |
| slowsave-2000w | slowsave.updates.fetches.max | n/a | n/a | 7.94 (7.35–9.04) | 8.79 (7.12–8.85) | n/a | n/a |
| slowsave-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| slowsave-2000w | fsync max ms (worst rep) | n/a | n/a | n/a | n/a | n/a | n/a |
| slowsave-2000w | fsync in window max ms (worst rep) | n/a | n/a | n/a | n/a | n/a | n/a |
| strip-2000 | open.ms | 85 (85–87) | 330 (238–353) | 55 (52–56) | 75 (74–82) | n/a | n/a |
| strip-2000 | open.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| strip-2000 | stripScroll.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| strip-2000 | stripScroll.native.decodes | n/a | n/a | 2 (2–3) | n/a | n/a | n/a |
| strip-2000 | stripScroll.interval.p99 | 6.10 (6.06–6.73) | 6.10 (6.08–6.11) | 6.09 (6.08–6.11) | 6.09 (6.07–6.11) | n/a | n/a |
| strip-2000 | stripScroll.dropped | 4 (3–4) | 2 (2–3) | 0 | 2 (2–3) | n/a | n/a |
| strip-2000 | stripScroll.frames | 1651 (1650–1651) | 1651 (1650–1651) | 1651 | 1651 | n/a | n/a |
| strip-2000 | stripScroll.blankSamples | 0 | 0 | 0 | 0 | n/a | n/a |
| strip-2000 | stripScroll.blankFrames | n/a | n/a | 0 | n/a | n/a | n/a |
| strip-2000 | stripScroll.blankPages | 0 | 0 | 0 | 0 | n/a | n/a |
| strip-2000 | stripScroll.scrollFetches | n/a | n/a | 0 | n/a | n/a | n/a |
| strip-2000 | stripScroll.speed | 2500 | 2500 | 2500 | 2500 | n/a | n/a |
| strip-2000 | rss.phases.scroll.rss.max | 927972 (890248–938212) | 594712 (593356–622912) | 352084 (349948–353284) | 581704 (579348–587908) | n/a | n/a |
| strip-2000 | rss.phases.scroll.vram.max | 415828 (413776–434512) | 415824 (415824–436564) | 174368 (170272–184728) | 415824 (413776–415824) | n/a | n/a |
| strip-2000 | rss.phases.scroll.pagefiles.max | 164860698 | 28940015 | 21902008 | 28338846 | n/a | n/a |
| strip-2000 | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| strip-2000 | fsync max ms (worst rep) | 7.63 (5.51–8.75) | 7.70 (7.59–8.76) | 19 (15–20) | 19 (18–20) | n/a | n/a |
| strip-2000 | fsync in window max ms (worst rep) | 7.63 (5.51–8.75) | 7.70 (7.59–8.76) | 7.78 (7.26–9.80) | 7.81 (7.46–10) | n/a | n/a |
| strip-2000w | open.ms | 84 (84–85) | 79 (79–88) | 55 (53–58) | 77 (74–77) | n/a | n/a |
| strip-2000w | open.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| strip-2000w | stripScroll.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| strip-2000w | stripScroll.native.decodes | n/a | n/a | 3 (2–3) | n/a | n/a | n/a |
| strip-2000w | stripScroll.interval.p99 | 6.10 (6.06–6.12) | 6.07 (6.05–6.10) | 6.06 (6.05–6.11) | 6.06 (6.05–6.12) | n/a | n/a |
| strip-2000w | stripScroll.dropped | 3 | 3 (2–3) | 0 | 2 (2–3) | n/a | n/a |
| strip-2000w | stripScroll.frames | 1651 | 1651 | 1651 (1650–1651) | 1651 | n/a | n/a |
| strip-2000w | stripScroll.blankSamples | 0 | 0 | 0 | 0 | n/a | n/a |
| strip-2000w | stripScroll.blankFrames | n/a | n/a | 0 | n/a | n/a | n/a |
| strip-2000w | stripScroll.blankPages | 0 | 0 | 0 | 0 | n/a | n/a |
| strip-2000w | stripScroll.scrollFetches | n/a | n/a | 0 | n/a | n/a | n/a |
| strip-2000w | stripScroll.speed | 2500 | 2500 | 2500 | 2500 | n/a | n/a |
| strip-2000w | rss.phases.scroll.rss.max | 903256 (892008–941976) | 625664 (623936–632072) | 373528 (368640–374248) | 600336 (596552–603120) | n/a | n/a |
| strip-2000w | rss.phases.scroll.vram.max | 413780 (413776–415824) | 413776 (413776–436568) | 174368 (172320–191904) | 415824 (413776–434512) | n/a | n/a |
| strip-2000w | rss.phases.scroll.pagefiles.max | 164860698 | 28940015 | 22503177 | 28940015 | n/a | n/a |
| strip-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| strip-2000w | fsync max ms (worst rep) | 7.36 (7.27–21) | 8.87 (7.12–10) | 23 (22–26) | 15 (13–16) | n/a | n/a |
| strip-2000w | fsync in window max ms (worst rep) | 7.36 (7.27–21) | 8.87 (7.12–10) | 7.49 (7.03–9.80) | 8.57 (7.32–8.92) | n/a | n/a |
| strip-slices-41500-2000s | open.ms | 57 (54–70) | 52 (49–56) | 40 (39–43) | 42 (41–45) | n/a | n/a |
| strip-slices-41500-2000s | open.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.surface | 0 | 0 | 1 | 0 | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.native.decodes | n/a | n/a | 106 (106–107) | n/a | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.interval.p99 | 17 (17–17) | 11 (11–12) | 6.13 (6.11–6.14) | 11 (11–11) | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.dropped | 72 (71–75) | 84 (72–93) | 0 | 72 (66–78) | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.frames | 1609 | 1609 | 1609 | 1609 | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.blankSamples | 3 (2–3) | 0 | 0 | 0 | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.blankFrames | n/a | n/a | 0 | n/a | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.blankPages | 3 (2–3) | 0 | 0 | 0 | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.scrollFetches | n/a | n/a | 104 | n/a | n/a | n/a |
| strip-slices-41500-2000s | stripScroll.speed | 41500 | 41500 | 41500 | 41500 | n/a | n/a |
| strip-slices-41500-2000s | rss.phases.scroll.rss.max | 693608 (668244–715772) | 434664 (429672–446128) | 343528 (340580–344764) | 405580 (399084–409564) | n/a | n/a |
| strip-slices-41500-2000s | rss.phases.scroll.vram.max | 443404 (418376–443404) | 509620 (509620–511672) | 168608 (166560–168608) | 511668 (509620–511676) | n/a | n/a |
| strip-slices-41500-2000s | rss.phases.scroll.pagefiles.max | 158703711 (158698327–158741716) | 22873085 (22873085–22879946) | 22353235 | 22917951 | n/a | n/a |
| strip-slices-41500-2000s | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| strip-slices-41500-2000s | fsync max ms (worst rep) | 7.80 (7.38–9.85) | 7.25 (5.39–7.62) | 22 (18–24) | 20 (16–21) | n/a | n/a |
| strip-slices-41500-2000s | fsync in window max ms (worst rep) | 7.80 (7.38–9.85) | 7.25 (5.39–7.62) | 7.51 (5.37–9.50) | 7.37 (7.25–7.56) | n/a | n/a |
| transition-2000n | transition.ms | 139 (112–149) | 70 (63–77) | 12 (3.51–15) | 62 (41–68) | n/a | n/a |
| transition-2000n | transition.longestFrame | 20 (19–29) | 19 (18–22) | 11 (2.20–14) | 19 (17–20) | n/a | n/a |
| transition-2000n | transition.keys | 2 | 2 | 2 | 2 | n/a | n/a |
| transition-2000n | transition.ready | 0 | 1 | 1 | 1 | n/a | n/a |
| transition-2000n | transition.ahead | 0 | 1 | 1 | 1 | n/a | n/a |
| transition-2000n | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| transition-2000n | fsync max ms (worst rep) | 7.71 (7.32–9.78) | 7.51 (7.32–7.75) | 13 (13–27) | 14 (13–27) | n/a | n/a |
| transition-2000n | fsync in window max ms (worst rep) | 7.71 (7.32–9.78) | 7.51 (7.32–7.75) | 7.66 (7.60–9.80) | 9.03 (7.48–10) | n/a | n/a |
| updates-2000 | updates.ms | 8592 (8208–11893) | 930 (915–966) | 113 (108–115) | 111 (109–112) | n/a | 89 (87–91) |
| updates-2000 | updates.state | error | ok | ok | ok | n/a | ok |
| updates-2000 | updates.rows | 0 | 5498 | 5498 | 5498 | n/a | 30 |
| updates-2000 | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 5 (0) |
| updates-2000 | fsync max ms (worst rep) | 0 | 0 | 25 (22–29) | 22 (19–26) | n/a | 23 (22–26) |
| updates-2000 | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | 0 |
| updates-2000w | updates.ms | 8971 (7537–10133) | 748 (741–751) | 116 (110–120) | 118 (115–121) | n/a | 95 (92–97) |
| updates-2000w | updates.state | error | ok | ok | ok | n/a | ok |
| updates-2000w | updates.rows | 0 | 5498 | 5498 | 5498 | n/a | 30 |
| updates-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 5 (0) |
| updates-2000w | fsync max ms (worst rep) | 0 | 0 | 14 (14–22) | 22 (14–25) | n/a | 14 (14–15) |
| updates-2000w | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | 0 |
| updates-226 | updates.ms | 888 (873–897) | 638 (626–649) | 42 (40–48) | 45 (44–48) | n/a | 37 (37–42) |
| updates-226 | updates.state | ok | ok | ok | ok | n/a | ok |
| updates-226 | updates.rows | 578 | 578 | 578 | 578 | n/a | 30 |
| updates-226 | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 5 (0) |
| updates-226 | fsync max ms (worst rep) | 0 | 0 | 9.50 (8.71–10) | 8.79 (7.67–9.42) | n/a | 10 (7.57–13) |
| updates-226 | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | 0 |
| updates-226w | updates.ms | 890 (884–902) | 141 (139–147) | 41 (39–44) | 41 (40–43) | n/a | 41 (37–41) |
| updates-226w | updates.state | ok | ok | ok | ok | n/a | ok |
| updates-226w | updates.rows | 578 | 578 | 578 | 578 | n/a | 30 |
| updates-226w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 5 (0) |
| updates-226w | fsync max ms (worst rep) | 0 | 0 | 7.47 (7.25–11) | 7.67 (6.91–8.54) | n/a | 8.47 (6.77–8.73) |
| updates-226w | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | 0 |
| upnext-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) | 5 (0) | 0 (0) | 0 (0) |
| upnext-2000w | fsync max ms (worst rep) | 0 | 0 | 21 (19–24) | 18 (16–21) | n/a | n/a |
| upnext-2000w | fsync in window max ms (worst rep) | 0 | 0 | 0 | 0 | n/a | n/a |

## cold cache arms (BENCH_CACHE=empty, each rep a first launch)
| scenario | metric | p2-fin-f2-base-cold | p2-fin-f2-e327-cold | p2-fin-f2-head-cold |
|---|---|---|---|---|
| coldstart-2000w | coldstart.firstFrame | 412 (370–418) | 378 (370–416) | 387 (379–391) |
| coldstart-2000w | coldstart.rows | 889 (882–899) | 721 (716–734) | 657 (656–675) |
| coldstart-2000w | coldstart.whole | 889 (882–899) | 721 (716–734) | 657 (656–675) |
| coldstart-2000w | coldstart.rowsAtDriver | 889 (882–899) | 802 (793–815) | 674 (672–691) |
| coldstart-2000w | coldstart.covers | 3322 (3302–3370) | 1021 (1017–1035) | 976 (965–989) |
| coldstart-2000w | runs (errors) | 5 (0) | 5 (0) | 5 (0) |
| coldstart-2000w | fsync max ms (worst rep) | 0 | 0 | 17 (13–26) |
| coldstart-2000w | fsync in window max ms (worst rep) | 0 | 0 | 0 |
```
