import 'dart:async';

import 'package:el_race/core/clients_vendors/clients_vendors_route_names.dart';
import 'package:el_race/ui/presentation/clients_vendors/data/clients_dashboard_repository.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_overdue_summary_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

ClientsOverdueSummary _summary(int year, {String overdue = 'AED 100.00'}) {
  return ClientsOverdueSummary.fromJson({
    'is_authorized': true,
    'year': year,
    'total_overdue': 100.0,
    'total_overdue_formatted': overdue,
    'overdue_invoice_count': 7,
    'total_invoiced': 400.0,
    'total_invoiced_formatted': 'AED 400.00',
    'total_paid': 150.0,
    'total_paid_formatted': 'AED 150.00',
    'overdue_percent_of_invoiced': 25.0,
  });
}

/// Each call waits on its own completer so tests control response order.
class _FakeRepo extends ClientsDashboardRepository {
  final calls = <({int year, String scope, int? partnerId})>[];
  final completers = <Completer<ClientsOverdueSummary>>[];

  @override
  Future<ClientsOverdueSummary> fetchOverdueSummary({
    required int year,
    String scope = 'all',
    int? partnerId,
  }) {
    calls.add((year: year, scope: scope, partnerId: partnerId));
    final c = Completer<ClientsOverdueSummary>();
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
  String scope = 'all';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateRoute: (settings) {
        if (settings.name == '/') {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(
              body: SingleChildScrollView(
                child: ClientsOverdueSummarySection(
                  repository: widget.repo,
                  year: year,
                  years: const [2024, 2025, 2026],
                  scope: scope,
                  partnerId: null,
                  clientLabel: 'All Clients',
                  onYearChanged: (y) => setState(() => year = y ?? year),
                  onClientTap: () {},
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

  testWidgets('shows placeholders, then live values; count badge',
      (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    expect(find.text('Clients Overdue Invoices'), findsOneWidget);
    expect(find.text('AED 100.00'), findsNothing); // still loading

    repo.completers.single.complete(_summary(2026));
    await tester.pump();

    expect(find.text('AED 100.00'), findsOneWidget);
    expect(find.text('25% of total invoiced'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('AED 400.00'), findsOneWidget);
    expect(find.text('AED 150.00'), findsOneWidget);
    expect(repo.calls.single, (year: 2026, scope: 'all', partnerId: null));
  });

  testWidgets('failure shows a clean error and Retry reloads', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers[0].completeError(StateError('boom'));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Could not load the overdue summary.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(repo.calls.length, 2);
    repo.completers[1].complete(_summary(2026));
    await tester.pump();
    expect(find.text('AED 100.00'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('year change refetches once; a late old response is ignored',
      (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_Host(repo: repo));
    repo.completers[0].complete(_summary(2026));
    await tester.pump();

    await tester.tap(find.text('2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025').last);
    await tester.pump();
    await tester.pump();
    expect(repo.calls.map((c) => c.year), [2026, 2025]);

    // Pick 2024 while 2025 is still in flight.
    await tester.tap(find.text('2025').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024').last);
    await tester.pump();
    await tester.pump();
    expect(repo.calls.map((c) => c.year), [2026, 2025, 2024]);

    repo.completers[2].complete(_summary(2024, overdue: 'AED 2024.00'));
    await tester.pump();
    repo.completers[1].complete(_summary(2025, overdue: 'AED 2025.00'));
    await tester.pump();

    expect(find.text('AED 2024.00'), findsOneWidget);
    expect(find.text('AED 2025.00'), findsNothing);
  });

  testWidgets('tiles open the invoice list with the right status and year',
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
    repo.completers.single.complete(_summary(2026));
    await tester.pump();

    for (final entry in {
      'Total Overdue': 'overdue',
      'Total Invoiced': 'invoiced',
      'Total Paid': 'paid',
    }.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(opened.last.status, entry.value);
      expect(opened.last.year, 2026);
      expect(opened.last.scope, 'all');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }

    // The count lives inside the Total Overdue tile (no separate label), so
    // tapping it opens the same overdue list.
    expect(find.text('Number of Invoices'), findsNothing);
    expect(find.text('Overdue invoices'), findsNothing);
    final before = opened.length;
    await tester.tap(find.text('7'));
    await tester.pumpAndSettle();
    expect(opened.length, before + 1);
    expect(opened.last.status, 'overdue');
  });
}
