# AMS Stop Complaining — specification

Version 0.1 (1), 16 Dec 2026. iPhone only, iOS 26. After Will Bowen, *A Complaint Free World*, and the Tim Ferriss
clip with Jason Fried (the band that switches wrists and resets the clock; "I have to" → "I get to").

## 1. The rules (Core/Sources/StopCore/Rules.swift)
- **Free day**: a whole calendar day (device calendar and time zone), from the start day on and before today, with no live complaint.
- **Count** ("Day N of 21"): free days in a row right before today. A complaint today → 0. Today counts once it is over.
- **Longest run**: the longest such row so far (current included). **Free days**: all free days since the start.
- **Wrist**: the start wrist, flipped once per live complaint said on or after the start day (a removed complaint flips it back). "Start over" keeps the band where it is.
- **Catches** never change the count or the wrist.
- **Goal** 21. At 21+ the ring is full and says "21 days!"; counting goes on.
- **Stages** (by longest run): 0–2 Unaware, 3–9 Aware, 10–20 Trying, 21+ Done.
- **Day states** (History): before start (complaints there count for nothing), free, started again (a complaint that day), today, today started again, future.
- **Start over**: longest run, free days and stage count from the new start day; all records stay in History.
- **Most often**: the kind said most in a month; a tie goes to the book's order (complaint, gossip, criticism, sarcasm).
- Only complaints said out loud count (first start and guide say so).

## 2. Data (Model.swift, DataGuard.swift, App/Sources/Store.swift)
- One file `stop.json` in `iCloud.com.schabbauer.AMSStopComplaining/Documents`, format 1.
- Records: Complaint (id, at, kind, better, photo), Catch (id, at), Evening (id = day "yyyy-MM-dd", wentWell, photos ≤ 4). Each has meta (createdAt, modifiedAt, deletedAt).
- Settings merge in two parts. Reminder (eveningOn, hour, minute): the newest change wins. Start (startDay, startWrist, startAt, startChosen): a start chosen on purpose (Change start, Start over, restore) beats a first-start-screen start; two chosen: newest wins; two first starts: the EARLIEST wins (a new phone always comes later than the real start).
- OwnRule (id, text, counts) — his own additions to what counts.
- Merge: per record, newest modifiedAt wins; equal times settled by the record's text (same on every device). Removals are tombstones, kept for good.
- Unreadable records are kept as raw JSON and written back untouched. A file from a newer format is never written.
- The store is Walk Through's proven store: local copy outside iCloud read first and always written; nothing written before the shared file was read; a device holding nothing never writes; after an empty start the shared settings win, and a first start is stamped as the oldest possible change, so a real start from another device always wins, also through a conflict copy (a new phone never replaces the real start day); the app writes at once when it leaves the screen; a new day with the app open refreshes Today; conflict copies merged; daily safety copy (60 kept), each read back before it counts; restore re-stamps records so it holds on every device.

