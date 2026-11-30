import 'dart:convert';

import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/utils/api_logger.dart';
import 'package:http/http.dart' as http;

class ClientsDashboardClientOption {
  const ClientsDashboardClientOption({
    required this.id,
    required this.name,
    this.imageUrl = '',
    this.customerType = '',
  });

  final int id;
  final String name;
  final String imageUrl;
  final String customerType;

  factory ClientsDashboardClientOption.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as num?)?.toInt() ?? 0;
    final rawImage = (json['image_url'] as String?)?.trim() ?? '';
    final imageUrl = rawImage.isEmpty
        ? ''
        : (rawImage.startsWith('http')
            ? rawImage
            : 'https://erp.elrace.com$rawImage');
    return ClientsDashboardClientOption(
      id: id,
      name: (json['name'] as String?)?.trim() ?? '',
      imageUrl: imageUrl,
      customerType: (json['customer_type'] as String?)?.trim() ?? '',
    );
  }
}

class ClientsPartnerOptionsPage {
  const ClientsPartnerOptionsPage({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.offset,
    required this.limit,
  });

  final List<ClientsDashboardClientOption> items;
  final int total;
  final bool hasMore;
  final int offset;
  final int limit;

  factory ClientsPartnerOptionsPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return ClientsPartnerOptionsPage(
      items: raw is List
          ? raw
              .whereType<Map>()
              .map(
                (e) => ClientsDashboardClientOption.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .where((e) => e.id > 0)
              .toList()
          : const [],
      total: (json['total'] as num?)?.toInt() ?? 0,
      hasMore: json['has_more'] == true,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? 40,
    );
  }
}

class ClientsDashboardMonthPoint {
  const ClientsDashboardMonthPoint({
    required this.month,
    required this.label,
    required this.amount,
    required this.invoiceCount,
  });

  final int month;
  final String label;
  final double amount;
  final int invoiceCount;

