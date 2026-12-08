# f2 extra: per-rep numbers (labels p2-fin-f2-<arm>, reps 1.., rep 0 is warm-up)

KB is the bench's unit (rss.tsv, /proc KiB). MiB = KB / 1024 (03-after.md's unit). MB = KB x 1.024 / 1000 (decimal).

## 1. #433: the paced-turn jank frame at index 9 (QML page view GC hitch)

A hit is a rep whose raw jankPaced[9] is over 16 ms. 'max at' lists the index of each rep's largest jank frame.

| scenario | arm | reps | hits (index 9 > 16 ms) | frames > 16 ms at any index | jankPaced[9] per rep, ms | max at |
|---|---|---|---|---|---|---|
| paged-ltr-2000 | base | 5 | 0 | 0 | 6.3 6.9 4.8 5.8 4.8 | 28 28 28 28 28 |
| paged-ltr-2000 | e327 | 5 | 0 | 0 | 5.6 12.8 12.4 12.4 12.5 | 28 28 28 28 28 |
| paged-ltr-2000 | head | 15 | 0 | 0 | 6.0 6.0 1.2 6.0 6.0 6.0 6.0 6.0 6.0 1.3 6.0 6.0 6.0 6.0 6.1 | 4 27 0 0 0 5 1 25 0 0 0 0 0 0 9 |
| paged-ltr-2000 | qml | 5 | 0 | 0 | 5.3 12.5 12.8 5.7 5.7 | 0 28 28 0 28 |
| paged-ltr-2000w | base | 5 | 0 | 0 | 5.0 5.1 6.2 5.2 5.1 | 28 28 28 28 28 |
| paged-ltr-2000w | e327 | 5 | 0 | 0 | 5.7 13.1 5.6 6.6 12.9 | 28 28 25 28 28 |
| paged-ltr-2000w | head | 15 | 0 | 0 | 6.0 6.0 6.7 6.1 6.0 6.0 6.0 6.0 6.0 6.0 6.0 1.3 6.0 6.0 6.0 | 1 13 9 9 0 14 0 28 25 15 18 1 1 13 24 |
| paged-ltr-2000w | qml | 5 | 3 | 3 | 18.3 5.5 6.2 17.7 17.8 | 9 0 0 9 9 |
| paged-rtl-2000w | base | 5 | 0 | 0 | 5.1 6.0 6.4 5.4 4.9 | 28 28 28 28 28 |
| paged-rtl-2000w | e327 | 5 | 0 | 0 | 12.3 5.9 5.3 6.5 12.1 | 0 0 25 0 0 |
| paged-rtl-2000w | head | 15 | 0 | 0 | 6.0 6.0 6.0 6.0 6.1 6.0 6.0 6.0 6.0 6.0 6.0 6.0 6.0 6.1 6.1 | 20 2 5 0 5 6 21 12 25 0 10 8 0 24 22 |
| paged-rtl-2000w | qml | 5 | 2 | 2 | 5.9 5.7 18.4 18.4 5.7 | 0 28 9 9 28 |
| paged-vertical-2000w | base | 5 | 0 | 0 | 5.6 5.6 5.0 5.6 5.6 | 28 28 28 28 28 |
| paged-vertical-2000w | e327 | 5 | 0 | 0 | 12.6 13.2 12.6 12.2 12.4 | 28 28 28 28 28 |
| paged-vertical-2000w | head | 15 | 0 | 0 | 6.0 6.0 6.0 6.0 6.1 6.0 6.1 6.0 6.0 6.0 6.0 6.0 6.2 6.0 6.0 | 0 15 0 0 25 0 18 12 0 26 13 8 9 25 19 |
| paged-vertical-2000w | qml | 5 | 4 | 4 | 17.8 18.1 5.3 17.7 17.5 | 9 9 28 9 9 |

## 2. Native turns, head arm (15 reps per paged row): median (range), worst, n

