# Immunization Due-Date Tracker — offline vaccine schedule app for clinics and parents

Enter a child's date of birth and the app generates their whole immunization schedule —
every dose, with the date it may first be given, the date it is due, and the date it
counts as overdue. It catches a child up who started late, flags a dose given too early
instead of accepting it, and holds a digital immunization card. Everything stays on the
device.

Explainer site: **[docs/index.html](docs/index.html)** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).

> **A wrong due date sends a real child for a real injection at the wrong interval.**
> This tool computes dates from a schedule **data file**, not from rules written into the
> code. Every schedule carries the document it was transcribed from, that document's
> publisher, its version and the date it was transcribed, and every single row says where
> in that document it was read. The app shows all of that on screen, next to the dates.
> **The clinic is responsible for verifying the loaded schedule against the current
> published schedule before giving a dose.** See [Schedules and where they came
> from](#schedules-and-where-they-came-from), which is the most important section of this
> README.

## What it does

- **A whole schedule from one date.** Type the date of birth, pick a schedule, and every
  dose is dated.
- **Three dates per dose, kept apart.** The earliest this child may receive it, the date
  the schedule says it is due, and the date it counts as overdue. Conflating those is how
  a child gets injected at the wrong interval.
- **Catch-up that falls out of the arithmetic.** For a child who starts late, each dose's
  earliest date is measured from the dose actually given before it, not from the date it
  *should* have been given. Give dose 1 today and dose 2 moves to today plus the minimum
  interval. No series is ever restarted — both source documents say explicitly not to.
- **A dose given too early is flagged, never silently accepted.** Where the schedule
  states a minimum age or a minimum interval and the dose was given before it, the dose is
  marked **invalid** with how many days too soon. Where the schedule states no minimum,
  the app says so and asks the clinic to check, rather than guessing either way.
- **Overdue and due counts** across every child on the device, on the first screen.
- **A digital immunization card with a QR code** — see [The QR code is not
  proof](#the-qr-code-is-not-proof).
- **An append-only register.** No entry is ever edited or deleted. A correction is a new
  entry referencing the one it corrects, with a reason, and the original stays visible.
- **Offline, private, no account.** No sign-up, no server, no analytics, no network calls,
  no fonts fetched from anywhere.

## Who it's for

Pediatric and general practice clinics, barangay health stations and anganwadi workers in
India and the Philippines, and parents keeping track of their own child's doses. It is
built for the moment a parent arrives with a paper card and someone has to work out what
is owed today.

## Schedules and where they came from

Three schedules ship with the app, in `assets/schedules/`. **None of them was written from
memory.** Each was transcribed from a document that was actually retrieved and read, and
each file records which one.

| Schedule | Source document | Publisher | Version | Doses |
| --- | --- | --- | --- | --- |
| `in-uip` | *Frequently Asked Questions on Immunization (For Program Managers)* — Table 2: National Immunization Schedule, p.9 | Ministry of Health and Family Welfare, Government of India (published by JSI India) | 2017, with three rows updated from WHO country-reported data for 2025; HPV row from the Government of India launch document of 28 February 2026 | 28 |
| `in-iap` | *Table I — IAP-ACVIP Immunization Timetable 2023: Vaccines for Routine Use*, Indian Pediatrics vol. 61, 15 February 2024 (<https://www.indianpediatrics.net/feb2024/113.pdf>) | Indian Academy of Pediatrics, Advisory Committee on Vaccines and Immunization Practices (ACVIP) | 2023 | 41 |
| `ph-nip` | *Childhood Immunization Schedule 2027* (revised December 2026), National Immunization Program rows | Pediatric Infectious Disease Society of the Philippines with the Philippine Pediatric Society and the Philippine Foundation for Vaccination — **not** the Department of Health | PIDSP 2027, cross-checked against WHO country-reported data for 2025 | 20 |

UIP, IAP and DOH EPI/NIP are real programmes and are named here as such. **What this tool
has is a transcription of a published table, not the programme's own data feed.** Read
these caveats before relying on any date:

- **The Indian UIP document is from 2017.** On three points it disagrees with WHO's
  country-reported data for India for 2025, and on those three the file follows the 2025
  data and says so in the row: fractional IPV (2 doses in 2017, 3 in 2025), TT versus Td at
  10 and 16 years, and Measles versus MR. Confirm all three locally.
- **The IAP timetable is the 2023 one** (published 15 February 2024). A search on
  22 December 2026 found no later children's timetable, but check iapindia.org or acvip.org
  before relying on it. It replaced 2020/21 on 28 December 2026. What changed: HPV is for
  **girls and boys**, 2 doses 6 months apart from 9–14 years (it was one row at 10–12 years).
  A **Td dose at 16–18 years** is new. Tdap stays at 10 years, with the timetable's footnote
  range of 10–12. The other rows match Table I. The 3-dose HPV schedule from 15 years, and
  for immunocompromised children, is in a note, not generated; every HPV dose of a series
  begun at 15 or older carries a warning saying so, so it never reads as complete. The IAP timetable is a
  professional body's recommendation, not law, and differs from the free government schedule.
- **India gives one free HPV dose to girls aged 14 since 28 February 2026** (Gardasil-4, at
  government facilities, then on routine immunisation days after the 90-day launch drive).
  The UIP file carries it as one row: due on the 14th birthday, given only before the 15th,
  offered from 28 February 2026. A girl who turned 15 on or before that day gets no row,
  because there was no national dose before it. The row is not shown for a child recorded as
  a boy. Where the sex field does not read as female or male, it is shown with a warning.
  A dose already recorded always stays.
- **No DOH document could be retrieved for the Philippines.** `doh.gov.ph` refused every
  automated request. The Philippine file is therefore PIDSP's published calendar plus WHO's
  country-reported data, which agree on every row, and it is labelled as such everywhere —
  including in its own `sourcePublisher` field, which reads "NOT the Department of Health".
  Verify it against the DOH National Immunization Program schedule.

### Named rules the engine implements

| Rule | Where it comes from | How it is used |
| --- | --- | --- |
| Minimum 4 weeks between two doses of the same multi-dose vaccine | UIP: FAQ Q54, p.25, quoted verbatim in each row | A dose given sooner is marked invalid |
| PCV: 2 months instead of 4 weeks | UIP: FAQ Q54, p.25 | Calendar months, not 61 days |
| JE: 3 months instead of 4 weeks | UIP: FAQ Q54, p.25 | Calendar months |
| Upper age limits — BCG 1 y, OPV 5 y, Measles/MR 5 y, DPT 7 y, JE 15 y | UIP: FAQ Q29, pp.13–14 | An outstanding dose past its limit says so, so a clinic is not sent to ask for a dose the programme will not give |
| Never restart an interrupted series | UIP FAQ Q54; PIDSP "resume without repeating previous doses" | The engine has no concept of restarting a series |
| DTP / polio / Hib / PCV primary series: 4 weeks | PIDSP 2027 per-vaccine annotations | Applied to the Philippine pentavalent, bOPV, IPV and PCV rows |
| MMR dose 1 to dose 2: 4 weeks | PIDSP 2027 | Applied to the Philippine MMR row |
| Minimum ages: BCG and HepB at birth, DTP/polio/PCV 6 weeks, HPV 9 years | PIDSP 2027 | Earliest valid date; a dose before it is invalid |
| UIP HPV: one dose, girls aged 14, offered from 28 Feb 2026; not for girls already given any HPV vaccine | PIB, *Cervical Cancer Vaccination Campaign Launched*, 28 Feb 2026 — <https://static.pib.gov.in/WriteReadData/specificdocs/documents/2026/feb/doc2026228807201.pdf> | `forSex`, `offeredFrom` and `endsBefore` on the row; due from the 14th birthday (or 28 Feb 2026 if later) until the day before the 15th |
| IAP HPV: 2 doses 6 months apart, 9–14 years, girls and boys; 3 doses 0-2-6 months from 15 years or immunocompromised | IAP-ACVIP 2023, Table I and footnotes i, k — <https://www.indianpediatrics.net/feb2024/113.pdf> | Dose 2 is due 6 months after dose 1 was actually given (`afterPrevious`), which is **not** a minimum interval: a sooner dose is flagged for checking. The 3-dose schedule is not generated: a series begun at 15 or older (`otherScheduleFrom`) carries a warning on every HPV dose |
| IAP Td at 16–18 years; Tdap at 10 years (footnote h: 10–12 years) | IAP-ACVIP 2023, Table I and footnote h | Td is a new row; Tdap keeps the 10–12 year range |
| Booster intervals ("6 months to more than one year after the primary doses") | UIP: FAQ Q54 | **Not** used as a minimum — it is a recommended range, so no booster row carries one |
| Grace period before "overdue" | **Nobody.** No published schedule states one | This app's own setting, default 14 days, editable in Settings and labelled as the app's, not the programme's. Where a schedule gives a range ("16–24 months") the range is used and the setting is ignored |

Where a schedule states no minimum age and no minimum interval for a row — which is most
of the IAP timetable, because that document prints ages only — the app **cannot** say
whether an early dose counts, and says exactly that instead of pretending either way.

### Replacing or adding a schedule

Edit a file in `assets/schedules/`, or add one and list it in
`bundledSchedulePaths` in `lib/data/schedule_library.dart`. The parser **refuses** a file
that does not carry `sourceTitle`, `sourcePublisher`, `version`, `transcribedOn` and a
`sourceNote` on every row, so an unattributed schedule cannot reach the engine. A schedule
with an empty `doses` list is legal and is handled everywhere — an empty schedule a clinic
must fill in is far safer than a plausible-looking one somebody invented.

## The QR code is not proof

The card screen draws a QR code holding the doses the device has recorded. **It is not
signed, and the app never suggests otherwise.** The payload's first line is literally
`OPENMSME-IMM-CARD/1 UNSIGNED`, the card screen prints "Unsigned · a copy of the record,
not proof of it" under the code, and the notice travels inside the payload itself.

Anyone can generate a QR code containing any text, including this exact format with
different dates. Scanning one tells you what *some* device recorded and nothing about who
issued it or whether the doses were given. The paper card and the clinic register remain
the record.

A signature would only mean something if the clinic reading it already trusted the key
that made it, which needs key distribution this offline, account-free tool does not have.
An unsigned card that says so is safer than a signed one that looks authoritative while
the reader has no way to check the key.

## Who can read the data

Everything the app holds — names, dates of birth, guardians and doses — is written to one
store on the device under the key `openmsme.immunization.register.v1`, through
`shared_preferences` (Android `SharedPreferences`, iOS `NSUserDefaults`). Nothing else,
and nowhere else.

**Who can read it:** anyone who can unlock the device and open the app; on a rooted or
jailbroken device, anything with file access; and whoever can read a device backup, since
a backup copies the store wherever the backup goes. The app adds **no password of its
own** — the device lock screen is the only thing protecting it. "Copy card text" puts the
record on the system clipboard, after which this app no longer controls where it goes.

There is no account, no server, no sync, no analytics and no automatic backup. The app
makes no network calls at all and loads no font from anywhere. Uninstalling it deletes the
register. A test in `test/no_network_test.dart` fails the build if any of that changes.

**One caveat about a web build, which this repository does not ship.** `flutter build web`
produces a page that fetches Flutter's own CanvasKit and the Roboto font from Google's CDN
at run time. That is the Flutter web engine's default, not this app's code, and it is why
the deliverable here is the mobile app. If you do build for the web, serve CanvasKit
locally and bundle a font, or the page will tell Google every time a clinic opens it.

## Build & run

Flutter 3.44 or newer with Dart 3.12.

```sh
flutter pub get
flutter test                # the engine, the dates, the register, the shipped schedules
flutter analyze
dart format --output=none --set-exit-if-changed .
```

This repository holds no `android/` or `ios/` folder, because none was needed to build and
test the thing itself. To run it on a device, generate them first:

```sh
flutter create --platforms=android,ios .
flutter run
flutter build apk --release
```

## How the code is laid out

```
lib/
  domain/   pure Dart: every clinical rule, no Flutter imports, unit-tested
  data/     local persistence and reading the schedule files
  ui/       screens and widgets
assets/
  schedules/  the schedule data files, one per programme
test/       the engine, exhaustively; the dates; the register; the shipped schedules
docs/       the explainer site published with GitHub Pages
```

| File | What it owns |
| --- | --- |
| `domain/calendar_date.dart` | `CalendarDate` and `AgeOffset`: a day with no time and no time zone, and age arithmetic on it |
| `domain/schedule.dart` | A schedule, its rows, its provenance, and the parser that refuses an unattributed one |
| `domain/engine.dart` | The scheduler: windows, catch-up, early-dose validity, what to do next |
| `domain/register.dart` | Children, and the append-only register of doses and corrections |
| `domain/card.dart` | The card payload and its unsigned notice |

### Why dates are not `DateTime`

A local `DateTime` carries a time zone. Adding `Duration(days: 7)` to one across a
daylight-saving boundary moves the clock by 7 × 24 hours, which can land on the day before
or the day after the intended one. One day either way is a real child injected at the wrong
interval. So every clinical date is a `CalendarDate` — year, month, day, nothing else — and
the arithmetic underneath uses `DateTime.utc`, which has no daylight saving anywhere, purely
as a calendar table. No UTC instant escapes that file. The round trip is tested for **every
day from 1900 to 2100**.

Weeks and months are also kept apart, because they are different arithmetic: "6 weeks" is
exactly 42 days, and "9 months" is the same date nine months on, which is 273 days from
15 January and 275 from 15 April. The schedule files say which unit each row uses and the
engine never converts between them.

## Dependencies, and why each one is here

Two, plus the Flutter SDK and the lint rules.

| Dependency | Why |
| --- | --- |
| `flutter` | The SDK. |
| `shared_preferences` | The smallest well-known local store that works on both platforms. The register is a few hundred lines of JSON; a database engine would be more moving parts for no gain. |
| `qr` | Pure-Dart QR encoding. Writing a correct QR encoder — Reed–Solomon, masking, version selection — is several hundred lines of work that has no business being in this repository. The drawing is ours: 30 lines of `CustomPainter`, so no widget package is needed either. |
| `flutter_lints` | Lint rules, development only. |

No state-management, date, i18n, HTTP, font, analytics or crash-reporting package. State is
one `ChangeNotifier` behind an `InheritedNotifier`; dates are the tested functions in
`lib/domain/`.

## Scope and accuracy — what it does NOT do

- **It is not a source of truth for any immunization schedule.** It reads a transcription
  of a published table and shows you which one. Verify it. See the caveats above: the
  Indian government document is from 2017 (plus the 2026 HPV row), the IAP timetable is 2023, and the
  Philippine file is not a DOH document at all.
- **It is not medical advice** and does not decide whether a child should be vaccinated. It
  computes dates. Contraindications, catch-up judgement calls, a child who is unwell, a
  vaccine that is out of stock — none of that is in here.
- **The QR code proves nothing.** It is unsigned. Said again because it matters.
- **No reminders, notifications, SMS or calls.** The app never contacts anybody. A clinic
  that wants to call a parent reads the overdue list and calls them.
- **No cloud sync and no backup.** The register lives on one device. It cannot be opened on
  a second one, two people cannot keep it at the same time, and if the device is lost,
  wiped or reset the register goes with it.
- **No multi-vaccine visit grouping, no stock, no AEFI reporting, no coverage reporting,
  no national-register integration.** This app invents no identifier beyond its own
  internal ids and makes no claim about any national register.
- **Pregnant-women doses are not tracked.** Both source schedules include maternal
  TT/Td rows; this tool is for children and those rows were deliberately left out.
- **Yearly repeats are not generated.** The IAP timetable's influenza row says "repeated
  every year till 5 y of age"; the app tracks the two doses the table prints and shows that
  note rather than generating dates the document does not give.
- **English-only interface.**

MIT licensed.
