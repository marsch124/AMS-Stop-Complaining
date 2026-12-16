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
- **History**: Month (grid Monday first; filled purple free, ring started again, green dot caught, today extra ring; tap a past day → Day detail), month figures (most often, caught, days started again), journey (stage of 4). Year (bar of free days, restarts, catches per month; tap = that month). Photos (by day, newest first; purple mark = from a complaint; tap = viewer).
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
Purple AF52DE/BF5AF2 = band, I complained, started again, free day. Green = caught it. Amber = History, free days total. Brown = most often. Indigo = evening. Blue = photos. Red = alarm only. Full list: "Signs in this app" in How it works (Guide.swift).

## 7. Tests
- Core (20, seconds): rules, wrist, catches, removal, stages, day states, most often, widget count = app count for a month, demo day 7; safe reading, merge, ties, empty device, restore, photos still used; links, PARAGON line, Walk Through figure; guide parts and circles, What's new = version.
- Screen tests (3): start → complain → kind → save → caught → evening; Cancel takes a complaint back; pictures (8 screens, day + night).

## 8. Known open points
- Walk Through's figure is written only by a device holding the started data. Its doneToday is from the last time the app was open: Walk Through should trust it only when `updated` is today.
- Two devices changing the same evening or complaint: the newer change wins whole. Time-zone travel: days follow the zone the iPhone is in now.
- Walk Through's Board needs its own release to show the `complaints` tile; Tracking's habit needs Tracking's release.
- The Action Button / Lock Screen buttons open the app (they do not log silently in the background).
