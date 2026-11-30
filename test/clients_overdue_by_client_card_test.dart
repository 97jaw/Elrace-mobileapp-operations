import 'dart:async';

import 'package:el_race/core/clients_vendors/clients_vendors_route_names.dart';
import 'package:el_race/ui/presentation/clients_vendors/data/clients_dashboard_repository.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_overdue_by_client_card.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Map<String, dynamic> _row(int? id, String name, double amount, double pct) => {
      'client_id': id,
      'name': name,
      'logo': '',
      'overdue_amount': amount,
      'percent': pct,
    };

ClientsOverdueByClient _data(int year, {bool authorized = true, bool empty = false}) {
  final all = [
    _row(1, 'Abu Dhabi Police', 6000, 60),
    _row(2, 'SEHA', 3000, 30),
    _row(3, 'Civil Defense', 600, 6),
    _row(4, 'Al Ain Club', 400, 4),
  ];
  return ClientsOverdueByClient.fromJson({
    'is_authorized': authorized,
    'year': year,
    'total_overdue': 10000.0,
    'items': empty
        ? []
        : [
            all[0],
            all[1],
            _row(null, 'Others', 1000, 10),
          ],
    'all_items': empty ? [] : all,
  });
}

class _FakeRepo extends ClientsDashboardRepository {
  final years = <int>[];
  final completers = <Completer<ClientsOverdueByClient>>[];

  @override
  Future<ClientsOverdueByClient> fetchOverdueByClient({
    required int year,
    int topN = 6,
  }) {
    years.add(year);
    final c = Completer<ClientsOverdueByClient>();
    completers.add(c);
    return c.future;
  }
}

class _Host extends StatefulWidget {
  const _Host({required this.repo, this.onRoute});

  final _FakeRepo repo;
  final void Function(RouteSettings)? onRoute;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int year = 2026;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateRoute: (settings) {
        if (settings.name == '/') {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    TextButton(
                      onPressed: () => setState(() => year = 2025),
                      child: const Text('year2025'),
                    ),
                    ClientsOverdueByClientCard(
                      repository: widget.repo,
                      year: year,
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        widget.onRoute?.call(settings);
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(body: Text('list')),
        );
      },
    );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('loading, then bar rows with amounts and percents',
      (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(repo.years, [2026]);

    repo.completers.single.complete(_data(2026));
    await tester.pump();

    expect(find.text('Overdue by Client'), findsOneWidget);
    expect(find.text('Abu Dhabi Police'), findsOneWidget);
    expect(find.text('Others'), findsOneWidget);
    expect(find.text('AED 6,000'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('Civil Defense'), findsNothing); // only in Expand
  });

  testWidgets('pie mode shows the donut total and the legend', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers.single.complete(_data(2026));
    await tester.pump();

    await tester.tap(find.byTooltip('Pie chart'));
    await tester.pump();

    expect(find.text('AED 10,000'), findsOneWidget); // donut centre
    expect(find.text('Total Overdue'), findsOneWidget);
    expect(find.text('SEHA'), findsOneWidget);
  });

  testWidgets('expand lists every client, not just top N + Others',
      (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers.single.complete(_data(2026));
    await tester.pump();

    await tester.tap(find.byTooltip('Expand'));
    await tester.pumpAndSettle();

    expect(find.text('Overdue by Client · 2026'), findsOneWidget);
    expect(find.text('4 clients · AED 10,000'), findsOneWidget);
    expect(find.text('Civil Defense'), findsOneWidget);
    expect(find.text('Al Ain Club'), findsOneWidget);
  });

