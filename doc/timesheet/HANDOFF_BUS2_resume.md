# HANDOFF BUS2 — Bus Attendance + Foreman Timesheet: state as of 30 Nov 2026 (resume here)

Owner: M Jawad. Read first: `HANDOFF_bus_attendance_timesheet.md` (functional), `TASK_BUS1_bus_attendance_screen.md` (original plan).
This file is the **current truth**. Where it differs from TASK_BUS1, this file wins.

Repos / branches
- Mobile: `Elrace-mobileapp-operations`, branch **`feat/bus-attendance`** (from main, 0 behind). Later commits add the 30 Nov plan below (docs, `truncated`, `submit_enabled`, 7-day range, D5).
  **Not pushed, not merged.** main is still the live app (1.0.38+106).
- Backend: `odoo14-clients`, branch **`elrace-addons`** (LIVE). Bus commits up to `cc3e8b79f` are pushed and deployed.
  Three newer commits (`truncated`, `submit_enabled`, empty `foremanCode` test) are **local, not pushed, not deployed**.
- Commits: author `M Jawad <jawad@elrace.com>`, no Co-authored-by trailer. Backend work only on elrace-addons (no new branch).
- Other parked branch: `feat/notification-tap-switch` (tap-open switch, NOT for this release). Do not merge it here.

---

## 1. What the feature does (agreed rules)
- Foreman sees his team's **bus attendance** (from a separate bus system) and submits **real Odoo timesheets** from it.
- Hours come from the bus first; the 1:1 face camera only fills what the bus does not have. **No manual hours** for bus labours.
- Incomplete lines (no In+Out) are not submitted.
- Bus data is **never stored in Odoo**: Odoo calls the bus API live and returns filtered data to the app.
- The API key lives only in Odoo `ir.config_parameter`, never in the app, never in logs.

## 2. Bus API (external) — tested facts
```
GET https://attendance.elrace.com/api-management/api/v1/attendance
Header: x-api-key: <key>
First page : ?foremanCode=<login emp_id>&foremanMode=current-roster&from=<ISO UTC>&to=<ISO UTC>&limit=100
Next pages : ?cursor=<nextCursor>&limit=100        (ONLY cursor+limit — sending foremanCode/from/to with cursor = error)
```
- `foremanCode` = login employee **`hr.employee.emp_id`** (file ID), not the Odoo user id.
- `foremanMode=current-roster` = current foreman team applied to old punches (gives history). Default mode only links punches from the day the foreman was linked (foreman 2264: only 25 Nov). With current-roster: 2264 → 17,237 rows, 89 days, 286 employees, 173 pages.
- No `date` param (unknown params → `"Unknown or duplicate attendance query"`).
- Row fields today: `employeeCode` (= labour emp_id), `punchType` IN|OUT, `timestamp` (UTC), `recordId` (`att1_<hash>_IN|OUT`, same hash = same trip).
- Envelope: `data`, `deletedIds`, `hasMore`, `nextCursor`, `checkpoint`, `sourceFreshAt`.
- Dubai work date D → `from=(D-1)T20:00:00Z`, `to=DT19:59:59Z`.
- Known data gaps: 21 Nov (30 rows) and 24 Nov (3 rows) look incomplete — bus team is checking coverage.

**Pending from bus team (blocking go-live of submit):** IN/OUT today does not say *where*. The accommodation boarding IN can become the "first IN", so hours can be too high. Bus team agreed to **Option A (daily summary per employee: siteIn, siteOut, hours, site/bus/GPS)** after verifying their source data. Until then: testing only, no production submit from bus data.

## 3. Backend (Odoo, `elrace_backend_apis`) — DONE and deployed
| Commit | What |
|---|---|
| `a8c25411c` | `services/bus_attendance_service.py` + tests + `POST /api/v2/timesheet/bus_attendance` + params |
| `d595f8bb8` | `create_date` added to `/api/v2/project/timesheets/list` (inside try/except, safe for live app) |
| `6331a9d87` | Bus enabled flag **ignored** (endpoint always on) — see open decision D1 |
| `65b3a6ed9` | `date_from` / `date_to` range (max 31 days), one row per labour per Dubai date |
| `8c74795a1` | Capture location switch: param `elrace.timesheet_capture_location_required` + `hr.employee.x_ts_skip_location_check` (Mobile Employee Config only); key `capture_location_required` in `submit_policy` + bus response |
| `ba880c789` | Missing = team member, no punch that day, not submitted, **and the bus ran that day** for this foreman |
| `6d1bfd1c8` | Names / ids / image for `not_in_team` punches (by emp_id); unknown → `unknown: true` |
| `47cc5356c` | Reverted the extra `/api/v2/timesheet/my_submitted` endpoint (not needed) |
| `cc3e8b79f` | `foremanMode` sent on the first page (param `elrace.bus_att.foreman_mode`, default `current-roster`) |
| `41f57a323`, `a34dbfc37` | Fixed approve/reject error "'tier.review' object has no attribute 'res_model'" (elrace_base) |