| scenario | open.ms | paced p99 | burst p99 | sweep p99 | jank paced p99 | window RSS sweep max | core RSS sweep max | window+core RSS sweep max (per-sample sum) | VRAM sweep max |
|---|---|---|---|---|---|---|---|---|---|
| paged-ltr-2000 | 46.51 (42.94-50.47), worst 50.47, n=15 | 1.138 (1.08-1.208), worst 1.208, n=15 | 0.7313 (0.6903-0.8771), worst 0.8771, n=15 | 0.865 (0.7753-1.843), worst 1.843, n=15 | 6.127 (6.062-10.14), worst 10.14, n=15 | 352092 KB = 344 MiB = 361 MB (worst 371452 KB = 363 MiB = 380 MB), n=15 | 412604 KB = 403 MiB = 423 MB (worst 417500 KB = 408 MiB = 428 MB), n=15 | 763016 KB = 745 MiB = 781 MB (worst 784652 KB = 766 MiB = 803 MB), n=15 | 228996 KB = 224 MiB = 234 MB (worst 231880 KB = 226 MiB = 237 MB), n=15 |
| paged-ltr-2000w | 45.16 (43.33-56.88), worst 56.88, n=15 | 1.189 (1.115-3.122), worst 3.122, n=15 | 0.808 (0.6968-4.68), worst 4.68, n=15 | 1.305 (0.8797-1.762), worst 1.762, n=15 | 6.117 (6.061-7.285), worst 7.285, n=15 | 375312 KB = 367 MiB = 384 MB (worst 388384 KB = 379 MiB = 398 MB), n=15 | 217528 KB = 212 MiB = 223 MB (worst 226912 KB = 222 MiB = 232 MB), n=15 | 591276 KB = 577 MiB = 605 MB (worst 605020 KB = 591 MiB = 620 MB), n=15 | 228996 KB = 224 MiB = 234 MB (worst 229012 KB = 224 MiB = 235 MB), n=15 |
| paged-rtl-2000w | 44.59 (43.06-58.98), worst 58.98, n=15 | 1.183 (1.111-4.325), worst 4.325, n=15 | 0.7566 (0.6949-3.852), worst 3.852, n=15 | 1.135 (0.7668-2.252), worst 2.252, n=15 | 6.121 (6.053-8.631), worst 8.631, n=15 | 374012 KB = 365 MiB = 383 MB (worst 382764 KB = 374 MiB = 392 MB), n=15 | 214096 KB = 209 MiB = 219 MB (worst 222112 KB = 217 MiB = 227 MB), n=15 | 586464 KB = 573 MiB = 601 MB (worst 602428 KB = 588 MiB = 617 MB), n=15 | 228996 KB = 224 MiB = 234 MB (worst 249040 KB = 243 MiB = 255 MB), n=15 |
| paged-vertical-2000w | 45.42 (43.52-61.48), worst 61.48, n=15 | 1.179 (1.096-4.181), worst 4.181, n=15 | 0.7625 (0.7111-2.746), worst 2.746, n=15 | 1.294 (0.8067-3.426), worst 3.426, n=15 | 6.091 (6.059-6.16), worst 6.16, n=15 | 374036 KB = 365 MiB = 383 MB (worst 395040 KB = 386 MiB = 405 MB), n=15 | 213928 KB = 209 MiB = 219 MB (worst 221428 KB = 216 MiB = 227 MB), n=15 | 588528 KB = 575 MiB = 603 MB (worst 603148 KB = 589 MiB = 618 MB), n=15 | 228992 KB = 224 MiB = 234 MB (worst 238528 KB = 233 MiB = 244 MB), n=15 |

Worst paced p99 over all 45 native reps on 2000w (ltr, rtl, vertical): 4.32 ms (paged-rtl-2000w rep 3); reps over 1 ms: 45 of 45; over 4 ms: 2 of 45.

## 3. Up next (upnext-2000w): ms per arm

| arm | upnext.ms | state | entries | menu.ms | peek.ms |
|---|---|---|---|---|---|
| base | 1.045e+04 (7399-1.088e+04), worst 1.088e+04, n=5 | error | 0 | -1 (-1--1), worst -1, n=5 | -1 (-1--1), worst -1, n=5 |
| e327 | 9525 (9309-9559), worst 9559, n=5 | ok | 606 | 9595 (9509-9782), worst 9782, n=5 | 9514 (9444-9608), worst 9608, n=5 |
| head | 151.8 (150.1-153.6), worst 153.6, n=5 | ok | 606 | 140.8 (140.2-143), worst 143, n=5 | 225.4 (224.6-232.3), worst 232.3, n=5 |
| qml | 152.5 (149.7-153.5), worst 153.5, n=5 | ok | 606 | 142.4 (138.7-144.6), worst 144.6, n=5 | 230.3 (226.9-231.4), worst 231.4, n=5 |

