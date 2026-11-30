# Handoff — Labour Bus Attendance → Foreman Timesheet (Functional Summary)

Owner: M Jawad · 22 Nov 2026 · Detailed design: `PROPOSAL_bus_attendance_timesheet_flow.html` / `.pdf`

## Purpose
Labour travel by company bus between the accommodation and the site. The bus has a face device run by a
**separate bus attendance system (own database)**. The foreman should see his team's hours **prefilled
from the bus** before submitting the daily timesheet in the El Race app.

## Who does what
| Party | Role |
|---|---|
| Bus face device | Records each labour's face scan with time. Driver checks it daily. |
| Bus attendance system | Separate software and DB. Shares the data through an API. Uses the same labour IDs as Odoo. |
| Odoo | Reads bus data live (does **not** store it) and gives each foreman only his team's data. |
| Foreman (app) | Reviews his team, fixes rare gaps with the 1:1 camera, adds break / OT / leave, submits. |
| 1:1 timesheet camera | Already live. Used only when the bus has no record for a labour. |
| Support / IT | Only route when neither bus nor camera has the hours. |

## Flow
1. Labour scans on the bus → the scan is saved in the bus system.
2. Foreman opens the timesheet → the app shows his team with bus start, end and hours.
3. Per labour:
   - **Bus has start and end** → ready, hours prefilled (not editable).
   - **Start or end missing** → foreman captures only the missing part with the 1:1 camera.
   - **No record** → foreman marks absent / leave, or contacts support.
4. Foreman adds break, overtime, leave → submits (daily, within 5 days).

## Rules
- Hours come from the **bus first**, camera only for what is missing. **No manual hours.**
- Work starts when the labour gets off the bus at site and ends when he gets on leaving the site.
  Accommodation scans are travel only.
- Project = the Odoo project whose location contains the bus.
- Incomplete lines are not submitted (salary impact).
- Data is real time.

## Main cases
| Case | Result |
|---|---|
| Normal day (bus in and out) | Prefilled, submit |
| Came late by own car | Camera for "in" |
| Left by another vehicle / no scan out | Camera for "out" |
| Labour not recognised / not linked | Flag to IT, camera for the day |
| Absent / leave | Foreman marks it |
| Neither bus nor camera | Contact support, no manual entry |
| Bus device not working | Camera until fixed |

## What the bus API gives today
Per scan: **employee code, IN/OUT, date & time (UTC), record ID**. The API is working.

## Pending from the bus team
1. Filter by **foreman** (preferred) or by employee codes, and by **date**.
2. **Location** of each scan (or bus / site name), to find the project and skip accommodation scans.
3. Confirm the meaning of **IN / OUT** (off the bus at site / on the bus leaving site).

## Prerequisites before go-live
- Bus parks inside each project's radius; project locations reviewed in Odoo.
- Face enrolment checked for all active labour; device clocks synced.
- Pilot with a few foremen first, then go-live for all.
