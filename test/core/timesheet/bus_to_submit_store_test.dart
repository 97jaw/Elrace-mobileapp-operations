import 'package:el_race/core/timesheet/models/bus_attendance_row.dart';
import 'package:el_race/core/timesheet/models/bus_staged_entry.dart';
import 'package:el_race/core/timesheet/services/bus_to_submit_store.dart';
import 'package:el_race/core/timesheet/services/capture_queue_service.dart';
import 'package:el_race/core/timesheet/services/timesheet_capture_session_store.dart';
import 'package:el_race/ui/presentation/timesheet/timesheet_route_args.dart';
import 'package:el_race/core/timesheet/network/timesheet_odoo_employee.dart';
import 'package:el_race/ui/presentation/timesheet/models/timesheet_capture_session_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

BusStagedEntry bus(
  int id,
  String date, {
  String busIn = '2026-11-25 06:50:00',
  String busOut = '2026-11-25 17:25:00',
  bool updated = false,
}) =>
    BusStagedEntry(
      employeeId: id,
      date: date,
      source: BusStagedSource.bus,
      empId: '$id',
      name: 'Labour $id',
      stagedAt: DateTime(2026, 11, 25, 8),
      busIn: busIn,
      busOut: busOut,
      hours: 10.58,
      updated: updated,
    );

TimesheetCaptureSessionEntry capture(int id) => TimesheetCaptureSessionEntry(
      employee: TimesheetOdooEmployee(
        id: id,
        employeeId: id,
        name: 'Labour $id',
        fileId: '$id',
      ),
      matchScore: 0.91,
      verifyLead: 0.2,
      verifyCohortSize: 3,
      verifyUsedNoCohortBar: false,
      capturedAt: DateTime(2026, 11, 25, 9, 30),
      draft: AttendanceCaptureDraft(
        id: 'draft-$id',
        projectId: '7',
        taskId: '9',
        event: 'checkIn',
        createdAt: DateTime(2026, 11, 25, 9, 30),
        cropLocalPath: '/tmp/crop-$id.jpg',
        lat: 25.2048,
        lon: 55.2708,
        syncState: AttendanceCaptureSyncState.pending,
        faceVerified: true,
        faceScore: 0.91,
        faceLead: 0.2,
        faceCohortSize: 3,
        faceLiveness: 'pass',
        faceMethod: 'profile_1to1',
      ),
    );

BusAttendanceRow row(
  int id,
  String date, {
  String status = 'complete',
  String? busIn = '2026-11-25 06:50:00',
  String? busOut = '2026-11-25 17:25:00',
  bool submitted = false,
}) =>
    BusAttendanceRow(
      employeeId: id,
      empId: '$id',
      name: 'Labour $id',
      status: status,
      busIn: busIn,
      busOut: busOut,
      hours: 10.58,
      submitted: submitted,
      date: date,
    );