Endpoint `POST /api/v2/timesheet/bus_attendance` (JWT)
- Params: `date` or `date_from` + `date_to`, optional `as_employee_id` (acting).
- Response `data`: `date_from`, `date_to`, `source_fresh_at`, `capture_location_required`,
  `labours[]` = {employee_id, emp_id, name, image, date, status (complete|missing_out|missing_in|none), bus_in, bus_out (Dubai "YYYY-MM-DD HH:MM:SS"), hours, submitted, record_ids},
  `not_in_team[]` (same fields + unknown flag).
- Errors: `BUS_AUTH` (bad/empty key), `BUS_TIMEOUT`, `BUS_ERROR`.

System parameters (Settings → Technical → System Parameters; UI clears cache)
| Key | Default | Note |
|---|---|---|
| `elrace.bus_att.api_key` | '' | **Required.** Rotate before go-live (old keys were shared in chat). |
| `elrace.bus_att.foreman_mode` | current-roster | Keep `current-roster`. `historical` (and no mode) returned 0 rows for 1-25 Nov on foreman 2264 in the 30 Nov probe. Reassignments move history to the foreman a labour is assigned to now. |
| `elrace.bus_att.max_pages` | 20 | **Set to 100 on the server (config only).** One month for foreman 2264 is 62 pages (6,116 rows, ~38 s). The app asks for at most 7 days (~14 pages). |
| `elrace.bus_att.timeout_s` | 15 | |
| `elrace.bus_att.base_url` | attendance.elrace.com/api-management/api/v1 | |
| `elrace.bus_att.enabled` | False | currently ignored by code (D1 deferred, no `check_only`) |
| `elrace.bus_att.submit_enabled` | True | noupdate. Returned as `submit_enabled`. **On by default for everyone (30 Nov decision).** Set False to make the app view-only. A missing or blank value counts as True. |
| `elrace.timesheet_capture_location_required` | True | False = nobody needs the site gate |
Employee switch: `x_ts_skip_location_check` (Mobile Employee Config). Column on `hr_employee` must be pre-created with
`SET lock_timeout='3s'; ALTER TABLE hr_employee ADD COLUMN IF NOT EXISTS x_ts_skip_location_check boolean;` before `-u emp_mobile_conf`.

## 4. Mobile (`feat/bus-attendance`) — DONE, not pushed
Foreman home (fm1_foreman_dashboard.dart)
- Order: stat row (Active Sites | site location) · Labor Transfer · **[Bus Attendance | My Timesheets]** boxes in one row (green / grey-blue gradients) · **Print Timesheet** button last.
- "Your Team" box hidden (`_showYourTeam = false`, code kept). Bottom bar: chat FAB replaced by **people icon → Your Team sheet**; "Report" item replaced by **PDF → TmTimesheetDocumentsListScreen** (only when `timesheetApprovalEnabledProvider`).
- Timesheet documents removed from home and from Print Timesheet (now only via PDF tab).
Shared capture/submit: `fm_capture_actions.dart` (`FmCaptureActions`) — used by home + bus screen. Respects `capture_location_required` (false → project picker instead of site gate).
Bus Attendance screen (`fm_bus_attendance_screen.dart`)
- Date row: From | To | reload icon (no separate header). Search above tabs. TabBar (underline, swipe): **Bus / Missing / Submitted** with counts; client paging 20/page (TmPaginatedListView).
- Cards = `TmTimesheetEntryRow` (name, file ID, In/Out, hours). Complete = tick; in-only = "waiting Out"; missing = camera; submitted = grey chip. Not-in-team rows in Bus tab with chip.
- Selection: only ready rows (complete or camera-captured), within 5 days. "Select all ready". Floating "Submit & Confirm (n)" at ≥1.
- Submit (G1/G2 decided): confirm sheet → project + break once; **one submit request per labour**; bus labours use their own In/Out (read-only); camera labours use the sheet start/end; "Submitting i/n"; stop on first failure with name + server message.
My Timesheets (`fm_timesheet_submitted_list_screen.dart`)
- Existing `/api/v2/project/timesheets/list` per project (inProgress + completed), deduped, date desc, paging 20, From/To no limit.
- Reads **REAL** timesheets: transport `forceReal` drops the `X-Elrace-Ts-Mode` shadow header for this list and for Edit.
- Edit only within 5 days of `create_date`; Save = submit with the line `id` (+ forceReal). Server messages shown as-is.
Print Timesheet: always prints REAL timesheets (shadow branch removed on the backend).

