# Tarteeb — add a "Body" tab (cut plan) + selectable bottom sheets

## Context — read first
The Tarteeb app **is already built and working** in this folder (Flutter, Web + Android, Firebase Auth + Firestore, Riverpod). It was built from `TARTEEB_FLUTTER_PROMPT_v2.md`.

**Do not rewrite or restructure what exists.** Read the current code first, then add on top of it:
- Reuse the existing theme, fonts, colors, card style, bottom-sheet style, motion curves, the sync dot, and the debounced Firestore write helper.
- Keep the existing plan screen exactly as it is, apart from the two small changes in sections 1 and 6.

Same rules as before: this is a personal tool. Speed over polish. No tests, no architecture ceremony.

New input file (in the project root): `fitness-plan.json`. Bundle it as `assets/fitness.json` for first run. Its format is in section 2.

## 0. Small fix first: selectable text in task bottom sheets
In the **task details bottom sheet** (and every other sheet that shows `det` text):
- Wrap the content in `SelectionArea`, so I can long-press, select any part and copy it. This must work on Android and on Web.
- Add a **"نسخ النص"** button. It copies the whole rendered detail text as plain text: the title, then the det text with the markdown stripped, then the link URLs.
- Links must stay tappable inside the `SelectionArea`.

Do this first, and let me test it before you continue.

## 1. Navigation
Add a two-tab switch at the top of the screen, under the sticky header: **"الخطة"** (the existing screen) and **"الجسم"** (new).
- Use a pill-style segmented control that matches the design. No new routes and no bottom nav bar.
- Remember the last tab locally.
- The header's ring, title and late pill belong to the plan tab. On the Body tab, the header shows the Body title and its own small ring for today's progress (see 4.2).

## 2. `fitness-plan.json` format (v1)
```
{ app:"tarteeb-fit", v:1, id, title, start, end,
  ramadan: [startDate, endDate],                 // inclusive range; meals & week switch to Ramadan versions inside it
  weight: { start, goal, stretch, min,
            curve: [[fromDate, kgPerWeek], ...], // piecewise expected loss rate
            rule },
  targets:  { kcal:[lo,hi], minKcal, protein, water },   // normal days
  rtargets: { kcal:[lo,hi], minKcal, protein, water },   // Ramadan days
  workouts: { A:{name, ex:[{id, ar, en, reps, gym, why, video}]}, B:{...} },
  session:  { warm, sets, rest, stop, finish, short, rsets, rnote },
  alternate: "ABA,BAB",                          // training sessions alternate A/B continuously from start
  week:  { sat|sun|mon|tue|wed|thu|fri: { w:"T"|"rest"|"walk"|"off", steps, min?, note?, opt? } },
  rweek: { same shape, used inside Ramadan },
  meals:  { slotId: { name, time, opts:[{id, t, kcal, p}] } },   // normal days, in display order
  rmeals: { same shape, used inside Ramadan },
  extras: [{id, t, kcal, p}],                    // off-plan items I can log
  rules: [text], plate: [text], source: url }
```
Notes:
- `w:"T"` = training day. Which workout (A or B) is decided by counting training days from `start`: the 1st is A, the 2nd B, the 3rd A, and so on. A skipped training day does **not** shift the sequence. The next training day keeps its own letter.
- **Expected weight** for a date = `weight.start` (or my **first logged weight** if there is one) minus the piecewise loss from `curve`, linear by day.
- kcal and protein values are estimates. Show them with "≈".

## 3. Saved state (Firestore)
```
users/{uid}/fitPlans/{fitPlanId}       the fitness JSON
users/{uid}/fit/{fitPlanId}            {
   weights:  { "YYYY-MM-DD": kg },             // individual morning weigh-ins
   train:    { "YYYY-MM-DD": "full"|"short"|"skip" },
   steps:    { "YYYY-MM-DD": number },
   meals:    { "YYYY-MM-DD": { slotId: optionId | "custom:<text>|<kcal>|<p>" } },
   extras:   { "YYYY-MM-DD": [extraId, ...] },
   water:    { "YYYY-MM-DD": liters },
   closed:   { "YYYY-MM-DD": true },           // "سكّرت اليوم"
   at }
```
Use the same owner-only rules, the same offline persistence and the same debounced writes as the plan.
Add to the ⋯ menu: **"استيراد خطة التمارين"**. Re-importing with the same `id` keeps all logs.

## 4. The Body tab — one scrolling screen (RTL)
Before `start`, show a calm card: "بتبلش خطة التنشيف بـ15 كانون الثاني". It has a preview of day 1 and still allows logging weight. After `end`, show the final summary card (4.6).