  factory ClientsDashboardMonthPoint.fromJson(Map<String, dynamic> json) {
    return ClientsDashboardMonthPoint(
      month: (json['month'] as num?)?.toInt() ?? 0,
      label: (json['label'] as String?) ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      invoiceCount: (json['invoice_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class ClientsDashboardData {
  const ClientsDashboardData({
    required this.isAuthorized,
    required this.year,
    required this.partnerId,
    required this.scope,
    required this.years,
    required this.topClients,
    required this.months,
    required this.amountDue,
    required this.amountDueFormatted,
    required this.amountDueIsOverdue,
    required this.amountPaid,
    required this.amountPaidFormatted,
    required this.totalInvoiced,
    required this.totalInvoicedFormatted,
  });

  final bool isAuthorized;
  final int year;
  final int? partnerId;

  /// `top3` or `client`
  final String scope;
  final List<int> years;
  final List<ClientsDashboardClientOption> topClients;
  final List<ClientsDashboardMonthPoint> months;
  final double amountDue;
  final String amountDueFormatted;
  final bool amountDueIsOverdue;
  final double amountPaid;
  final String amountPaidFormatted;
  final double totalInvoiced;
  final String totalInvoicedFormatted;

  factory ClientsDashboardData.empty({int? year}) {
    final y = year ?? DateTime.now().year;
    const labels = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return ClientsDashboardData(
      isAuthorized: false,
      year: y,
      partnerId: null,
      scope: 'top3',
      years: [y - 2, y - 1, y],
      topClients: const [],
      months: [
        for (var i = 0; i < 12; i++)
          ClientsDashboardMonthPoint(
            month: i + 1,
            label: labels[i],
            amount: 0,
            invoiceCount: 0,
          ),
      ],
      amountDue: 0,
      amountDueFormatted: 'AED 0.00',
      amountDueIsOverdue: false,
      amountPaid: 0,
      amountPaidFormatted: 'AED 0.00',
      totalInvoiced: 0,
      totalInvoicedFormatted: 'AED 0.00',
    );
  }

  factory ClientsDashboardData.fromJson(Map<String, dynamic> json) {
    final yearsRaw = json['years'];
    final topRaw = json['top_clients'];
    final monthsRaw = json['months'];
    final partnerRaw = json['partner_id'];

    List<ClientsDashboardClientOption> parseClients(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map(
            (e) => ClientsDashboardClientOption.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .where((c) => c.id > 0 && c.name.isNotEmpty)
          .toList();
    }

    return ClientsDashboardData(
      isAuthorized: json['is_authorized'] == true,
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      partnerId: partnerRaw == null ? null : (partnerRaw as num).toInt(),
      scope: (json['scope'] as String?)?.trim().isNotEmpty == true
          ? (json['scope'] as String).trim()
          : 'top3',
      years: yearsRaw is List
          ? yearsRaw.map((e) => (e as num).toInt()).toList()
          : <int>[DateTime.now().year],
      topClients: parseClients(topRaw),
      months: monthsRaw is List
          ? monthsRaw
              .whereType<Map>()
              .map(
                (e) => ClientsDashboardMonthPoint.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList()
          : ClientsDashboardData.empty().months,
      amountDue: (json['amount_due'] as num?)?.toDouble() ?? 0,
      amountDueFormatted:
          (json['amount_due_formatted'] as String?) ?? 'AED 0.00',
      amountDueIsOverdue: json['amount_due_is_overdue'] == true,
      amountPaid: (json['amount_paid'] as num?)?.toDouble() ?? 0,
      amountPaidFormatted:
          (json['amount_paid_formatted'] as String?) ?? 'AED 0.00',
      totalInvoiced: (json['total_invoiced'] as num?)?.toDouble() ?? 0,
      totalInvoicedFormatted:
          (json['total_invoiced_formatted'] as String?) ?? 'AED 0.00',
    );
  }
}

/// `/api/clients/overdue_summary` — the four tiles at the top of the Clients
/// screen for one year. Every value comes from the backend.
class ClientsOverdueSummary {
  const ClientsOverdueSummary({
    required this.isAuthorized,
    required this.year,
    required this.totalOverdue,
    required this.totalOverdueFormatted,
    required this.overdueInvoiceCount,
    required this.totalInvoiced,
    required this.totalInvoicedFormatted,
    required this.totalPaid,
    required this.totalPaidFormatted,
    required this.overduePercentOfInvoiced,
  });

  final bool isAuthorized;
  final int year;
  final double totalOverdue;
  final String totalOverdueFormatted;
  final int overdueInvoiceCount;
  final double totalInvoiced;
  final String totalInvoicedFormatted;
  final double totalPaid;
  final String totalPaidFormatted;
  final double overduePercentOfInvoiced;

  /// "42% of total invoiced" / "42.5% of total invoiced".
  String get overduePercentLabel {
    final pct = overduePercentOfInvoiced;
    final text = pct % 1 == 0 ? pct.toStringAsFixed(0) : pct.toStringAsFixed(1);
    return '$text% of total invoiced';
  }

  factory ClientsOverdueSummary.fromJson(Map<String, dynamic> json) {
    String money(String key) => (json[key] as String?) ?? 'AED 0.00';
    return ClientsOverdueSummary(
      isAuthorized: json['is_authorized'] == true,
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      totalOverdue: (json['total_overdue'] as num?)?.toDouble() ?? 0,
      totalOverdueFormatted: money('total_overdue_formatted'),
      overdueInvoiceCount: (json['overdue_invoice_count'] as num?)?.toInt() ?? 0,
      totalInvoiced: (json['total_invoiced'] as num?)?.toDouble() ?? 0,
      totalInvoicedFormatted: money('total_invoiced_formatted'),
      totalPaid: (json['total_paid'] as num?)?.toDouble() ?? 0,
      totalPaidFormatted: money('total_paid_formatted'),
      overduePercentOfInvoiced:
          (json['overdue_percent_of_invoiced'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// One client's share of the year's overdue amount. [clientId] is null for the
/// "Others" bucket.
class ClientOverdueShare {
  const ClientOverdueShare({
    required this.clientId,
    required this.name,
    required this.logo,
    required this.amount,
    required this.percent,
  });

  final int? clientId;
  final String name;
  final String logo;
  final double amount;
  final double percent;

  bool get isOthers => clientId == null;

  /// "49%" / "48.8%".
  String get percentLabel =>
      '${percent % 1 == 0 ? percent.toStringAsFixed(0) : percent.toStringAsFixed(1)}%';

  factory ClientOverdueShare.fromJson(Map<String, dynamic> json) {
    final rawLogo = (json['logo'] as String?)?.trim() ?? '';
    return ClientOverdueShare(
      clientId: (json['client_id'] as num?)?.toInt(),
      name: (json['name'] as String?)?.trim() ?? '',
      logo: rawLogo.isEmpty || rawLogo.startsWith('http')
          ? rawLogo
          : 'https://erp.elrace.com$rawLogo',
      amount: (json['overdue_amount'] as num?)?.toDouble() ?? 0,
      percent: (json['percent'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// `/api/clients/overdue_by_client` — [items] is the top N plus "Others" (the
/// compact chart), [allItems] every client (the expanded view).
class ClientsOverdueByClient {
  const ClientsOverdueByClient({
    required this.isAuthorized,
    required this.year,
    required this.totalOverdue,
    required this.items,
    required this.allItems,
  });

  final bool isAuthorized;
  final int year;
  final double totalOverdue;
  final List<ClientOverdueShare> items;
  final List<ClientOverdueShare> allItems;

  factory ClientsOverdueByClient.fromJson(Map<String, dynamic> json) {
    List<ClientOverdueShare> parse(dynamic raw) => raw is List
        ? raw
            .whereType<Map>()
            .map((e) => ClientOverdueShare.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const [];
    return ClientsOverdueByClient(
      isAuthorized: json['is_authorized'] == true,
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      totalOverdue: (json['total_overdue'] as num?)?.toDouble() ?? 0,
      items: parse(json['items']),
      allItems: parse(json['all_items']),
    );
  }
}

class ClientsDashboardRepository {
  static const _base = 'https://erp.elrace.com/api';
  static const _timeout = Duration(seconds: 15);

  String get _token => SharedPref.getLoginDataOrNull()?.result?.token ?? '';

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $_token',
      };

  Future<ClientsDashboardData> fetchDashboard({
    required int year,
    String scope = 'top3',
    int? partnerId,
  }) async {
    final params = <String, dynamic>{
      'year': year,
      'scope': scope,
      if (scope == 'client' && partnerId != null && partnerId > 0)
        'partner_id': partnerId,
    };
    final result = await _post('/clients/dashboard', params);
    final data = _unwrap(result);
    if (data == null) {
      return ClientsDashboardData.empty(year: year);
    }
    return ClientsDashboardData.fromJson(data);
  }

  /// Throws when the backend fails, so the UI can show an error state instead
  /// of zeros that look like real accounting figures.
  Future<ClientsOverdueSummary> fetchOverdueSummary({
    required int year,
    String scope = 'all',
    int? partnerId,
  }) async {
    final result = await _post('/clients/overdue_summary', {
      'year': year,
      'scope': scope,
      if (scope == 'client' && partnerId != null && partnerId > 0)
        'partner_id': partnerId,
    });
    final data = _unwrap(result);
    if (data == null) {
      throw StateError('Clients overdue summary unavailable');
    }
    return ClientsOverdueSummary.fromJson(data);
  }

  /// Throws when the backend fails, so the UI shows an error instead of an
  /// empty chart that would read as "nothing overdue".
  Future<ClientsOverdueByClient> fetchOverdueByClient({
    required int year,
    int topN = 6,
  }) async {
    final result = await _post('/clients/overdue_by_client', {
      'year': year,
      'top_n': topN,
    });
    final data = _unwrap(result);
    if (data == null) {
      throw StateError('Clients overdue by client unavailable');
    }
    return ClientsOverdueByClient.fromJson(data);
  }

  Future<ClientsPartnerOptionsPage> fetchPartners({
    String keyword = '',
    int offset = 0,
    int limit = 40,
  }) async {
    final result = await _post('/clients/partners', {
      if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
      'offset': offset,
      'limit': limit,
    });
    final data = _unwrap(result);
    if (data == null) {
      return const ClientsPartnerOptionsPage(
        items: [],
        total: 0,
        hasMore: false,
        offset: 0,
        limit: 40,
      );
    }
    return ClientsPartnerOptionsPage.fromJson(data);
  }

  Map<String, dynamic>? _unwrap(Map<String, dynamic>? result) {
    if (result == null) return null;
    if (result['status'] == 'success') {
      final data = result['data'];
      if (data is Map<String, dynamic>) return Map<String, dynamic>.from(data);
      if (data is Map) return Map<String, dynamic>.from(data);
    }
    return null;
  }

  Future<Map<String, dynamic>?> _post(
    String path,
    Map<String, dynamic> params,
  ) async {
    final url = Uri.parse('$_base$path');
    final body = jsonEncode({
      'jsonrpc': '2.0',
      'method': 'call',
      'params': params,
    });
    ApiLogger.logRequest(
      endpoint: url.toString(),
      method: 'POST',
      headers: Map<String, dynamic>.from(_headers),
      body: body,
    );
    final start = DateTime.now();
    try {
      final response = await http
          .post(url, headers: _headers, body: body)
          .timeout(_timeout);
      final duration = DateTime.now().difference(start);
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      ApiLogger.logResponse(
        endpoint: url.toString(),
        statusCode: response.statusCode,
        responseBody: decoded,
        duration: duration,
      );
      if (response.statusCode != 200) return null;
      final result = decoded['result'];
      if (result is Map<String, dynamic>) return result;
      return null;
    } catch (e, st) {
      ApiLogger.logError(endpoint: url.toString(), error: e, stackTrace: st);
      rethrow;
    }
  }
}