## 4. Updates: list shown (updates.ms) and full list (updates.full)

| scenario | arm | updates.ms | updates.full | rows | state |
|---|---|---|---|---|---|
| updates-226 | base | 887.6 (873-897.3), worst 897.3, n=5 | 858.7 (845.2-871.3), worst 871.3, n=5 | 578 | ok |
| updates-226 | e327 | 637.9 (625.5-648.6), worst 648.6, n=5 | 615.4 (603.8-627.6), worst 627.6, n=5 | 578 | ok |
| updates-226 | head | 41.97 (40.4-48.06), worst 48.06, n=5 | 22.97 (21.47-28.63), worst 28.63, n=5 | 578 | ok |
| updates-226 | qml | 45.04 (43.55-48.3), worst 48.3, n=5 | 22.34 (21.76-26.15), worst 26.15, n=5 | 578 | ok |
| updates-226 | uhead | 37.09 (36.72-41.7), worst 41.7, n=5 | 51.33 (49.31-56.19), worst 56.19, n=5 | 30 | ok |
| updates-226w | base | 890.2 (883.7-902.2), worst 902.2, n=5 | 863.2 (854.2-874.2), worst 874.2, n=5 | 578 | ok |
| updates-226w | e327 | 141 (139-147.4), worst 147.4, n=5 | 120.4 (118.4-125.4), worst 125.4, n=5 | 578 | ok |
| updates-226w | head | 40.63 (39.24-43.52), worst 43.52, n=5 | 23.65 (23.26-25.89), worst 25.89, n=5 | 578 | ok |
| updates-226w | qml | 41.1 (40.5-43.49), worst 43.49, n=5 | 23.64 (23.41-26.29), worst 26.29, n=5 | 578 | ok |
| updates-226w | uhead | 40.93 (37.48-41.18), worst 41.18, n=5 | 55.82 (52.6-56.88), worst 56.88, n=5 | 30 | ok |
| updates-2000 | base | 8592 (8208-1.189e+04), worst 1.189e+04, n=5 | n/a | 0 | error |
| updates-2000 | e327 | 929.6 (915.3-965.9), worst 965.9, n=5 | 906.1 (896.9-949), worst 949, n=5 | 5498 | ok |
| updates-2000 | head | 113.1 (107.9-114.6), worst 114.6, n=5 | 97.1 (93.26-98.72), worst 98.72, n=5 | 5498 | ok |
| updates-2000 | qml | 110.9 (108.7-111.7), worst 111.7, n=5 | 95.28 (93.56-96.64), worst 96.64, n=5 | 5498 | ok |
| updates-2000 | uhead | 89.29 (86.73-90.84), worst 90.84, n=5 | 161 (154.1-162.7), worst 162.7, n=5 | 30 | ok |
| updates-2000w | base | 8971 (7537-1.013e+04), worst 1.013e+04, n=5 | n/a | 0 | error |
| updates-2000w | e327 | 748.1 (740.6-750.9), worst 750.9, n=5 | 719.7 (711.7-723.2), worst 723.2, n=5 | 5498 | ok |
| updates-2000w | head | 116 (109.8-120.1), worst 120.1, n=5 | 101.8 (95.01-105.3), worst 105.3, n=5 | 5498 | ok |
| updates-2000w | qml | 118.1 (114.6-121.1), worst 121.1, n=5 | 103.7 (99.74-105.3), worst 105.3, n=5 | 5498 | ok |
| updates-2000w | uhead | 95.29 (91.68-96.77), worst 96.77, n=5 | 167.3 (162.5-169.5), worst 169.5, n=5 | 30 | ok |

## 5. First start (fixtures 2000 and 226: no grid files yet) against steady (2000w, 226w)