### 4.1 Day strip
Reuse the metro day strip component, over the fitness date range. The ring of each station shows that day's score (4.2). Days inside Ramadan get a small crescent mark. Today is centered.

### 4.2 Today card
- The day name, plus a "رمضان" badge when inside the range.
- **Day score ring**, made of three equal parts: training done (or a rest day), steps ≥ target, and the day closed with kcal inside the target range.
- Three compact stat pills: **السعرات ≈ X / lo–hi**, **البروتين ≈ X / target غ**, **الخطوات X / target**.

### 4.3 Weight card
- A big number: the **7-day average** of my weigh-ins. Next to it, the expected value for today and the difference, green if I'm at or below expected, amber if above.
- A small line chart over the full range: the expected curve (dashed), my weekly averages (solid with dots), and a horizontal goal line at `goal`, with `stretch` fainter.
- **"سجّل وزن اليوم"** opens a small sheet with a numeric stepper (0.1 kg).
- A small hint line: `weight.rule`.
- **Plateau check:** if the weekly average hasn't dropped for 2 weeks in a row, show the rule "نقّص نص رغيف أو زيد ألفين خطوة".

### 4.4 Training card
- **Training day:** show "تمرين أ" or "تمرين ب" (from the sequence) with minutes. Tapping it opens a sheet with:
  - the warm-up line;
  - the exercises list (Arabic name, the English name in code style, reps, sets, the gym alternative, the benefit, and a "فيديو" link);
  - finish, rest and stop lines;
  - inside Ramadan, `rnote` and `rsets` instead of `sets`.
  - Buttons: **✓ خلصت** / **النسخة القصيرة** / **ما تمرنت**.
- **Rest or walk day:** show the walk note.
- **Off day:** "راحة كاملة".
- **Missed-days rule:** if yesterday was a training day marked skip (or left empty), show a red line: "ممنوع تفوّت يومين ورا بعض، اليوم ولو النسخة القصيرة".
- **Steps:** show the target and a quick-entry field. Typing a number is enough, no step-counter integration.

### 4.5 Meals card — the main daily interaction
One row per meal slot of the day (`meals`, or `rmeals` inside Ramadan). Each row has the slot name, the time, and the chosen option, or "اختار".
- Tapping a row opens a sheet with the slot's options as selectable cards (text, ≈kcal, ≈p). The last card is **"أكلت شي تاني"**, a free text field with optional kcal and protein.
- Below the meals: an **"خارج الخطة"** row with the `extras` as toggle chips (for example "صحن تاني +400").
- **Water:** a row of tappable glasses (0.25 L each) up to the target.
- At the bottom: **"سكّرت اليوم"**. It marks the day closed and shows a one-line verdict: inside the range / under `minKcal` (warn: "لا تنزل تحت 1700") / over. Protein under target shows a hint with the 2 highest-protein options for tomorrow.
- Collapsible "قواعد الصحن": the `plate` lines.
- **Fast flow:** I usually fill all meals at the end of the day in under 30 seconds. Make the sheets open and close quickly, and auto-advance to the next empty slot after a choice.

### 4.6 Week summary (collapsible, at the bottom)
- Training sessions done this week / planned.
- Average steps.
- Average kcal and protein on closed days.
- The weight change this week.
- **"نسخ ملخص الأسبوع لـClaude"** copies a plain-text summary: the dates, the weigh-ins, the averages, the trainings, the off-plan extras count, and the plateau flag, so I can paste it into my fitness chat.
- A collapsible "القواعد" list (`rules`), and a link to `source`.

## 5. Link with the existing plan
The main plan has daily habit tasks for training and walking, with ids `MM-DD-hw` (home workout) and `MM-DD-wk` (walk).
- When I mark training **full or short** in the Body tab, mark the plan task `MM-DD-hw` of that date done, if it exists. When I unmark it, unmark that task.
- When steps ≥ target, mark `MM-DD-wk` done, if it exists.
- One way only, Body → Plan. Never write fitness data from the plan tab.

## 6. Done when
- [ ] I can select and copy any part of a task's details, and "نسخ النص" copies everything.
- [ ] I can switch tabs, and the plan tab behaves exactly as before.
- [ ] I can log weight, training, steps, meals, extras and water on the phone, and the web shows them within seconds.
- [ ] A/B alternation, Ramadan switching and the expected-weight curve are correct for the dates in the JSON.
- [ ] Marking training also ticks the matching plan habit.
- [ ] "نسخ ملخص الأسبوع" gives a clean text summary.
- [ ] Web is redeployed, and the Android APK builds.
