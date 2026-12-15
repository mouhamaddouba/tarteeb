# Tarteeb (ترتيب) in Flutter — quick build, Web + Android

## Goal
Port my working HTML dashboard to Flutter so I can open it on my **phone** and on the **web**. The app must **save my progress** (what I finished, what I postponed, what I didn't do) and **sync it between the two**.

**This is a personal tool. Speed over polish.**
- No clean-architecture ceremony, no tests, no lints work. A few files is fine.
- The UI only has to look close to the reference and feel smooth.

## Inputs (all in the project root)
- `tarteeb-reference.html` — the working app. **It is the source of truth for the look AND the logic.** Read its `<script>` and port these functions 1:1 to Dart:
  - `index`
  - `eff`
  - `lateList`
  - `loadOf`
  - `suggestions`
  - `rebalance`
  - `report`
  - the summary text built in the `#cpyB` handler
  - the per-task copy text built in the `cp` handler
- `plan-before-ramadan.json` — my current plan. It is **format v2** (section 2). Bundle it as `assets/plan.json` for first run.

## 1. Stack
- Flutter stable. Targets: **Web** and **Android**.
- **Firebase free plan (Spark):**
  - `firebase_auth` with Google sign-in, so the phone and the web are the same user.
  - `cloud_firestore` with offline persistence on.
- `flutter_riverpod` for state. Keep it minimal.
- Also allowed: `file_picker`, `url_launcher`, `shared_preferences`.
- Fonts bundled as assets: IBM Plex Sans Arabic (400–700), Figtree (700/800).
- Deploy the web build to GitHub Pages. Put the command in the README.

## 2. Plan file format v2
```
{ "app":"tarteeb", "v":2, "id":"2026-12-16", "title":"...", "start":"YYYY-MM-DD", "end":"YYYY-MM-DD",
  "cats":  { code: [name, "#hex"] },          // "fx" = fixed routine
  "links": [ [label, "https://..."] ],
  "det":   { key: "light markdown text" },     // "## h", "- li", "1. li", [t](https://..), `code`, **b**
  "days":  { "YYYY-MM-DD": { "n": note, "c": capacityMinutes,
             "t": [ [id, text, cat, priority, linkIndex, extra?] ] } } }
```
`extra` is optional and has these fields:
- `m`: minutes.
- `k`: track id. Tasks in a track are a sequence.
- `s`: the task's order inside its track.
- `due`: deadline as an ISO date.
- `d`: a key into `det`.
- `h`: `1` means a daily habit.

Task kinds:
- **fixed** = category `fx`. Shown as chips. Not counted in progress, never late.
- **habit** = `h:1`. Counted in that day's progress. **Never late and never carried over.**
- **work** = everything else. These can be late, pulled ahead, postponed and rebalanced.

Task ids are stable across plan versions. Re-importing a plan with the same `id` keeps all progress.

## 3. Saved state (Firestore)
```
users/{uid}/meta/active      { planId }
users/{uid}/plans/{planId}   the plan JSON (~120 KB)
users/{uid}/progress/{planId}  { done: {id:1}, moved: {id:"YYYY-MM-DD"}, at }
```
- Rules: only the owner (`request.auth.uid == uid`) can read and write.
- Writes are optimistic, debounced by 500 ms, with one write in flight at a time.
- The app works offline, then syncs when it's back online.
- **Import progress** (⋯ menu) must accept the "export" file from the HTML app, `{plan, at, done:[ids], moved, late}`, so I can move my current ticks over.

## 4. One screen (RTL Arabic) — copy the reference exactly
Layout, top to bottom:
1. Sticky header: progress ring, title, "N من M", late pill, sync dot, ⋯ menu.
2. Metro day strip: stations with a conic progress ring each, today label, month name on day 1, a red dot on days with late tasks. It snaps and auto-centers on the selected day.
3. Day header: date, the day note, done/total, and the line "شغل مركّز ≈ X ساعة من Y".
4. Progress bar, plus the "all done" banner when the day is complete.
5. **Late section** (shown on today only), with a **"رتّب المتأخر"** button.
6. Today's tasks, sorted with work first, then habits, then by priority.
7. **"عندك وقت زيادة؟"** — the pull-ahead suggestions. Each one has an "اعملها اليوم" button.
8. "خلصت (n)" — a collapsible group.
9. Fixed chips.

Bottom sheets:
- **Task details** (tap a task card):
  - Chips: category, priority, minutes, "x من n" in its track, deadline.
  - The rendered `det` text and the link.
  - Actions: ✓ تم / اعملها اليوم / أجّلها لبكرا / رجّعها لموعدها / **نسخ لـClaude**.
  - **Show the task id**.
- **Rebalance preview:** grouped by track, with an "طبّق التوزيع" button. Use the same algorithm as `rebalance()` in the reference.
- **Menu:**
  - import plan
  - import progress
  - export progress
  - copy late summary
  - sign out

Motion:
- The check draws in, then pops.
- Cards reorder with animation (~380 ms, `Cubic(0.2,0.8,0.2,1)`).
- Switching days slides 18 px and fades.
- Rings and bars tween.
- Respect `disableAnimations`.

Mixed Arabic/English text must render in the right order. Isolate Latin runs, the way `bidi()` does in the reference.

## 5. Done when
- [ ] I tick a task on the phone, and the web shows it within seconds (and the other way round).
- [ ] It works offline and syncs later.
- [ ] Postpone, pull-ahead and rebalance behave exactly like the HTML app on the same data.
- [ ] Re-importing the same plan keeps my progress.
- [ ] "نسخ ملخص المتأخر" and "نسخ لـClaude" give the same text as the HTML app.
- [ ] Web is deployed, and the Android APK builds.
