import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/core/timesheet/models/bus_attendance_row.dart';
import 'package:el_race/core/timesheet/network/timesheet_api_client.dart';
import 'package:el_race/core/timesheet/providers/timesheet_data_providers.dart';
import 'package:el_race/ui/presentation/timesheet/foreman/fm_bus_attendance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _today() {
  final n = DateTime.now();
  return '${n.year.toString().padLeft(4, '0')}-'
      '${n.month.toString().padLeft(2, '0')}-'
      '${n.day.toString().padLeft(2, '0')}';
}

BusAttendanceRow _complete(int id, String name) => BusAttendanceRow(
      employeeId: id,
      empId: '$id',
      name: name,
      status: 'complete',
      busIn: '${_today()} 06:50:00',
      busOut: '${_today()} 17:25:00',
      hours: 10.5,
      date: _today(),
    );

Widget _app({
  bool shadow = false,
  bool submitEnabled = true,
  List<BusAttendanceRow> extra = const [],
}) {
  final day = BusAttendanceDay(
    date: _today(),
    shadowMode: shadow,
    submitEnabled: submitEnabled,
    labours: [
      _complete(1, 'Ali Khan'),
      _complete(2, 'Bilal Shah'),
      BusAttendanceRow(
        employeeId: 3,
        empId: '3',
        name: 'Chand Gul',
        status: 'none',
        missing: true,
        date: _today(),
      ),
      _complete(4, 'Dawood Ali').copyWithSubmitted(),
      ...extra,
    ],
  );
  return ProviderScope(
    overrides: [
      timesheetApiClientProvider.overrideWithValue(
        TimesheetApiClient(actingEmployeeId: 42),
      ),
      busAttendanceRangeProvider.overrideWith((ref, q) async => day),
      timesheetProjectBucketsProvider.overrideWith(
        (ref) async => const TimesheetProjectBuckets(
          inProgress: [],
          completed: [],
        ),
      ),
    ],
    child: ScreenUtilInit(
      designSize: const Size(375, 812),
      builder: (_, __) => const MaterialApp(home: FmBusAttendanceScreen()),
    ),
  );
}

extension on BusAttendanceRow {
  BusAttendanceRow copyWithSubmitted() => BusAttendanceRow(
        employeeId: employeeId,
        empId: empId,
        name: name,
        status: status,
        busIn: busIn,
        busOut: busOut,
        hours: hours,
        submitted: true,
        date: date,
      );
}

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

/// The title bar starts a shared chat-badge retry timer that stops itself
/// after 2 minutes. Let it run out so the test ends clean.
Future<void> _drainChatTimer(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 130));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  setUpAll(() async {
    await Firebase.initializeApp();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SharedPref.sharedPreferences = await SharedPreferences.getInstance();
  });

  testWidgets(
      'Bus card moves to Ready to submit on the Submitted tab, survives a '
      'restart, can be removed', (tester) async {
    _ignoreFontOverflow();
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Bus (2)'), findsOneWidget);
    expect(find.text('Missing (1)'), findsOneWidget);
    expect(find.text('Submitted (1)'), findsOneWidget);
    expect(find.textContaining('To Submit ('), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Move all ready to Submit'), findsOneWidget);
    expect(find.textContaining('Submit & Confirm'), findsNothing);

    await tester.tap(find.text('To Submit').first);
    await tester.pumpAndSettle();
    expect(find.text('Bus (1)'), findsOneWidget);
    // The Submitted tab counts the ready list too.
    expect(find.text('Submitted (2)'), findsOneWidget);
    // The submit button is on every tab as soon as one labour is staged.
    expect(find.text('Submit & Confirm (1)'), findsOneWidget);

    // New app instance, same phone storage: the list is still there.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Bus (1)'), findsOneWidget);
    expect(find.text('Submitted (2)'), findsOneWidget);
    expect(find.text('Submit & Confirm (1)'), findsOneWidget);

    await tester.tap(find.text('Submitted (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Ready to submit (1)'), findsOneWidget);
    expect(find.text('Submitted (1)'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    // Not a pilot foreman: the button says why it is off.
    expect(
      find.text('Submit available for pilot foremen only'),
      findsOneWidget,
    );

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Ready to submit (1)'), findsNothing);
    expect(find.text('Bus (2)'), findsOneWidget);
    expect(find.text('Submitted (1)'), findsOneWidget);
    expect(find.textContaining('Submit & Confirm'), findsNothing);
    await _drainChatTimer(tester);
  });

  testWidgets('Pilot foreman: submit button is on', (tester) async {
    _ignoreFontOverflow();
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(_app(shadow: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move all ready to Submit'));
    await tester.pumpAndSettle();
    expect(find.text('Submit & Confirm (2)'), findsOneWidget);
    expect(find.text('Submit available for pilot foremen only'), findsNothing);
    await _drainChatTimer(tester);
  });

  testWidgets('View-only: no To Submit button on Bus cards', (tester) async {
    _ignoreFontOverflow();
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(_app(shadow: true, submitEnabled: false));
    await tester.pumpAndSettle();
    expect(find.text('To Submit'), findsNothing);
    expect(find.text('Move all ready to Submit'), findsNothing);
    // Each complete card says why it has no button.
    expect(find.text('Submit is turned off'), findsNWidgets(2));
    await _drainChatTimer(tester);
  });

  testWidgets('A complete card older than 5 days says why', (tester) async {
    _ignoreFontOverflow();
    await tester.binding.setSurfaceSize(const Size(400, 900));
    final old = DateTime.now().subtract(const Duration(days: 6));
    final ymd = '${old.year.toString().padLeft(4, '0')}-'
        '${old.month.toString().padLeft(2, '0')}-'
        '${old.day.toString().padLeft(2, '0')}';
    await tester.pumpWidget(
      _app(
        extra: [
          BusAttendanceRow(
            employeeId: 9,
            empId: '9',
            name: 'Old Day',
            status: 'complete',
            busIn: '$ymd 06:50:00',
            busOut: '$ymd 17:25:00',
            hours: 10.5,
            date: ymd,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Older than 5 days'), findsOneWidget);
    expect(find.text('To Submit'), findsNWidgets(2));
    await _drainChatTimer(tester);
  });
}