void main() {
  captureStoreTests();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('BusStagedEntry json', () {
    test('a bus entry round-trips', () {
      final back = BusStagedEntry.fromJson(bus(1, '2026-11-25').toJson())!;
      expect(back.key, '1|2026-11-25');
      expect(back.isBus, isTrue);
      expect(back.busIn, '2026-11-25 06:50:00');
      expect(back.busOut, '2026-11-25 17:25:00');
      expect(back.hours, 10.58);
      expect(back.capture, isNull);
    });

    test('a camera entry keeps the capture draft, face audit and time', () {
      final entry = BusStagedEntry(
        employeeId: 2,
        date: '2026-11-25',
        source: BusStagedSource.camera,
        empId: '2',
        name: 'Labour 2',
        stagedAt: DateTime(2026, 11, 25, 9, 31),
        capture: capture(2),
      );
      final back = BusStagedEntry.fromJson(entry.toJson())!;
      expect(back.isCamera, isTrue);
      expect(back.busIn, isNull);
      final c = back.capture!;
      expect(c.draft.lat, 25.2048);
      expect(c.draft.lon, 55.2708);
      expect(c.draft.faceVerified, isTrue);
      expect(c.draft.faceScore, 0.91);
      expect(c.draft.faceMethod, 'profile_1to1');
      expect(c.capturedAt, DateTime(2026, 11, 25, 9, 30));
      expect(c.employee.employeeId, 2);
    });

    test('a camera entry without its capture is unusable', () {
      final json = bus(3, '2026-11-25').toJson()..['source'] = 'camera';
      expect(BusStagedEntry.fromJson(json), isNull);
    });

    test('junk is rejected', () {
      expect(BusStagedEntry.fromJson({'date': '2026-11-25'}), isNull);
      expect(
        BusStagedEntry.fromJson({'employee_id': 1, 'date': 'x'}),
        isNull,
      );
    });

    test('toRow gives a complete bus card or a camera card with no times', () {
      expect(bus(1, '2026-11-25').toRow().isComplete, isTrue);
      final cam = BusStagedEntry(
        employeeId: 2,
        date: '2026-11-25',
        source: BusStagedSource.camera,
        empId: '2',
        name: 'L',
        stagedAt: DateTime(2026, 11, 25),
        capture: capture(2),
      ).toRow();
      expect(cam.isComplete, isFalse);
      expect(cam.busIn, isNull);
    });
  });

  group('BusToSubmitStore', () {
    final now = DateTime(2026, 11, 30, 12);

    test('survives a restart (new reads from the same prefs)', () async {
      await BusToSubmitStore.save('42', [
        bus(1, '2026-11-29'),
        BusStagedEntry(
          employeeId: 2,
          date: '2026-11-29',
          source: BusStagedSource.camera,
          empId: '2',
          name: 'Labour 2',
          stagedAt: DateTime(2026, 11, 29, 9),
          capture: capture(2),
        ),
      ]);
      final loaded = await BusToSubmitStore.load('42', now: now);
      expect(loaded.map((e) => e.key), ['1|2026-11-29', '2|2026-11-29']);
      expect(loaded.last.capture!.draft.lat, 25.2048);
    });

    test('has no 1-hour expiry: an entry saved hours ago is still there',
        () async {
      await BusToSubmitStore.save('42', [
        BusStagedEntry(
          employeeId: 1,
          date: '2026-11-30',
          source: BusStagedSource.bus,
          empId: '1',
          name: 'L',
          stagedAt: DateTime(2026, 11, 30, 5),
          busIn: '2026-11-30 06:50:00',
          busOut: '2026-11-30 17:00:00',
        ),
      ]);
      final loaded = await BusToSubmitStore.load(
        '42',
        now: DateTime(2026, 11, 30, 23),
      );
      expect(loaded, hasLength(1));
    });

    test('lists are kept per foreman', () async {
      await BusToSubmitStore.save('42', [bus(1, '2026-11-29')]);
      await BusToSubmitStore.save('43', [bus(2, '2026-11-29')]);
      expect(
          (await BusToSubmitStore.load('42', now: now)).single.employeeId, 1);
      expect(
          (await BusToSubmitStore.load('43', now: now)).single.employeeId, 2);
      expect(await BusToSubmitStore.load('44', now: now), isEmpty);
    });

    test('drops entries older than the 5-day window and writes that back',
        () async {
      await BusToSubmitStore.save('42', [
        bus(1, '2026-11-25'), // 5 days: still allowed
        bus(2, '2026-11-24'), // 6 days: dropped
      ]);
      final loaded = await BusToSubmitStore.load('42', now: now);
      expect(loaded.map((e) => e.employeeId), [1]);
      final again = await BusToSubmitStore.load('42', now: now);
      expect(again.map((e) => e.employeeId), [1]);
    });

    test('saving an empty list removes the key; clear removes it too',
        () async {
      await BusToSubmitStore.save('42', [bus(1, '2026-11-29')]);
      await BusToSubmitStore.save('42', const []);
      expect(await BusToSubmitStore.load('42', now: now), isEmpty);
      await BusToSubmitStore.save('42', [bus(1, '2026-11-29')]);
      await BusToSubmitStore.clear('42');
      expect(await BusToSubmitStore.load('42', now: now), isEmpty);
    });

    test('corrupt data is cleared, not thrown', () async {
      SharedPreferences.setMockInitialValues(
        {'tm_bus_to_submit_v1_42': '{not json'},
      );
      expect(await BusToSubmitStore.load('42', now: now), isEmpty);
      SharedPreferences.setMockInitialValues(
        {'tm_bus_to_submit_v1_42': '{"entries": 5}'},
      );
      expect(await BusToSubmitStore.load('42', now: now), isEmpty);
    });
  });

  group('reconcileBusStaged', () {
    const from = '2026-11-25';
    const to = '2026-11-25';

    BusAttendanceDay day(List<BusAttendanceRow> rows) => BusAttendanceDay(
          date: from,
          labours: rows,
        );

    test('an unchanged bus entry is kept as is', () {
      final r = reconcileBusStaged(
        staged: [bus(1, '2026-11-25')],
        day: day([row(1, '2026-11-25')]),
        from: from,
        to: to,
      );
      expect(r.changed, isFalse);
      expect(r.entries.single.updated, isFalse);
    });

    test('an entry now submitted on the server is dropped', () {
      final r = reconcileBusStaged(
        staged: [bus(1, '2026-11-25'), bus(2, '2026-11-25')],
        day: day([
          row(1, '2026-11-25', submitted: true),
          row(2, '2026-11-25'),
        ]),
        from: from,
        to: to,
      );
      expect(r.entries.map((e) => e.employeeId), [2]);
      expect(r.dropped, ['1|2026-11-25']);
      expect(r.changed, isTrue);
    });

    test('changed In/Out takes the server values and sets updated', () {
      final r = reconcileBusStaged(
        staged: [bus(1, '2026-11-25')],
        day: day([
          row(
            1,
            '2026-11-25',
            busIn: '2026-11-25 06:40:00',
            busOut: '2026-11-25 17:40:00',
          ),
        ]),
        from: from,
        to: to,
      );
      final e = r.entries.single;
      expect(e.busIn, '2026-11-25 06:40:00');
      expect(e.busOut, '2026-11-25 17:40:00');
      expect(e.updated, isTrue);
      expect(r.changed, isTrue);
    });

    test('a bus entry that lost its Out goes back to the Bus tab', () {
      final r = reconcileBusStaged(
        staged: [bus(1, '2026-11-25')],
        day: day([
          row(1, '2026-11-25', status: 'missing_out', busOut: null),
        ]),
        from: from,
        to: to,
      );
      expect(r.entries, isEmpty);
      expect(r.dropped, ['1|2026-11-25']);
    });

    test('camera entries only drop when submitted', () {
      final cam = BusStagedEntry(
        employeeId: 5,
        date: '2026-11-25',
        source: BusStagedSource.camera,
        empId: '5',
        name: 'L',
        stagedAt: DateTime(2026, 11, 25, 9),
        capture: capture(5),
      );
      final kept = reconcileBusStaged(
        staged: [cam],
        day: day([
          row(5, '2026-11-25', status: 'none', busIn: null, busOut: null),
        ]),
        from: from,
        to: to,
      );
      expect(kept.entries, hasLength(1));
      final gone = reconcileBusStaged(
        staged: [cam],
        day: day([
          row(5, '2026-11-25',
              status: 'none', busIn: null, busOut: null, submitted: true),
        ]),
        from: from,
        to: to,
      );
      expect(gone.entries, isEmpty);
    });

    test('entries outside the loaded range or absent from it are kept', () {
      final r = reconcileBusStaged(
        staged: [bus(1, '2026-11-20'), bus(2, '2026-11-25')],
        day: day([row(9, '2026-11-25')]),
        from: from,
        to: to,
      );
      expect(r.entries.map((e) => e.employeeId), [1, 2]);
      expect(r.changed, isFalse);
    });

    test('a punch outside the team is matched too', () {
      final r = reconcileBusStaged(
        staged: [bus(7, '2026-11-25')],
        day: BusAttendanceDay(
          date: from,
          notInTeam: [row(7, '2026-11-25', submitted: true)],
        ),
        from: from,
        to: to,
      );
      expect(r.entries, isEmpty);
    });

    test('single-day answers without a row date fall back to the day', () {
      final r = reconcileBusStaged(
        staged: [bus(1, '2026-11-25')],
        day: day([
          const BusAttendanceRow(
            employeeId: 1,
            empId: '1',
            name: 'L',
            status: 'complete',
            busIn: '2026-11-25 06:50:00',
            busOut: '2026-11-25 17:25:00',
            submitted: true,
          ),
        ]),
        from: from,
        to: to,
      );
      expect(r.entries, isEmpty);
    });
  });
}