| row | arm | value |
|---|---|---|
| chapter open, paged, ms (paged-ltr-2000) | base | 221.1 (182.4-240.3), worst 240.3, n=5 |
| chapter open, paged, ms (paged-ltr-2000) | e327 | 335.2 (306-370.3), worst 370.3, n=5 |
| chapter open, paged, ms (paged-ltr-2000) | head | 46.51 (42.94-50.47), worst 50.47, n=15 |
| chapter open, paged, ms (paged-ltr-2000) | qml | 129.6 (66.13-135.6), worst 135.6, n=5 |
| chapter open, strip, ms (strip-2000) | base | 85.37 (85.23-87.12), worst 87.12, n=5 |
| chapter open, strip, ms (strip-2000) | e327 | 330.3 (237.7-352.8), worst 352.8, n=5 |
| chapter open, strip, ms (strip-2000) | head | 55.24 (51.94-55.7), worst 55.7, n=5 |
| chapter open, strip, ms (strip-2000) | qml | 75.22 (73.61-81.69), worst 81.69, n=5 |
| core RSS reading 200 pages (paged sweep) (paged-ltr-2000) | base | 338512 KB = 331 MiB = 347 MB (worst 354740 KB = 346 MiB = 363 MB), n=5 |
| core RSS reading 200 pages (paged sweep) (paged-ltr-2000) | e327 | 499820 KB = 488 MiB = 512 MB (worst 536368 KB = 524 MiB = 549 MB), n=5 |
| core RSS reading 200 pages (paged sweep) (paged-ltr-2000) | head | 412604 KB = 403 MiB = 423 MB (worst 417500 KB = 408 MiB = 428 MB), n=15 |
| core RSS reading 200 pages (paged sweep) (paged-ltr-2000) | qml | 406412 KB = 397 MiB = 416 MB (worst 417588 KB = 408 MiB = 428 MB), n=5 |
| window RSS reading 200 pages (paged sweep) (paged-ltr-2000) | base | 554808 KB = 542 MiB = 568 MB (worst 563360 KB = 550 MiB = 577 MB), n=5 |
| window RSS reading 200 pages (paged sweep) (paged-ltr-2000) | e327 | 383592 KB = 375 MiB = 393 MB (worst 392884 KB = 384 MiB = 402 MB), n=5 |
| window RSS reading 200 pages (paged sweep) (paged-ltr-2000) | head | 352092 KB = 344 MiB = 361 MB (worst 371452 KB = 363 MiB = 380 MB), n=15 |
| window RSS reading 200 pages (paged sweep) (paged-ltr-2000) | qml | 367816 KB = 359 MiB = 377 MB (worst 386032 KB = 377 MiB = 395 MB), n=5 |
| core RSS while the library scrolls (library-scroll-2000) | base | 436500 KB = 426 MiB = 447 MB (worst 463528 KB = 453 MiB = 475 MB), n=5 |
| core RSS while the library scrolls (library-scroll-2000) | e327 | 710224 KB = 694 MiB = 727 MB (worst 751568 KB = 734 MiB = 770 MB), n=5 |
| core RSS while the library scrolls (library-scroll-2000) | head | 523144 KB = 511 MiB = 536 MB (worst 564544 KB = 551 MiB = 578 MB), n=5 |
| core RSS while the library scrolls (library-scroll-2000) | qml | 487828 KB = 476 MiB = 500 MB (worst 554796 KB = 542 MiB = 568 MB), n=5 |
| window RSS while the library scrolls (library-scroll-2000) | base | 3146124 KB = 3072 MiB = 3222 MB (worst 3387728 KB = 3308 MiB = 3469 MB), n=5 |
| window RSS while the library scrolls (library-scroll-2000) | e327 | 326764 KB = 319 MiB = 335 MB (worst 328572 KB = 321 MiB = 336 MB), n=5 |
| window RSS while the library scrolls (library-scroll-2000) | head | 317352 KB = 310 MiB = 325 MB (worst 317896 KB = 310 MiB = 326 MB), n=5 |
| window RSS while the library scrolls (library-scroll-2000) | qml | 317704 KB = 310 MiB = 325 MB (worst 320464 KB = 313 MiB = 328 MB), n=5 |
| blank cover samples while scrolling (library-scroll-2000) | base | 18 (17-19), worst 19, n=5 |
| blank cover samples while scrolling (library-scroll-2000) | e327 | 99 (98-99), worst 99, n=5 |
| blank cover samples while scrolling (library-scroll-2000) | head | 98 (98-98), worst 98, n=5 |
| blank cover samples while scrolling (library-scroll-2000) | qml | 98 (98-98), worst 98, n=5 |
| cover samples taken (base scrolls at about 234 frames, so it takes fewer) (library-scroll-2000) | base | 19 (18-20), worst 20, n=5 |
| cover samples taken (base scrolls at about 234 frames, so it takes fewer) (library-scroll-2000) | e327 | 99 (99-99), worst 99, n=5 |
| cover samples taken (base scrolls at about 234 frames, so it takes fewer) (library-scroll-2000) | head | 99 (99-99), worst 99, n=5 |
| cover samples taken (base scrolls at about 234 frames, so it takes fewer) (library-scroll-2000) | qml | 99 (99-99), worst 99, n=5 |
| steady: blank cover samples (2000w) (library-scroll-2000w) | base | 18 (17-18), worst 18, n=5 |
| steady: blank cover samples (2000w) (library-scroll-2000w) | e327 | 0 (0-0), worst 0, n=5 |
| steady: blank cover samples (2000w) (library-scroll-2000w) | head | 0 (0-0), worst 0, n=5 |
| steady: blank cover samples (2000w) (library-scroll-2000w) | qml | 0 (0-0), worst 0, n=5 |
| Updates at 226, first start, ms (updates-226) | base | 887.6 (873-897.3), worst 897.3, n=5 |
| Updates at 226, first start, ms (updates-226) | e327 | 637.9 (625.5-648.6), worst 648.6, n=5 |
| Updates at 226, first start, ms (updates-226) | head | 41.97 (40.4-48.06), worst 48.06, n=5 |
| Updates at 226, first start, ms (updates-226) | qml | 45.04 (43.55-48.3), worst 48.3, n=5 |
| Updates at 226, steady, ms (updates-226w) | base | 890.2 (883.7-902.2), worst 902.2, n=5 |
| Updates at 226, steady, ms (updates-226w) | e327 | 141 (139-147.4), worst 147.4, n=5 |
| Updates at 226, steady, ms (updates-226w) | head | 40.63 (39.24-43.52), worst 43.52, n=5 |
| Updates at 226, steady, ms (updates-226w) | qml | 41.1 (40.5-43.49), worst 43.49, n=5 |
| steady: core RSS reading 200 pages (2000w) (paged-ltr-2000w) | base | 348164 KB = 340 MiB = 357 MB (worst 371148 KB = 362 MiB = 380 MB), n=5 |
| steady: core RSS reading 200 pages (2000w) (paged-ltr-2000w) | e327 | 232104 KB = 227 MiB = 238 MB (worst 242080 KB = 236 MiB = 248 MB), n=5 |
| steady: core RSS reading 200 pages (2000w) (paged-ltr-2000w) | head | 217528 KB = 212 MiB = 223 MB (worst 226912 KB = 222 MiB = 232 MB), n=15 |
| steady: core RSS reading 200 pages (2000w) (paged-ltr-2000w) | qml | 215452 KB = 210 MiB = 221 MB (worst 221836 KB = 217 MiB = 227 MB), n=5 |

