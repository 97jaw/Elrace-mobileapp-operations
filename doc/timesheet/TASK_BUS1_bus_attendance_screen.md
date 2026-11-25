# TASK BUS1 — Foreman home: Bus Attendance, Print Timesheet (with documents), My Timesheets (with Edit)

Owner: M Jawad · 25 Nov 2026 · Functional summary: `HANDOFF_bus_attendance_timesheet.md`
Backend: Odoo 14, branch **elrace-addons**, module **elrace_backend_apis**. Mobile: feature branch `feat/bus-attendance` → main.
Commits: author `M Jawad <jawad@elrace.com>`.

## 0. Scope (this task only)
- New **"Bus Attendance"** button on the foreman home, **above "Print Timesheet"**.
- Screen shows the foreman's team for a date, using bus data:
  - labour **with** a bus record → **ticked**, card shows In / Out / hours, listed **at the top**;
  - labour **without** a bus record → **1:1 camera** button (existing capture flow).
- Foreman selects labours (checkbox). With **≥ 1 selected**, a **"Submit & Confirm (n)"** button appears →
  existing confirm sheet with **project picker** → submit to Odoo (real timesheet).
- **Timesheet documents** (currently on the home screen) move **inside the Print Timesheet screen**.
- New **"My Timesheets"** button, **last** on the home screen: foreman's submitted timesheets with date range +
  pagination, same cards, small **"Edit"** button (Odoo rule: editable within 5 days of creation).
- **Theme stays the same** (warm foreman home theme: `_FmHomeTheme`, `TimesheetModuleColors`, `TimesheetModuleLayout`). No new colours or fonts.
- **Not in scope now:** project / location on the cards, bus-location matching, server-side hour validation.

**Home screen after this task (top → bottom):** stat cards · Your Team · Labor Transfer · **Bus Attendance** · **Print Timesheet** · **My Timesheets**.

## 1. Bus API (source)
```
GET https://attendance.elrace.com/api-management/api/v1/attendance?foremanCode=<emp_id>&limit=100
Header: x-api-key: <key>
```
- `foremanCode` = the **login employee's file ID (`hr.employee.emp_id`)**, NOT the Odoo user id.
- Row: `employeeCode` (= labour `emp_id`), `punchType` IN|OUT, `timestamp` (UTC ISO), `recordId` (`att1_<hash>_IN|OUT`, same hash = same trip).
- Envelope: `data[]`, `hasMore`, `nextCursor`, `deletedIds[]`, `sourceFreshAt`.
- **Confirm with bus team before coding B1:** exact names of the date params (`from`/`to`? `date`?) and the cursor param (`cursor`?). Put them in constants, not inline.

## 2. Architecture
App ──JWT──▶ Odoo `POST /api/v2/timesheet/bus_attendance` ──x-api-key──▶ Bus API
- The API key lives **only** in Odoo (`ir.config_parameter`), never in the app, never logged.
- Odoo does **not** store bus data. It pages through the bus API, converts to per-labour rows and returns them.

---

## 3. Backend (Odoo) — B1 proxy endpoint

**Params** (`data/params.xml`, noupdate): `elrace.bus_att.enabled`=False, `elrace.bus_att.base_url`=`https://attendance.elrace.com/api-management/api/v1`, `elrace.bus_att.api_key`='' (set on server by hand), `elrace.bus_att.timeout_s`=15, `elrace.bus_att.max_pages`=20.

**Service** `services/bus_attendance_service.py`
- `fetch_foreman_day(foreman_code, date)`: call `/attendance?foremanCode=…&limit=100&<date params>`; follow `nextCursor` while `hasMore` (stop at `max_pages`); drop rows whose `recordId` is in `deletedIds`.
- Group by `employeeCode`; Dubai work date from `timestamp`; `bus_in` = earliest IN, `bus_out` = latest OUT after `bus_in`; `hours` = out − in (2 decimals).
- `status`: `complete` (in+out) · `missing_out` · `missing_in` · `none`.
- 401/403 → error code `BUS_AUTH` (log without key). Timeout → `BUS_TIMEOUT`.

**Endpoint** `POST /api/v2/timesheet/bus_attendance` in `controllers/timesheet_controller.py` (JWT via `_validate_mobile_request`)
- Params: `date` (YYYY-MM-DD, default today).
- `elrace.bus_att.enabled` off → `{status:"disabled"}`.
- `foreman_code` = login employee `emp_id`. Team = foreman `x_labor_ids` (same as `my_hr_scope`).
- Already submitted that date: reuse the logic of `/api/timesheet/check/by/date` → `submitted: true` per labour.
- Response:
```json
{"status":"success","data":{
  "date":"2026-11-25","source_fresh_at":"…",
  "labours":[{"employee_id":12,"emp_id":"3135","name":"…","image":"…",
              "status":"complete","bus_in":"2026-11-25 06:27:59","bus_out":"2026-11-25 17:25:19",
              "hours":10.95,"submitted":false,"record_ids":["att1_…_IN","att1_…_OUT"]}],
  "not_in_team":[{"emp_id":"9999","bus_in":"…","bus_out":"…"}]}}
```
  (times in Asia/Dubai, `"YYYY-MM-DD HH:MM:SS"` like other timesheet APIs)
