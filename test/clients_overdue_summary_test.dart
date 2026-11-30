import 'package:el_race/ui/presentation/clients_vendors/data/clients_dashboard_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ClientsOverdueSummary.fromJson', () {
    test('maps every backend field', () {
      final s = ClientsOverdueSummary.fromJson({
        'is_authorized': true,
        'year': 2026,
        'total_overdue': 21342658.77,
        'total_overdue_formatted': 'AED 21,342,658.77',
        'overdue_invoice_count': 183,
        'total_invoiced': 50263884.97,
        'total_invoiced_formatted': 'AED 50,263,884.97',
        'total_paid': 24411637.36,
        'total_paid_formatted': 'AED 24,411,637.36',
        'overdue_percent_of_invoiced': 42.5,
      });
      expect(s.isAuthorized, isTrue);
      expect(s.year, 2026);
      expect(s.totalOverdue, 21342658.77);
      expect(s.totalOverdueFormatted, 'AED 21,342,658.77');
      expect(s.overdueInvoiceCount, 183);
      expect(s.totalInvoicedFormatted, 'AED 50,263,884.97');
      expect(s.totalPaidFormatted, 'AED 24,411,637.36');
      expect(s.overduePercentLabel, '42.5% of total invoiced');
    });

    test('whole percentages have no decimals', () {
      final s = ClientsOverdueSummary.fromJson({
        'is_authorized': true,
        'overdue_percent_of_invoiced': 42.0,
      });
      expect(s.overduePercentLabel, '42% of total invoiced');
    });

    test('missing or null fields fall back to zeros, never throw', () {
      final s = ClientsOverdueSummary.fromJson({'overdue_invoice_count': null});
      expect(s.isAuthorized, isFalse);
      expect(s.overdueInvoiceCount, 0);
      expect(s.totalOverdue, 0);
      expect(s.totalInvoicedFormatted, 'AED 0.00');
      expect(s.overduePercentLabel, '0% of total invoiced');
    });

    test('accepts integer amounts from JSON', () {
      final s = ClientsOverdueSummary.fromJson({
        'is_authorized': true,
        'total_paid': 100,
        'overdue_invoice_count': 3,
      });
      expect(s.totalPaid, 100.0);
      expect(s.overdueInvoiceCount, 3);
    });
  });
}
