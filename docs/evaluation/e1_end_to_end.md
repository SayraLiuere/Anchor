# E1: End-to-end test on the phone

A full run of every work item on the researcher's own phone with the build
from branch `e1-end-to-end` (all of A1–E2 plus the dashboard). Fill in the
**Result** column (✓ / ✗ + a note) as you go; failed rows become fixes before
the thesis numbers are final. Use real data only: never seed demo data on
the phone (D1's demo check is done on the emulator).

Package: `my.upm.fyp.psu_second_brain` · Date: ____ · Phone / Android: ____ ·
App version (Settings → share export, `app_version`): ____

## 0. Back up, then update (never uninstall)

USB debugging on, phone plugged in, `adb devices` shows it. In PowerShell,
`>` would corrupt the binary file, so the backup runs through `cmd`:

```powershell
cmd /c "adb exec-out run-as my.upm.fyp.psu_second_brain tar c . > anchor_backup.tar"
```
```powershell
tar tf anchor_backup.tar | Select-String second_brain.json
```

The second command must list `./app_flutter/second_brain.json`. Keep the
file somewhere safe (not in the repo). Then update in place:

```powershell
adb install -r mira-debug.apk
```

If anything goes wrong, restore with:

```powershell
adb push anchor_backup.tar /data/local/tmp/anchor_backup.tar
```
```powershell
adb shell run-as my.upm.fyp.psu_second_brain tar xf /data/local/tmp/anchor_backup.tar
```

| # | Check | Expected | Result |
|---|---|---|---|
| 0.1 | Before updating: Settings → "N entries stored", Insights days | Write the numbers down: ____ logs, ____ days | |
| 0.2 | After `install -r`, open the app | Same numbers; nothing lost; no onboarding again | |

## 1. Foundations (A)

| # | Spec | Steps | Expected | Result |
|---|---|---|---|---|
| A1 | Random Forest | Home with Usage access on; then turn access off (Android settings) and back | "Random Forest" when on, "Heuristic" when off | |
| A2 | Snapshots | Export (Settings → Share my data) and open it | `daily` has a row for every complete day since install, each with `hours` in `hourly` | |
| A3 | Time zones | Same export | Every timestamp ends in `+08:00` (or your offset) | |
| A4 | Accuracy | Compare yesterday's total with Digital Wellbeing | Within 10% (note both numbers) | |
| A5 | Audio | Play Spotify/YouTube Music for 10 min, refresh | Shows under Audio, not Video; risk unchanged | |
| Fix | Limit label | Home → Screen time today, with a limit passed (e.g. social) | `1h 27m / 1h` on one line, no wrapping | |

## 2. AI companion (B)

| # | Spec | Steps | Expected | Result |
|---|---|---|---|---|
| B1 | Proxy | Settings → AI = Anchor's service → Test connection; chat once | "Connected ✓"; Mira replies with no key set | |
| B1 | Offline | Airplane mode, send a message | Built-in reply, no crash | |
| B2 | Context | Ask "How was my screen time yesterday?" | Reply quotes a real number; no app names you didn't type | |
| B3 | Weekly summary | Insights → weekly report | Report generates; offline it falls back to the template | |
| B4 | Memory | Tell Mira something that helps, confirm the fact; ask later | Fact appears in "What Mira remembers" and shapes a later reply; deleting it stops that | |

## 3. Schedule and context (C)

| # | Spec | Steps | Expected | Result |
|---|---|---|---|---|
| C1 | Blocks | Add a class block covering now; log an episode | Log shows block `class` in Memory | |
| C2 | Baseline | Insights | Baseline card visible only after 7+ days of data | |
| C3 | Notes | Tell Mira "I'm on my period and want a gentle evening" | Two chips (health stays private); limit warnings paused tonight | |

## 4. Nudges (D)

| # | Spec | Steps | Expected | Result |
|---|---|---|---|---|
| D1 | Heads-up | Emulator with demo data (not the phone) | Heads-up ~10–25 min before a flagged hour | |
| D2 | Calendar nudge | During a class block, scroll a social app 10+ min; answer from the lock screen | Silent nudge; each button works without opening the app | |
| D3 | One-tap answers | Pass a limit (or a long session) with the app in front; tap "I'll stop here" | No app opens; later, Memory shows "Resisted urge · from a nudge" | |
| D3 | Follow-up | 30+ min after the tap, open the app; export | That nudge has `left_within_10min` and `minutes_next_30` | |
| D4 | If-then plans | Settings → If-then plans → "If bored, then …"; log boredom | Mira brings the plan up in her own words; plan shows "Brought up 1×" | |
| D5 | Evening review | After your last block (not before 18:00), with a 15+ min session today | "How did today go?" → list → tap worst → suggestion or plain question → Saved | |
| D5 | Agreement | Settings → Evening review subtitle; export `trigger_labels` | Rates shown; labels have `suggested`, `suggestion_shown`, `answer` | |

## 5. Data, cloud and dashboard (E2, DB1)

| # | Spec | Steps | Expected | Result |
|---|---|---|---|---|
| E2 | Export v2 | Settings → Share my data → open the file | `schema_version: 2`, `daily`, `hourly`, `logs`, `nudges`, `trigger_labels`; no name, chat or key | |
| DB1 | Sync | Settings → Cloud sync → Sync now | "Synced" with no error (rules published first) | |
| DB1 | Privacy | Firestore console, one log and one trigger label | No `context_note`, `app_label`, `app_package`, `draft_id`, `session_id` | |
| Dash | Dashboard | `admin/` → sign in → your code | Numbers match the phone (logs, days, plans, review rates) | |

## 6. Wrap-up

| # | Check | Expected | Result |
|---|---|---|---|
| 6.1 | Restart the phone, open the app | All data still there; nudges still arrive (WorkManager survived) | |
| 6.2 | Final export saved for the thesis | File kept with the thesis data | |

Failures and notes:

- 
