import 'package:el_race/core/timesheet/models/bus_staged_entry.dart';
import 'package:el_race/core/timesheet/models/project.dart';
import 'package:el_race/core/timesheet/models/timesheet_leave_type.dart';
import 'package:el_race/core/timesheet/models/timesheet_submit_request.dart';
import 'package:el_race/ui/presentation/timesheet/foreman/fm_bus_submit_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Project _project({double lat = 25.2, double lon = 55.3}) => Project(
      id: '10',
      name: 'Marina Tower',
      code: 'P-10',
      woRefNo: '',
      client: '',
      start: null,
      end: null,
      status: 'in_progress',
      address: '',
      heroImageUrl: '',
      clientImageUrl: '',
      progressPct: 0,
      budgetMin: 0,
      budgetMax: 0,
      geofenceLat: lat,
      geofenceLon: lon,
      geofenceRadiusM: 200,
      pmId: '',
      foremanIds: const [],
      chatRoomId: '',
    );

BusStagedEntry _entry(int id, String name, {bool camera = false}) =>
    BusStagedEntry(
      employeeId: id,
      date: '2026-11-30',
      source: camera ? BusStagedSource.camera : BusStagedSource.bus,
      empId: 'E$id',
      name: name,
      busIn: camera ? null : '2026-11-30 06:50:00',
      busOut: camera ? null : '2026-11-30 17:25:00',
    );

List<FmBusSubmitLine> _lines() => [
      FmBusSubmitLine(
        entry: _entry(1, 'Ali Khan'),
        start: DateTime(2026, 11, 30, 6, 50),
        end: DateTime(2026, 11, 30, 17, 25),
      ),
      FmBusSubmitLine(
        entry: _entry(2, 'Bilal Shah'),
        start: DateTime(2026, 11, 30, 7),
        end: DateTime(2026, 11, 30, 16),
      ),
      FmBusSubmitLine(
        entry: _entry(3, 'Chand Gul', camera: true),
        start: DateTime(2026, 11, 30, 7),
        end: DateTime(2026, 11, 30, 16),
      ),
    ];

/// The test font (Ahem) is much wider than the real one, so rows overflow
/// here that fit on a phone. Overflow is ignored; every other error fails.
void _ignoreFontOverflow() {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('RenderFlex overflowed')) return;
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);
}

Future<void> _open(
  WidgetTester tester,
  List<FmBusSubmitLine> lines, {
  Project? project,
  ValueChanged<FmBusSubmitPlan?>? onResult,
}) async {
  final site = project ?? _project();
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            final plan = await FmBusSubmitSheet.show(
              context,
              lines: lines,
              projects: [site],
              initialProject: site,
            );
            onResult?.call(plan);
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  test('hours = (Out - In) - break, zero for a leave', () {
    final line = _lines().first;
    expect(line.hours, 9.58);
    line.breakHours = 1.5;
    expect(line.hours, 9.08);
    line.end = DateTime(2026, 11, 30, 7, 30);
    expect(line.isValid, isFalse);
    line.leave = TimesheetLeaveType.all.last;
    expect(line.hours, 0);
    expect(line.isValid, isTrue);
  });

  test('submit request sends unit_amount and a decimal break', () {
    final request = TimesheetSubmitRequest(
      projectId: '10',
      taskId: '20',
      employeeIds: const [1],
      employeeName: 'Ali Khan',
      date: DateTime(2026, 11, 30),
      dateTime: DateTime(2026, 11, 30, 6, 50),
      dateTimeEnd: DateTime(2026, 11, 30, 17, 25),
      breakTimeHours: 1.5,
      unitAmount: 9.08,
    );
    final params = request.toJsonRpcParams();
    expect(params['break_time'], 1.5);
    expect(params['unit_amount'], 9.08);
    expect(params['leave_type_id'], false);

    final legacy = TimesheetSubmitRequest(
      projectId: '10',
      taskId: '20',
      employeeIds: const [1],
      employeeName: 'Ali Khan',
      date: DateTime(2026, 11, 30),
      dateTime: DateTime(2026, 11, 30, 7),
      dateTimeEnd: DateTime(2026, 11, 30, 16),
    ).toJsonRpcParams();
    expect(legacy.containsKey('unit_amount'), isFalse);
  });

  testWidgets(
      'summary of 3 labours: break stepper, leave on one, Final Submit '
      'returns each labour with its own values', (tester) async {
    _ignoreFontOverflow();
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final lines = _lines();
    FmBusSubmitPlan? plan;
    await _open(tester, lines, onResult: (p) => plan = p);

    expect(find.text('Submit attendance'), findsOneWidget);
    expect(find.textContaining('3 labours'), findsOneWidget);
    expect(find.text('Bus'), findsNWidgets(2));
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('File ID: E1'), findsOneWidget);
    expect(find.text('In 06:50 – Out 17:25'), findsOneWidget);
    expect(find.text('Break 1 h'), findsNWidgets(3));
    expect(find.text('9.58 h'), findsOneWidget);
    expect(find.text('25.58 h'), findsOneWidget);

    // Ali: break 1 → 1.5 h.
    await tester.tap(find.byIcon(PhosphorIcons.plus()).first);
    await tester.pumpAndSettle();
    expect(find.text('Break 1.5 h'), findsOneWidget);
    expect(find.text('9.08 h'), findsOneWidget);

    // Chand (camera): Absent.
    await tester.tap(find.text('Add leave').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absent'));
    await tester.pumpAndSettle();
    expect(find.text('Leave'), findsOneWidget);
    expect(find.text('17.08 h'), findsOneWidget);

    // Leave can be cleared and set again.
    await tester.tap(find.byTooltip('Clear leave'));
    await tester.pumpAndSettle();
    expect(find.text('Leave'), findsNothing);
    await tester.tap(find.text('Add leave').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absent'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Final Submit (3)'));
    await tester.pumpAndSettle();

    expect(plan, isNotNull);
    expect(plan!.project.id, '10');
    expect([for (final l in plan!.lines) l.breakHours], [1.5, 1.0, 1.0]);
    expect([for (final l in plan!.lines) l.hours], [9.08, 8.0, 0.0]);
    expect([for (final l in plan!.lines) l.leave?.id], [null, null, 15]);
  });

  testWidgets('Final Submit is disabled when hours are 0 or less',
      (tester) async {
    _ignoreFontOverflow();
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final lines = _lines()..first.end = DateTime(2026, 11, 30, 7, 30);
    await _open(tester, lines);

    expect(
      find.text('Hours must be more than 0. Check In, Out and break.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Final Submit (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Submit attendance'), findsOneWidget);
  });

  testWidgets('Final Submit is disabled without a located project',
      (tester) async {
    _ignoreFontOverflow();
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _open(tester, _lines(), project: _project(lat: 0, lon: 0));

    await tester.tap(find.text('Final Submit (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Submit attendance'), findsOneWidget);
  });
}
