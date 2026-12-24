import 'package:el_race/ui/presentation/attendance_checkin/models/checkin_context_model.dart';
import 'package:el_race/ui/presentation/attendance_checkin/services/checkin_geofence_service.dart';
import 'package:el_race/ui/presentation/attendance_checkin/widgets/checkin_project_search_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

CheckinAllowedProject _project({
  required int id,
  required String name,
  bool hasCoordinates = true,
  String locationMissingMessage = '',
}) {
  return CheckinAllowedProject(
    projectId: id,
    name: name,
    woRefNo: 'WO-$id',
    lat: hasCoordinates ? 25.2 : 0,
    lng: hasCoordinates ? 55.2 : 0,
    geofenceRadiusM: 100,
    accessType: 'staff',
    hasCoordinates: hasCoordinates,
    locationMissingMessage: locationMissingMessage,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('CheckinAllowedProject.fromJson', () {
    test('parses has_coordinates false and location_missing_message', () {
      final project = CheckinAllowedProject.fromJson({
        'project_id': 14555,
        'name': '85 - General - Al Ain',
        'lat': 0.0,
        'lng': 0.0,
        'has_coordinates': false,
        'is_selected': true,
        'location_missing_message':
            'Location not set for this project. Contact Document Controller.',
      });

      expect(project.hasCoordinates, isFalse);
      expect(
        project.locationMissingMessage,
        'Location not set for this project. Contact Document Controller.',
      );
    });
  });

  group('CheckinGeofenceService.nearestProject', () {
    const service = CheckinGeofenceService();
    const user = TimesheetGeoPoint(lat: 25.2, lon: 55.2);

    test('never returns a leading project without coordinates', () {
      final noCoords = _project(
        id: 1,
        name: 'No location',
        hasCoordinates: false,
      );
      final located = _project(id: 2, name: 'Site A');

      final nearest = service.nearestProject(
        userPoint: user,
        projects: [noCoords, located],
      );

      expect(nearest, isNotNull);
      expect(nearest!.projectId, 2);
      expect(nearest.hasCoordinates, isTrue);
    });

    test('returns null when every project has no coordinates', () {
      final nearest = service.nearestProject(
        userPoint: user,
        projects: [
          _project(id: 1, name: 'A', hasCoordinates: false),
          _project(id: 2, name: 'B', hasCoordinates: false),
        ],
      );

      expect(nearest, isNull);
    });
  });

  testWidgets('search panel disables no-coords rows and shows the tag',
      (tester) async {
    CheckinAllowedProject? selected;
    var closed = false;
    const missing =
        'Location not set for this project. Contact Document Controller.';

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        builder: (_, __) => MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 420,
              child: CheckinProjectSearchPanel(
                projects: [
                  _project(id: 10, name: 'Located Site'),
                  _project(
                    id: 14555,
                    name: '85 - General - Al Ain',
                    hasCoordinates: false,
                    locationMissingMessage: missing,
                  ),
                ],
                selectedProjectId: 10,
                onProjectSelected: (project) => selected = project,
                onClose: () => closed = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text(missing), findsOneWidget);
    expect(find.byIcon(Icons.location_off_outlined), findsOneWidget);

    await tester.tap(find.text('85 - General - Al Ain'));
    await tester.pump();

    expect(selected, isNull);
    expect(closed, isFalse);

    await tester.tap(find.text('Located Site'));
    await tester.pump();

    expect(selected?.projectId, 10);
    expect(closed, isTrue);
  });
}