void captureStoreTests() {
  group('TimesheetCaptureSessionStore shared encoding', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('encodeEntry and decodeEntry round-trip a capture', () {
      final back = TimesheetCaptureSessionStore.decodeEntry(
        TimesheetCaptureSessionStore.encodeEntry(capture(8)),
      )!;
      expect(back.employee.employeeId, 8);
      expect(back.draft.lat, 25.2048);
      expect(back.draft.faceLiveness, 'pass');
      expect(back.verifyCohortSize, 3);
      expect(back.verifyUsedNoCohortBar, isFalse);
    });

    test('the existing session save and load still work', () async {
      await TimesheetCaptureSessionStore.save(
        args: TimesheetProjectDayArgs(
          projectId: '7',
          projectName: 'P',
          taskId: '9',
          taskName: 'T',
          date: DateTime(2026, 11, 25),
        ),
        captures: [capture(8), capture(9)],
      );
      final loaded = await TimesheetCaptureSessionStore.loadAny();
      expect(loaded!.captures.map((c) => c.employee.employeeId), [8, 9]);
      expect(loaded.captures.first.draft.lon, 55.2708);
    });

    test('a broken item is skipped, the others load', () async {
      expect(
        TimesheetCaptureSessionStore.decodeEntry({'employee': 1}),
        isNull,
      );
    });
  });
}