- Add the route to `utils/middleware_map.py` like the other `/api/v2/timesheet/*` routes.
- Tests: mock the HTTP session — paging, deletedIds, missing in/out, auth error, disabled flag.

---

## 4. Mobile — audit result: what to reuse / refactor / not build

**Reuse as is**
| Need | Existing code |
|---|---|
| Card look ("recent timesheet" cards = real Odoo rows) | `ui/presentation/timesheet/widgets/tm_timesheet_entry_row.dart` (`TmTimesheetEntryRow`, `homeLight: true`) |
| Ticked-on-top ordering, capture button, submit counter button | pattern in `widgets/tm_team_members_sheet.dart` (`_filteredMembers`, `_CaptureButton`, `_SubmitCounterButton`) |
| 1:1 camera capture for one labour | `fm1_foreman_dashboard.dart` → `_captureForMember` (+ `_requireCaptureProject`, `_resolveCaptureTask`) |
| Confirm + project picker | `widgets/face_recognition/tm_timesheet_capture_confirm_sheet.dart` (`TmTimesheetCaptureConfirmSheet`, has `projects`, `initialProject`, `onProjectChanged`) |
| Submit + result dialog | `TimesheetApiClient.submitTimesheet(TimesheetSubmitRequest)` + `TmTimesheetSubmitDialog.run` |
| Team list | `timesheetForemanLaborsProvider` / `timesheetHrScopeProvider` |
| Login file ID | `timesheetLoginProfileProvider` → `fileId` |
| Home button style | `_PrintTimesheetButton` in `fm1_foreman_dashboard.dart` |

**Refactor first (R1, no behaviour change)** — the capture/submit logic is private inside the 1,309-line
`fm1_foreman_dashboard.dart`. Move `_requireCaptureProject`, `_resolveCaptureTask`, `_captureForMember`
and `_submitCaptures` into `ui/presentation/timesheet/foreman/fm_capture_actions.dart` (a small class
that takes `WidgetRef` + `BuildContext`). Dashboard calls it exactly as before. The Bus screen uses the
same class. **Do not copy-paste these methods.**

**Small extensions (backwards compatible)**
- `TmTimesheetEntryRow`: optional `leading` (checkbox) and `trailing` (tick / camera / "Submitted" chip) widgets, optional `startLabel` (In time). Default = current look.
- `_PrintTimesheetButton` → make it generic `_HomeActionButton(label, icon, onPressed)`; use for both buttons.

**Do not build:** a new card widget, a new camera flow, a new project picker, a new submit API.
**Delete:** nothing in this task.

---

## 5. Mobile tasks

**M1 · Data layer**
- Catalog: `busAttendance = '/v2/timesheet/bus_attendance'`.
- Model `core/timesheet/models/bus_attendance_row.dart` (fields from §3 response; `isComplete`, `isSubmitted`).
- `TimesheetApiClient.fetchBusAttendance(DateTime date)` → `BusAttendanceDay`; receive timeout 45 s for this call; surface server `message` on error (`BUS_AUTH`, `BUS_TIMEOUT`, `disabled`).
- Provider `busAttendanceDayProvider(date)` (autoDispose family).

**M2 · Home button**
- In `fm1_foreman_dashboard.dart`, add **"Bus Attendance"** (`_HomeActionButton`, bus icon) **above** "Print Timesheet".
- Show only when the server flag is on (`/api/v2/timesheet/bus_attendance` returns `disabled` → hide; or read a flag from `/api/app/config` if added).
- New route `TimesheetRouteNames.foremanBusAttendance` → `fm_bus_attendance_screen.dart`.

**M3 · Bus Attendance screen** `ui/presentation/timesheet/foreman/fm_bus_attendance_screen.dart`
- Header: date chip (default today, picker limited to last 5 days), counts **Bus ✓ x · Missing y · Submitted z**, refresh, "Bus data as of HH:MM" (`source_fresh_at`).
- Search field (name / file ID) — reuse `TmSearchField`.
- List order: **complete (ticked)** → **missing in/out** → **no record** → **already submitted** (greyed, not selectable).
- Card = `TmTimesheetEntryRow` with: employee, date, **In**, **Out**, hours; leading checkbox; trailing:
  - complete → green tick;
  - missing in / out / none → **camera button** → `FmCaptureActions.captureForMember(...)`. A successful capture moves the labour into the ticked group (same as the team sheet).
  - submitted → "Submitted" chip, no checkbox.
- **No project / location on the cards.**
- "Select all ready" shortcut.
- Pull-to-refresh.

