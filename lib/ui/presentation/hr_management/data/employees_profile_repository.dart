import 'dart:convert';

import 'package:el_race/ui/presentation/call_screen/data/model.dart';
import 'package:el_race/ui/presentation/hr_management/data/employee_profile_models.dart';
import 'package:el_race/ui/presentation/signin/data/repository.dart';
import 'package:el_race/utils/di.dart';
import 'package:el_race/utils/urll_utils.dart';
import 'package:http/http.dart' as http;

class EmployeesProfileDirectory {
  const EmployeesProfileDirectory({
    required this.employees,
    required this.count,
  });

  final List<Employee> employees;
  final int count;
}

class EmployeesProfileRepository {
  EmployeesProfileRepository({UserRepo? userRepo})
      : _userRepo = userRepo ?? sl.get<UserRepo>();

  final UserRepo _userRepo;

  /// Tier-scoped directory (`/api/employee/profile/directory`).
  /// management=all, manager=subtree, everyone else=self.
  Future<EmployeesProfileDirectory> fetchDirectory() async {
    final loginResponse = await _userRepo.getLoginResponse();
    final token = loginResponse?.result?.token;
    if (token == null || token.isEmpty) {
      throw Exception('Invalid token');
    }

    final url = Uri.parse('${UrlUtil.baseUrl}${UrlUtil.employeeProfileDirectoryApi}');
    final request = http.Request('GET', url)
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      })
      ..body = jsonEncode({});

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode != 200) {
      throw Exception('Request failed (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw Exception('Invalid response');
    }
    final map = Map<String, dynamic>.from(decoded);
    final payload = map['result'] is Map
        ? Map<String, dynamic>.from(map['result'] as Map)
        : map;

    if (payload['status'] == 'error' || payload['success'] == false) {
      throw Exception('${payload['message'] ?? 'Unable to load directory'}');
    }

    final raw = payload['employees'];
    final employees = <Employee>[];
    if (raw is List) {
      for (final row in raw) {
        if (row is! Map) continue;
        employees.add(_employeeFromDirectory(Map<String, dynamic>.from(row)));
      }
    }

    final countRaw = payload['count'];
    final count = countRaw is int
        ? countRaw
        : int.tryParse('$countRaw') ?? employees.length;

    return EmployeesProfileDirectory(employees: employees, count: count);
  }

  /// Directory `id` is the Odoo `hr.employee` id used by profile fetch.
  Employee _employeeFromDirectory(Map<String, dynamic> json) {
    final id = json['id'] is int
        ? json['id'] as int
        : int.tryParse('${json['id'] ?? ''}');
    return Employee(
      id: id,
      employeeId: id,
      name: json['name']?.toString(),
      empId: json['emp_id']?.toString(),
      jobId: json['job'],
      department: json['department']?.toString(),
      profilePhotoUrl: json['image_url']?.toString(),
    );
  }

  Future<EmployeeProfileDetail> fetchProfile(int employeeId) async {
    return _get(
      UrlUtil.employeeProfileApi,
      employeeId,
      EmployeeProfileDetail.fromJson,
    );
  }

  Future<EmployeeContractDetail> fetchContract(int employeeId) async {
    return _get(
      UrlUtil.employeeProfileContractApi,
      employeeId,
      EmployeeContractDetail.fromJson,
    );
  }

  Future<EmployeeDocumentsDetail> fetchDocuments(int employeeId) async {
    return _get(
      UrlUtil.employeeProfileDocumentsApi,
      employeeId,
      EmployeeDocumentsDetail.fromJson,
    );
  }

  Future<EmployeeFleetDetail> fetchFleet(int employeeId) async {
    return _get(
      UrlUtil.employeeProfileFleetApi,
      employeeId,
      EmployeeFleetDetail.fromJson,
    );
  }

  Future<T> _get<T>(
    String path,
    int employeeId,
    T Function(Map<String, dynamic>) parse,
  ) async {
    final loginResponse = await _userRepo.getLoginResponse();
    final token = loginResponse?.result?.token;
    if (token == null || token.isEmpty) {
      throw Exception('Invalid token');
    }

    final url = Uri.parse('${UrlUtil.baseUrl}$path').replace(
      queryParameters: {'employee_id': '$employeeId'},
    );

    final request = http.Request('GET', url)
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      })
      ..body = jsonEncode({'employee_id': employeeId});

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode != 200) {
      throw Exception('Request failed (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw Exception('Invalid response');
    }
    final map = Map<String, dynamic>.from(decoded);
    final result = map['result'];
    if (result is Map && result['status'] == 'error') {
      throw Exception('${result['message'] ?? 'Unable to load data'}');
    }
    return parse(map);
  }
}
