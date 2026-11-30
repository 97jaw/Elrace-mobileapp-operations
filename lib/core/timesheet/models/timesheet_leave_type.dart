/// Leave types sent as `leave_type_id` on timesheet submit. Same ids as the
/// HR task sheet (`add_task_sheet.dart`).
class TimesheetLeaveType {
  const TimesheetLeaveType(this.id, this.label);

  final int id;
  final String label;

  static const List<TimesheetLeaveType> all = [
    TimesheetLeaveType(12, 'Pilgrimage/Umrah Leave'),
    TimesheetLeaveType(13, 'Bereavement Leave'),
    TimesheetLeaveType(14, 'Education Leave'),
    TimesheetLeaveType(15, 'Absent'),
  ];
}