  testWidgets('tapping a donut segment highlights one row; tap again clears',
      (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers.single.complete(_data(2026));
    await tester.pump();
    await tester.tap(find.byTooltip('Pie chart'));
    await tester.pumpAndSettle();

    bool highlighted(String name) {
      final box = tester.widget<AnimatedContainer>(
        find
            .ancestor(
              of: find.text(name),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final deco = box.decoration! as BoxDecoration;
      return deco.color != Colors.transparent;
    }

    expect(highlighted('Abu Dhabi Police'), isFalse);

    // Ring mid-radius = centre hole (58) + half the ring (24).
    final centre = tester.getCenter(find.byType(PieChart));
    final right = centre + const Offset(82, 0); // inside the 60% segment
    final left = centre - const Offset(82, 0); // inside the 30% segment

    await tester.tapAt(right);
    await tester.pumpAndSettle();
    expect(highlighted('Abu Dhabi Police'), isTrue);
    expect(highlighted('SEHA'), isFalse);

    await tester.tapAt(left); // another segment: only one at a time
    await tester.pumpAndSettle();
    expect(highlighted('Abu Dhabi Police'), isFalse);
    expect(highlighted('SEHA'), isTrue);

    await tester.tapAt(left); // same segment again clears
    await tester.pumpAndSettle();
    expect(highlighted('SEHA'), isFalse);
  });

  testWidgets('expand has no Others bucket, only real clients',
      (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers.single.complete(_data(2026));
    await tester.pump();
    expect(find.text('Others'), findsOneWidget); // compact card

    await tester.tap(find.byTooltip('Expand'));
    await tester.pumpAndSettle();
    // Still just the compact card's one; the sheet adds none.
    expect(find.text('Others'), findsOneWidget);
    expect(find.text('Civil Defense'), findsOneWidget);
    expect(find.text('Al Ain Club'), findsOneWidget);

    await tester.tap(find.byTooltip('Pie chart').last);
    await tester.pumpAndSettle();
    expect(find.text('Others'), findsOneWidget);
    expect(find.text('Al Ain Club'), findsOneWidget);
  });

  testWidgets('no overflow on a narrow phone in bar, pie and expand',
      (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers.single.complete(_data(2026));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Pie chart'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Expand'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Bar chart').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('failure shows a clean error and Retry reloads', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers[0].completeError(StateError('boom'));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Could not load overdue by client.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(repo.years.length, 2);
    repo.completers[1].complete(_data(2026));
    await tester.pump();
    expect(find.text('Abu Dhabi Police'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('empty year shows an empty message', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers.single.complete(_data(2026, empty: true));
    await tester.pump();
    expect(find.text('No overdue invoices for 2026.'), findsOneWidget);
    expect(find.byTooltip('Expand'), findsNothing);
  });

  testWidgets('year change refetches; a late old response is ignored',
      (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers[0].complete(_data(2026));
    await tester.pump();

    await tester.tap(find.text('year2025'));
    await tester.pump();
    expect(repo.years, [2026, 2025]);
    // Old data stays (dimmed) until the new response arrives.
    expect(find.text('Abu Dhabi Police'), findsOneWidget);
    repo.completers[1].complete(ClientsOverdueByClient.fromJson({
      'is_authorized': true,
      'year': 2025,
      'total_overdue': 50.0,
      'items': [_row(9, 'Only Client 2025', 50, 100)],
      'all_items': [_row(9, 'Only Client 2025', 50, 100)],
    }));
    await tester.pump();
    expect(find.text('Only Client 2025'), findsOneWidget);
    expect(find.text('Abu Dhabi Police'), findsNothing);
  });

  testWidgets('client row opens that client\'s overdue invoices; Others does not',
      (tester) async {
    final repo = _FakeRepo();
    final opened = <OutstandingInvoicesArgs>[];
    await tester.pumpWidget(
      _Host(
        repo: repo,
        onRoute: (s) {
          expect(s.name, ClientsVendorsRouteNames.outstandingInvoices);
          opened.add(s.arguments! as OutstandingInvoicesArgs);
        },
      ),
    );
    repo.completers.single.complete(_data(2026));
    await tester.pump();

    await tester.tap(find.text('Others'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    await tester.tap(find.text('SEHA'));
    await tester.pumpAndSettle();
    expect(opened.single.status, 'overdue');
    expect(opened.single.scope, 'client');
    expect(opened.single.partnerId, 2);
    expect(opened.single.partnerName, 'SEHA');
    expect(opened.single.year, 2026);
  });
}
