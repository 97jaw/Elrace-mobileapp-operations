/// Catalog of **existing** Odoo timesheet APIs (task sheet module) vs **new**
/// Module 6 endpoints. FM site attendance **writes** via submit only.
///
/// See `doc/Module_6_FM_API_Mapping.md` for screen-by-screen mapping.
abstract final class TimesheetOdooApiCatalog {
  // --- Existing production endpoints (reuse in FM) ---

  /// **Attendance write** — same as HR task sheet "Submit timesheet".
  /// JWT-protected v2; the public v1 stays live for the old app.
  static const String submitTimesheet = '/v2/timesheet/submit';

  /// Foreman / user task list. v2 resolves the user from the JWT.
  static const String tasksList = '/v2/tasks/list';

  /// Projects list (used by `get_projects`, swipe button, horizontal slider).
  static const String getProjects = '/get_projects';

  /// Site Management — role + status filtered on server (supervisor_ids / staff lines).
  static const String siteProjects = '/timesheet/site_projects';

  /// Resolved x_labor_ids / x_foreman_ids from login hr.employee.
  static const String myHrScope = '/timesheet/my_hr_scope';

  /// Project staff_list + supervisors for chat pickers.
  static const String projectStaff = '/timesheet/project_staff';

  /// Submit geofence gate — `{project_threshold_m}` from `project.threshold`.
  static const String submitPolicy = '/timesheet/submit_policy';

  /// Per-foreman submission summary for a project (Site Management monitor).
  /// Returns `[{employee_id, name, file_id, image, total_hours, last_submit_date}]`.
  static const String projectForemenSummary =
      '/timesheet/project_foremen_summary';

  /// Pandora timesheet PDF (``timesheet.wizard`` → ``print_timesheet``).
  static const String printReport = '/timesheet/print_report';

  /// All site labors (+ drivers) for report picker — same pool as `/employee/list`.
  static const String timesheetLaborList = '/timesheet/labor_list';

  // --- Labor transfer (LT2 / LT3) ---
  static const String laborTransferLabors = '/labor_transfer/labors';
  static const String laborTransferForemen = '/labor_transfer/foremen';
  static const String laborTransferCreate = '/labor_transfer/create';
  static const String laborTransferList = '/labor_transfer/list';
  static const String laborTransferCounts = '/labor_transfer/counts';
  static const String laborTransferDetail = '/labor_transfer/detail';
  static const String laborTransferApprove = '/labor_transfer/approve';
  static const String laborTransferReject = '/labor_transfer/reject';
  static const String laborTransferCancel = '/labor_transfer/cancel';

  /// Timesheet rows for a task on a date (used by `EmptyShiftPage`).
  static const String taskTimesheetsList = '/v2/task/timesheets/list';

  /// Foreman bus punches for one Dubai work date. Flag off → `{status: disabled}`.
  static const String busAttendance = '/v2/timesheet/bus_attendance';

  /// Foreman's team timesheets on any project. Not in [legacyFallback]:
  /// there is no v1 route to fall back to.
  static const String mySubmittedTimesheets = '/v2/timesheet/my_submitted';

  /// Timesheet rows for a project in a date range (Recent / Show all).
  /// Queries analytic lines by ``project_id`` — does not depend on tasks/list.
  static const String projectTimesheetsList = '/v2/project/timesheets/list';

  /// Aggregated counts per day for a task (used by `TaskDetailsPage`).
  static const String countTimesheetsByDays = '/v2/count/timesheets/by/days';

  /// Geofence check (used by swipe / location flows).
  static const String validateUserLocation = '/validate_user_location';

  /// Employee roster for timesheet picker (via `TeamMembersApiService`).
  static const String employeeList = '/v2/employee/list';
  static const String employeeListX = '/employee/listx';

  /// Public v1 route for each v2 path, used only when the server answers
  /// 404 because the v2 route is not deployed yet.
  static const Map<String, String> legacyFallback = {
    submitTimesheet: '/timesheet/submit',
    tasksList: '/tasks/list',
    taskTimesheetsList: '/task/timesheets/list',
    projectTimesheetsList: '/project/timesheets/list',
    countTimesheetsByDays: '/count/timesheets/by/days',
    employeeList: '/employee/list',
  };

  // --- New Module 6 endpoints (SRD §14.1 — implement on Odoo) ---

  static const String projects = '/timesheet/projects';
  static const String projectDetail = '/timesheet/projects'; // + /{id}
  static const String projectTasks = '/timesheet/projects'; // + /{id}/tasks
  static const String taskDetail = '/timesheet/tasks'; // + /{id}
  static const String attendanceList = '/timesheet/attendance';
  static const String attendanceWrite = '/timesheet/attendance';
  static const String workersCreate = '/timesheet/workers';
  static const String reportsSubmit = '/timesheet/reports';
}

/// JSON-RPC `params` for `POST /api/timesheet/submit`.
/// FM maps capture UI → these keys; HR task sheet uses the same shape.
abstract final class TimesheetSubmitParams {
  static const String id = 'id';
  static const String projectId = 'project_id';
  static const String taskId = 'task_id';
  static const String name = 'name';
  static const String breakTime = 'break_time';
  static const String leaveTypeId = 'leave_type_id';
  static const String employeeIds = 'employee_ids';
  static const String date = 'date';
  static const String dateTime = 'date_time';
  static const String dateTimeEnd = 'date_time_end';
  static const String coords = 'coords';

  /// Optional, v2 only: `{employeeId: {verified, score, lead, ...}}`.
  static const String faceVerification = 'face_verification';
}

/// FM screen / state → submit param source.
abstract final class TimesheetFmSubmitFieldSource {
  static const String projectId =
      'TimesheetCaptureArgs.projectId (FM2/FM3 nav)';
  static const String taskId = 'TimesheetCaptureArgs.taskId';
  static const String name = 'Matched worker name or targetWorkerName';
  static const String breakTime =
      'Default 0 (no FM UI; HR task sheet has picker)';
  static const String leaveTypeId =
      'Default false (no FM UI; HR has leave types)';
  static const String employeeIds =
      'Worker.odooEmployeeId from task roster / match';
  static const String date = 'Capture date (local today unless backdated)';
  static const String dateTime =
      'checkIn: capture time; checkOut: capture time − 8h (shift window)';
  static const String dateTimeEnd = 'Capture time (check-in and check-out end)';
}