## 6. Cold start, warm QML cache vs each rep a first launch (cold arms, BENCH_CACHE=empty)

| row | arm | firstFrame ms | rows ms | covers ms |
|---|---|---|---|---|
| coldstart-2000w | base | 376.1 (373.7-414.6), worst 414.6, n=5 | 884.9 (881.2-890.8), worst 890.8, n=5 | 3316 (3299-3372), worst 3372, n=5 |
| coldstart-2000w | e327 | 374.6 (373.1-379.7), worst 379.7, n=5 | 721.7 (719.9-734), worst 734, n=5 | 1022 (1015-1030), worst 1030, n=5 |
| coldstart-2000w | head | 268.9 (247.3-288.9), worst 288.9, n=5 | 520.5 (516.1-543.8), worst 543.8, n=5 | 836.9 (827.8-858), worst 858, n=5 |
| coldstart-2000w | qml | 286.5 (240-306.7), worst 306.7, n=5 | 520.6 (518.9-543.6), worst 543.6, n=5 | 828.1 (826-845.3), worst 845.3, n=5 |
| coldstart-2000w | nomod | 248.4 (238.6-286.2), worst 286.2, n=5 | 521.7 (515.6-538.2), worst 538.2, n=5 | 830.5 (824.8-853.3), worst 853.3, n=5 |
| coldstart-5000w | base | 377.2 (369.7-405.4), worst 405.4, n=5 | 1454 (1438-1456), worst 1456, n=5 | 3804 (3777-3876), worst 3876, n=5 |
| coldstart-5000w | e327 | 384.5 (377.3-420.2), worst 420.2, n=5 | 1035 (1025-1064), worst 1064, n=5 | 1343 (1332-1378), worst 1378, n=5 |
| coldstart-5000w | head | 252.3 (239.7-281.7), worst 281.7, n=5 | 749.4 (746.1-768.3), worst 768.3, n=5 | 1064 (1055-1083), worst 1083, n=5 |
| coldstart-5000w | qml | 244.5 (229.2-280.9), worst 280.9, n=5 | 753.3 (745.5-761.9), worst 761.9, n=5 | 1067 (1057-1076), worst 1076, n=5 |
| coldstart-5000w | nomod | 245.9 (235.6-279.3), worst 279.3, n=5 | 747.8 (744.8-781.1), worst 781.1, n=5 | 1057 (1053-1102), worst 1102, n=5 |
| coldstart-2000 | base | 374.7 (365.8-408.2), worst 408.2, n=5 | 876.6 (871.1-885), worst 885, n=5 | 3303 (3289-3324), worst 3324, n=5 |
| coldstart-2000 | e327 | 375 (372.4-410.6), worst 410.6, n=5 | 709.3 (697.6-713.2), worst 713.2, n=5 | 2988 (2983-3021), worst 3021, n=5 |
| coldstart-2000 | head | 251.5 (245.6-294.1), worst 294.1, n=5 | 520.5 (511.9-534), worst 534, n=5 | 2192 (2166-2216), worst 2216, n=5 |
| coldstart-2000 | qml | 254 (245.2-284.3), worst 284.3, n=5 | 521.8 (512.2-529.4), worst 529.4, n=5 | 2188 (2155-2206), worst 2206, n=5 |
| coldstart-2000 | nomod | 286.6 (247.1-297), worst 297, n=5 | 523.8 (518.3-535.6), worst 535.6, n=5 | 2166 (2151-2213), worst 2213, n=5 |
| coldstart-2000w first launch | base-cold | 412.2 (369.8-417.7), worst 417.7, n=5 | 889.4 (882.2-899.5), worst 899.5, n=5 | 3322 (3302-3370), worst 3370, n=5 |
| coldstart-2000w first launch | e327-cold | 378.5 (370.3-416), worst 416, n=5 | 721.2 (715.6-734.2), worst 734.2, n=5 | 1021 (1017-1035), worst 1035, n=5 |
| coldstart-2000w first launch | head-cold | 386.5 (378.8-391.3), worst 391.3, n=5 | 657.1 (656-675.3), worst 675.3, n=5 | 976.2 (965.5-989.1), worst 989.1, n=5 |

## 7. Run checks

- base: 115 counted runs; rev ['61a02ae']; coreRev ['61a02ae', 'None']; native ['False', 'None']
- e327: 115 counted runs; rev ['e327a78']; coreRev ['None', 'e327a78']; native ['False', 'None']
- head: 155 counted runs; rev ['32c7d9f']; coreRev ['32c7d9f', 'None']; native ['None', 'True']
- qml: 115 counted runs; rev ['32c7d9f']; coreRev ['32c7d9f', 'None']; native ['False', 'None']
- nomod: 20 counted runs; rev ['32c7d9f']; coreRev ['32c7d9f']; native ['False']
- uhead: 20 counted runs; rev ['a2fc462']; coreRev ['a2fc462']; native ['True']
- base-cold: 5 counted runs; rev ['61a02ae']; coreRev ['61a02ae']; native ['False']
- e327-cold: 5 counted runs; rev ['e327a78']; coreRev ['e327a78']; native ['False']
- head-cold: 5 counted runs; rev ['32c7d9f']; coreRev ['32c7d9f']; native ['True']
