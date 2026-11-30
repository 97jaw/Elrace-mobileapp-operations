import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:el_race/ui/presentation/Email%20Approval/widgets/approval_overview_records_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/it_hardware_approval_fixtures.dart';

/// Waiting-list maps as the screen builds them from the typed items (no
/// network image, so the avatar stays offline).
List<Map<String, dynamic>> _waitingMaps() {
  return ItHardwareApprovalItem.listFromData(itHardwareWaitingData())
      .map((item) => item.toMap()..remove('employee_image'))
      .toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SharedPref().instantiatePreferences();
  });

  final taps = <List<Object?>>[];

  Future<void> openSheet(
    WidgetTester tester,
    List<Map<String, dynamic>> items, {
    bool loading = false,
  }) async {
    taps.clear();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        builder: (_, __) => MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => ApprovalOverviewRecordsSheet.showCategory(
                  context: context,
                  title: 'IT Hardware',
                  categoryKey: 'it_request',
                  getItems: () => items,
                  expectedCount: items.length,
                  isCategoryLoading: () => loading,
                  onItemTap: (sheetContext, item, categoryKey) async {
                    taps.add([item['id'], categoryKey]);
                  },
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('renders only the confirmed IT fields', (tester) async {
    await openSheet(tester, _waitingMaps());

    expect(find.text('ITR/TEST/09001'), findsOneWidget);
    expect(find.text('ITR/TEST/09002'), findsOneWidget);
    expect(find.textContaining('SAMPLE EMPLOYEE ONE'), findsOneWidget);
    expect(find.textContaining('SAMPLE EMPLOYEE TWO'), findsOneWidget);
    expect(find.text('ID 9501'), findsOneWidget);
    expect(find.text('ID 9502'), findsOneWidget);
    expect(find.text('SUBMITTED'), findsNWidgets(2));
  });

  testWidgets('does not invent a department or unknown requester',
      (tester) async {
    await openSheet(tester, _waitingMaps());

    expect(find.text('IT'), findsNothing);
    expect(find.text('Unknown'), findsNothing);
  });

  testWidgets('tapping a row reports the record id and the IT category',
      (tester) async {
    await openSheet(tester, _waitingMaps());

    await tester.tap(find.text('ITR/TEST/09002'));
    await tester.pump();

    expect(taps, [
      [9002, 'it_request'],
    ]);
  });

  testWidgets('an empty IT category shows no records', (tester) async {
    await openSheet(tester, const []);

    expect(find.text('ITR/TEST/09001'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a row without optional fields still renders', (tester) async {
    await openSheet(tester, [
      const ItHardwareApprovalItem(id: 5).toMap(),
    ]);

    expect(find.text('Hardware Request'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