**M4 · Submit & Confirm**
- Floating **"Submit & Confirm (n)"** (reuse `_SubmitCounterButton` look) visible when **n ≥ 1**.
- Opens `TmTimesheetCaptureConfirmSheet` with the active projects (`timesheetProjectBucketsProvider` → `inProgress`), **project picker enabled**.
- Times: bus labours use **their own bus In/Out** (read-only in the sheet). See gap G1 for how to send them.
- After success: invalidate `busAttendanceDayProvider(date)`; submitted labours show "Submitted".
- Respect `TimesheetActingGuard.blockWrite` (PM acting as foreman = read-only), same as today.

**M5 · Errors & empty states**
- Flag off → button hidden. `BUS_AUTH` / timeout → message + retry. No team → "No labours in your team". No bus data → all labours show the camera button.

---

## 6. Gaps / decisions needed (answer before M4)
| # | Gap | Proposal |
|---|---|---|
| G1 | Current submit sends **one start/end for all labours**; bus times differ per labour. | MVP: app submits **one request per labour** (loop with progress, stop + report on first failure). Later: backend accepts per-employee times in one call. |
| G2 | Camera-captured labours have no bus times. | Use the confirm sheet start/end (today's behaviour) **or** require camera for both in and out. Decide which. |
| G3 | Break hours: bus gives gross time. | Keep the confirm sheet break field (default 1 h). |
| G4 | Labour can have several IN/OUT a day (accommodation + site) and there is no location yet. | Earliest IN / latest OUT of the day for now. |
| G5 | Bus punches for people **not in the foreman's team** (`not_in_team`). | Show a collapsed "Not in your team (n)" section, view-only. |
| G6 | Duplicate submit for the same labour/date. | Backend `submitted` flag + server-side duplicate check already in submit. |
| G7 | Shadow pilot foremen. | Submit goes to the shadow table as today (header `X-Elrace-Ts-Mode`). No extra work. |

## 7. Acceptance
1. Button appears above Print Timesheet only when the flag is on.
2. Labours with bus IN+OUT show ticked at the top with In/Out/hours; others show the camera button.
3. Camera capture success → labour moves to the ticked group.
4. Submit button appears at 1 selection; confirm sheet lets the foreman choose the project; submit creates real Odoo timesheet lines with the bus times.
5. Already-submitted labours are greyed and not selectable.
6. Date change and pull-to-refresh reload; pagination returns all rows for the date (test with a foreman with > 100 punches).
7. API key never present in the app bundle or logs.
8. `flutter analyze` clean for changed files; dashboard behaviour unchanged after R1.
9. Home no longer shows Timesheet documents; they appear inside Print Timesheet (same flag, same widget).
10. "My Timesheets" is the last home button; date range + pagination work; cards look like the old Recent timesheets.
11. Edit shows only within 5 days; saving updates the same Odoo line (no duplicate); server lock messages are shown as-is.
12. Look and feel identical to the current foreman home theme.

## 8. Print Timesheet — move documents inside (D1)
- Today `fm1_foreman_dashboard.dart` shows `TmTimesheetDocumentsSection` on the home screen (when
  `timesheetApprovalEnabledProvider` is true). **Remove it from home** and show it in the Print Timesheet
  screen (`fm_timesheet_records_screen.dart`, route `foremanTimesheetRecords`) as a section **below** the
  employee picker / PDF area, same widget, same "latest 5 + Show all" behaviour, same flag.
- Home: the freed space just collapses (`Spacer`), nothing else changes.

## 9. My Timesheets (D2)
- **Reuse** `fm_timesheet_submitted_list_screen.dart` (`FmTimesheetSubmittedListScreen`). It already has a date
  range, `TmTimesheetEntryRow` cards and `TmPaginatedListView`, but **no route points to it today** (orphan).
- Add route `TimesheetRouteNames.foremanMyTimesheets` → this screen; title **"My Timesheets"**.
- Home: **"My Timesheets"** button (same `_HomeActionButton`), **last** item.
- Cards: same `TmTimesheetEntryRow` (`homeLight: true`) — the same cards as the old "Recent timesheets"
  (removed in commit `57cf24fb`, which used exactly this widget).
- Date range: default last 7 days, picker; pagination: keep `TmPaginatedListView` (page 20); pull-to-refresh.
- **Edit button** (small, on the card via the new `trailing` slot):
  - shown only when `create_date` is within **5 days** (if the row has no `create_date`, use `date`); the
    server is the final judge (`/api/v2/timesheet/submit` with `id` → returns "Update window expired…" /
    month-lock message → show it).
  - Tap → bottom sheet with start time, end time, break (reuse the time/break widgets of
    `TmTimesheetCaptureConfirmSheet`; no project change, no employee change).
  - Save → `submitTimesheet` with the **existing row `id`** (backend `id=<int>` = update). Add optional
    `id` to `TimesheetSubmitRequest` and send it in `toJsonRpcParams` only when set.
  - Success → reload the list.
- Check: the row map from `fetchProjectTimesheetRowsForRange` must include `id` and `create_date`; if
  `create_date` is missing, add it to the backend list response (`/api/v2/project/timesheets/list`).

## 10. Order of work
R1 refactor → B1 backend → M1 → M2 → M3 → M4 → M5 → D1 → D2. One commit each.