- **Since 0.2: nothing touches iCloud on the screen's thread.** 0.1 froze at start: `Store.init` asked iCloud for its folder (`url(forUbiquityContainerIdentifier:)`), then read the shared file with a coordinated read — at init, again when the app became active, and twice per word from iCloud's list (four reads in the first seconds) — and wrote it, all on the main thread. Now:
  - The start reads only this device's own copy (`Application Support/AMSStopComplaining/stop-local.json`, a local file) and the first screen shows from it. `fileState` starts as `looking`; its notice shows only after 3 s.
  - `Disk` (in Store.swift) does every touch of the shared folder on one serial queue (`io`): the folder lookup (once per start, result in `Store.place`, nil for the first moment), `look()` (read + offline file + conflict copies + safety copy list + iCloud state), `write()` (merge + proof + write + daily safety copy), `fetchNewest()` (Sync now). Results are applied on the main thread by `Store.apply` / `Store.finishWrite` with the same rules as 0.1.
  - One look at a time; asked again meanwhile = one more look. Words from the watcher are gathered for 0.3 s into one look. One write at a time; a change made during a write is merged into what the write returns (never replaced) and written right after.
  - This device's own copy is still written on the spot at every save (before `flush()` returns), so a press is on the iPhone even if the app is stopped before the shared write ends. The shared write holds a background-task moment from iOS.
  - A coordinated read gives up after 20 s, a write after 30 s (`NSFileCoordinator.cancel()`); a write given up counts as "waiting to share", tried again after 20 s.
  - iCloud is asked to fetch the file at most every 10 s (0.1 asked at every look and at every word from iCloud's list, which could loop).
  - The watcher (file presenter + iCloud list) listens only while the app is in front: removed in the background, added back when active (Apple's rule for file presenters on iOS).
  - The shared file is written with `completeUntilFirstUserAuthentication` (iCloud's own default; 0.1 used `completeUnlessOpen`, which in AMS Beast Mode kept iCloud from replacing the file). The device's own copy keeps `completeUnlessOpen`.
  - The widget's keychain snapshot is written off the main thread, in order.
  - Start log (`StartLog.swift`): three lines per start (version, first screen after n s, how long iCloud took for each piece), a line when a shared write took over 1 s or has not come back after 45 s, when iCloud has not answered 3 s after the start, when the main thread stood still over 1.5 s (`StallWatch`, with what the app was doing) and when the start before never showed its first screen. Times and plain words only, never data, in the iPhone's own clock time. Kept on the device (`Application Support/AMSStopComplaining/start-log.txt`, last 300 lines); copied to `Documents/Log/start <device>.txt` in the iCloud folder ONLY when one of the slow-or-wrong lines was written since the last copy (first look over 1 s counts) — after the first look and when the app goes to the background. Off in tests.
  - A write that finds the file already holding everything this device knows writes nothing (0.1 rewrote and re-uploaded the file at every start).
  - Conflict copies are cleared from iCloud's list only after the store merged them and wrote this device's own copy (`Disk.clearConflicts`, by the fingerprint of their bytes); one not on the device yet is left alone (`hasLocalContents`).
  - A change of Apple account is remembered (`accountChangeOpen`) until the first look has set the offline file aside too.
  - iCloud's list counts as "known" only from a finished gathering while the app is listening (never from a list stopped half-way).
  - Presses from outside (Lock Screen, Action Button, links) are saved as soon as this device's own copy says the challenge is started — not only once the shared file is ready.
  - A conflict copy is always followed by a save (it may be this device's own save that lost). One not on the device yet is asked of iCloud at most once a minute, 15 s at most. "Put back" refuses a copy that is still in iCloud ("Still coming from iCloud") instead of waiting for it.
  - Still on the main thread, on purpose (a person pressed and waits for the answer): "Make a copy now" and "Put back". A new photo is written plainly (no coordinator). The Safety copies page reads what each copy holds in the background.
  - Today's notice after 3 s without an answer: "iCloud has not answered yet. What you change is saved on this iPhone and sent on as soon as it does."
  - Tests: `-testHome <name>` reuses one temporary folder across launches (screen test "saved days are there after a restart").

## 3. Photos (App/Sources/Photos.swift)
- JPEG, longest side 2048, quality 0.82, in `Documents/Photos/` next to the data file (so they travel through iCloud).
- Added from the library (PhotosPicker, no permission question) or the camera (asks once).
- One photo per complaint ("what set it off"), up to 4 per evening.
- 0.1 never deletes a photo file: a removed photo is no longer shown, its file stays in the folder (another device's newer change or a safety copy put back may still need it).
- Not yet downloaded: a cloud placeholder; it tries again every 2 s for a minute, then shows "photo not found".

## 4. Screens
- **First start**: four rules, "Your band starts on" Left/Right, "Start today" (purple). Shown only when the shared file was read and holds no start.
- **Today**: notices (iCloud, save problem, outside problem); ring; wrist chip; Longest run / Free days / Caught today; "I complained" (purple, line under it: switches your band and starts again at day 0); "Caught it in time" (green tint, toast "Caught it — N today"); Evening check card (indigo; indigo tick when filled; photo count); Today's complaints (tap = change).
- **Turn it around** (sheet): banner (band now on …, Day 0, longest run stays …) for a new complaint; kinds 2×2 with meaning line; "I get to …" / "Could we …" starters; better line (Enter = new line); photo (choose/take/remove); Cancel (new: takes the complaint back) / Save; for an existing one "Remove this complaint" with confirmation.
- **Evening check** (sheet): day header with catches/complaints; what went well; photos (n of 4, remove with ×); "Also write it in PARAGON" (today only, remembered on this iPhone); Cancel / Save. PARAGON that does not open → red notice on Today.
- **History**: Month (grid Monday first; purple disc = free day, purple ring = started again, green dot = caught; today = a disc of its own in History's orange (`Theme.history`, D9821F; 0.2 had black/white, his pick 0.2.1) with a white number, never drawn as a free day; today started again = that disc with the purple ring around it; the row of signs under the grid reads Today · Free day · Started again · Caught it; the mark of every state comes from `Rules.mark`; tap a past day → Day detail), month figures (most often, caught, days started again), journey (stage of 4). Year (bar of free days, restarts, catches per month; tap = that month). Photos (by day, newest first; purple mark = from a complaint; tap = viewer).
- **Day detail**: state, caught count, complaints (tap = change), evening text and photos, Fill in / Change.
- **What counts?** (sheet, Done): the meaning (out loud, about what is wrong, no request), six lines of what counts and what doesn't (WhatCounts in Rules.swift); "Does it count?" — three yes/no questions, a "no" ends it (doesn't count), three yeses = it counts; from Today it then offers "I complained", from a new Turn it around "Take it back"; "My own rules" — OwnRule records (text, counts yes/no), + Add, tap = change or remove (sheet Cancel/Save), merged per record through iCloud. Opens from Today (word button under Caught it in time), Turn it around ("Not sure it counts? Check it") and Settings.
- **Settings**: start day + wrist (sheet, Cancel/Save), start over (keeps everything), evening reminder on/off + time, Action Button and Lock Screen how-to, Walk Through status line, PARAGON toggle, Tracking note, iCloud state, Sync now, Safety copies (make, put back), stored counts, How it works, What's new, version.

## 5. Outside the app
- **Links in**: `amsstop://today | complained | caught | evening | history` (unknown → today). "I complained" / "Caught it" presses are kept on the iPhone with the moment of the press until the data is ready and saved then. "Turn it around" opens only when no other sheet is open; otherwise a notice "Saved — band now on … wrist".
- **App Intents** (open the app): I complained, Caught it in time, Evening check; Siri phrases; Control Center / Lock Screen / Action Button controls for the first two.
- **Widget** "Day of 21": circular gauge, rectangular, inline, small. Reads a keychain snapshot (start day, last complaint day, longest, wrist) from group `D24ENP83QQ.com.schabbauer.AMSStopComplaining`; works out the count itself every midnight (tested equal to the app's count for a month).
- **Walk Through**: writes `Documents/Glance/complaints.json` into `iCloud.com.schabbauer.AMSWalkThrough` (tile "complaints", figure "7 of 21", line "Longest run N days", bar, doneToday = evening filled). Needs that container assigned to this app at Apple and Walk Through's tile `complaints` (Walk Through's next release). Status shown in Settings.
- **PARAGON**: `amspara://capture?text=Stop Complaining — day N of 21: <line>&target=today&note=1` (works with PARAGON as it is).
- **Tracking**: nothing yet; Tracking's next release can read the same Walk Through figure file and tick a habit on a complaint-free day.
- **Evening reminder**: one repeating notification at the set time; tap → evening check.

## 6. Colours and signs
Purple AF52DE/BF5AF2 = band, I complained, started again (ring), free day (disc). Orange disc = today in History (orange is History's colour: its tab, its headings, the Free days figure). Green = caught it. Amber = History, free days total. Brown = most often. Indigo = evening. Blue = photos. Red = alarm only. Full list: "Signs in this app" in How it works (Guide.swift).

## 7. Tests
- Core (21, seconds; 0.2 adds "today has its own mark"): rules, wrist, catches, removal, stages, day states, most often, widget count = app count for a month, demo day 7; safe reading, merge, ties, empty device, restore, photos still used; links, PARAGON line, Walk Through figure; guide parts and circles, What's new = version.
- Screen tests (4; 0.2 adds: saved days are there after a restart, History marks today): start → complain → kind → save → caught → evening; Cancel takes a complaint back; pictures (8 screens, day + night).

## 8. Known open points
- 0.2, left from the second review: a press from the Lock Screen is cleared from its waiting list after `flush()` even if this iPhone's own copy could not be written (disk full) — it is then in memory and in the next shared write only. A brand-new phone whose first finished iCloud list is still empty shows the first-start page and writes its own file; the real start still wins when the real file arrives (first start is stamped oldest). After an Apple-account change with iCloud's folder not reachable, the offline file is used as the shared file until iCloud is back (as in 0.1).
- 0.2: the cause of the 0.1 freeze was found by reading the code, not seen on the iPhone (its logs were not reachable). If a start is slow again, read `Documents/Log/start <device>.txt` in the app's iCloud folder first.
- 0.2: "How it works" still describes today as "extra ring, pale fill" (guide updates are paused until 31 Dec 2026) — bring the History part, its picture and the sign "today" up to date at the first release after that.
- A file that iCloud never reports as current stays "Waiting for iCloud" (shown on Today); AMS Beast Mode reads such a file anyway after 20 s — not built here.
- Walk Through's figure is written only by a device holding the started data. Its doneToday is from the last time the app was open: Walk Through should trust it only when `updated` is today.
- Two devices changing the same evening or complaint: the newer change wins whole. Time-zone travel: days follow the zone the iPhone is in now.
- Walk Through's Board needs its own release to show the `complaints` tile; Tracking's habit needs Tracking's release.
- The Action Button / Lock Screen buttons open the app (they do not log silently in the background).