## 5. Open decisions / known gaps
| # | Item | Status / proposal |
|---|---|---|
| D1 | Bus endpoint flag removed (always on) | **Deferred.** The home Bus box stays always visible. `submit_enabled` (below) controls submit instead. |
| D2 | Site arrival / site departure from the bus team (Option A) | **Pending, but no longer blocks submit (owner decision 30 Nov: submit on by default).** Risk: until it arrives, bus In/Out can include accommodation punches, so hours can be too high. Needed per labour per day: time arrived at site and time left site only (no accommodation punches, no site name). Then hours = OUT - IN. Kill switch: `submit_enabled` = False. |
| D3 | Camera labours get confirm-sheet times (manual-ish) | Accepted for now (same as today's capture). Revisit if "camera in + camera out" is required. |
| D4 | Bus data gaps (21, 24 Nov) | Bus team verifying. |
| D5 | Friendly iOS/Android location errors (kCLErrorDomain error 1 = permission denied) on check-in map | **Done** on the branch (check-in controller only, `LocationRepo` unchanged): plain messages + "Open Settings", retry on resume. Device test still needed. |
| D6 | API key rotation | Before go-live. |
| D7 | User manual for mobile attendance | Separate ticket (TASK_Mobile_Attendance_User_Manual.pdf). |

### 5a. Behaviour added 30 Nov (on the branch)
- **Range:** Bus Attendance date range is at most 7 days (default today). While loading it shows "Loading bus data…".
- **`truncated`** (backend, true when `max_pages` was hit): the app shows a warning banner and **submit is off for that range**.
- **`submit_enabled`** (backend param, **default True**): when an explicit false the screen is **view-only**: no checkboxes, no "Select all ready", no "Submit & Confirm", banner "Viewing only — submit opens after site arrival data". Cards, tabs and the camera stay. A server without the field counts as true (same as before this switch existed).
- **Missing tab:** unchanged. A team member with no bus record keeps the camera button (this replaces the older "mark absent" idea).
- **Camera labours** still use the confirm-sheet times (D3).
- Bus API facts from the 30 Nov probe (foreman 2264): page size max 100 (101 returns 400); `from`/`to` as UTC `Z` equals `+04:00`; naive or date-only values return 400; a request without `foremanCode` returns 200 with data (our endpoint blocks an empty file ID before any call); `sourceFreshAt` was ~25 min behind.
- Known data gaps: 21, 23 (almost only IN) and 24 Nov. About half of employee-days have only an IN. Open questions to the bus team: the 5,115 vs 5,207 count for 1-25 Nov, overnight OUT dates, data delay, and the site arrival/departure date.

### 5b. Ready-to-submit list (30 Nov)
- Tabs: **Bus · Missing · Submitted** (counts in the labels). There is no To Submit tab and no checkboxes.
- Bus card: small green **To Submit** button (complete In+Out, within 5 days, `submit_enabled` on) moves the labour to the ready list. **Move all ready to Submit** (Bus tab only) moves all ready ones. A successful 1:1 camera capture on Missing goes to the ready list by itself.
- The ready list is the **"Ready to submit (n)"** section at the top of the **Submitted** tab, above the submitted records. Each card has **Remove** (back to Bus / Missing), a "Camera" chip for camera rows and an "Updated" chip when the bus changed In/Out after staging.
- **Submit & Confirm (n)** is at the bottom of every tab while n > 0. It opens the Bus **submit summary sheet** (`FmBusSubmitSheet`; the home capture flow keeps `TmTimesheetCaptureConfirmSheet`): date, project (in-progress, located, required), one card per labour with photo, name, File ID, Bus/Camera chip, In–Out (bus read-only; camera editable, default capture time + 9 h), break stepper (default 1 h, 0–3 h, 0.5 steps), hours = (Out − In) − Break (red if ≤ 0, blocks submit), and **Add leave** (same list as the HR task sheet; leave sends no hours). Footer: total hours + **Final Submit (n)**. One request per labour with its own times, `break_time`, `unit_amount` and `leave_type_id`; stop on first failure. A labour leaves the ready list only after its own submit succeeds, then shows in the submitted records.
- Backend today accepts only `leave_type_id` 15 (Absent); 12/13/14 return "Sick Leave selection not available".
- **Saved on the phone** per foreman (`BusToSubmitStore`, key `tm_bus_to_submit_v1_<foremanId>`), with no 1-hour expiry: kept until submitted, removed, or older than the 5-day window. Camera rows keep their capture (lat/lon, face audit, captured_at). On load the list is re-applied to fresh bus data: submitted on the server is dropped; changed In/Out takes the server values and shows "Updated".
- **Submit gate:** backend `shadow_mode` (same `_ts_shadow_mode()` rule as the timesheet shadow pilot). Not in the pilot: the list shows normally, the button is off with "Submit available for pilot foremen only". `truncated` and `submit_enabled=false` also turn it off.
- Why a Bus card may have no "To Submit" button: no Out punch yet (about half of employee-days only have an IN), older than 5 days, or the range is view-only.

## 6. Release checklist (when D2 is settled)
1. Rebase `feat/bus-attendance` on latest main; resolve conflicts; `flutter analyze` (changed files clean).
2. Device test (iPhone + Android): home layout, Your Team via people icon, PDF list, Bus tabs/paging/range, camera on Missing (incl. spoof test: photo/video/another screen), submit loop creates one Odoo line per labour with bus times, Submitted greyed, My Timesheets real data + Edit within 5 days, Print Timesheet real PDF, pilot foreman unaffected.
3. Bump version (e.g. 1.0.39+107), merge to main, build release (no `SHOW_UAEPASS_BUTTON=false`).
4. Backend params set (key rotated). Pilot with 2–3 foremen, then all.
