import 'package:el_race/ui/presentation/Email%20Approval/Approval.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, List<dynamic>> _lists() => <String, List<dynamic>>{
      'hr': [
        {'id': 107, 'name': 'HR 107'},
        {'id': 108, 'name': 'HR 108'},
      ],
      'rfq': [
        {'id': 55, 'name': 'RFQ 55'},
      ],
      'invoice': [
        {'id': '107', 'name': 'INV 107'},
      ],
      'petty_cash': <dynamic>[],
      'it_request': [
        {'id': 107, 'name': 'IT 107'},
        {'id': 106, 'name': 'IT 106'},
      ],
    };

List<Object?> _ids(List<dynamic> items) =>
    items.map((e) => (e as Map)['id']).toList();

void main() {
  group('removeWaitingRecord', () {
    test('removing IT record 107 keeps HR and Invoice records with id 107', () {
      final result = removeWaitingRecord(
        _lists(),
        '107',
        categoryKey: 'it_request',
      );

      expect(_ids(result['it_request']!), [106]);
      expect(_ids(result['hr']!), [107, 108]);
      expect(_ids(result['invoice']!), ['107']);
      expect(_ids(result['rfq']!), [55]);
    });

    test('removing HR record 107 keeps the IT and Invoice records', () {
      final result = removeWaitingRecord(_lists(), '107', categoryKey: 'hr');

      expect(_ids(result['hr']!), [108]);
      expect(_ids(result['it_request']!), [107, 106]);
      expect(_ids(result['invoice']!), ['107']);
    });

    test('removing Invoice record 107 keeps HR and IT records', () {
      final result = removeWaitingRecord(
        _lists(),
        '107',
        categoryKey: 'invoice',
      );

      expect(_ids(result['invoice']!), isEmpty);
      expect(_ids(result['hr']!), [107, 108]);
      expect(_ids(result['it_request']!), [107, 106]);
    });

    test('ids match by their string form (int vs String)', () {
      final result = removeWaitingRecord(
        _lists(),
        '107',
        categoryKey: 'invoice',
      );

      expect(_ids(result['invoice']!), isEmpty);
    });

    test('an id that is not in the category changes nothing', () {
      final result = removeWaitingRecord(
        _lists(),
        '999',
        categoryKey: 'it_request',
      );

      expect(_ids(result['it_request']!), [107, 106]);
      expect(_ids(result['hr']!), [107, 108]);
    });

    test('an unknown category removes nothing (the reload reconciles)', () {
      final result = removeWaitingRecord(_lists(), '107', categoryKey: 'all');

      expect(_ids(result['hr']!), [107, 108]);
      expect(_ids(result['it_request']!), [107, 106]);
      expect(_ids(result['invoice']!), ['107']);
    });

    test('a missing category removes nothing', () {
      final result = removeWaitingRecord(_lists(), '107');

      expect(_ids(result['hr']!), [107, 108]);
      expect(_ids(result['invoice']!), ['107']);
      expect(_ids(result['it_request']!), [107, 106]);
      expect(_ids(result['rfq']!), [55]);
    });

    test('sign_document and other non-list categories remove nothing', () {
      for (final key in ['sign_document', 'all', '', 'IT_REQUEST']) {
        final result = removeWaitingRecord(_lists(), '107', categoryKey: key);

        expect(_ids(result['it_request']!), [107, 106], reason: key);
        expect(_ids(result['hr']!), [107, 108], reason: key);
      }
    });

    test('non-map entries are kept and inputs are not mutated', () {
      final input = <String, List<dynamic>>{
        'hr': [
          'odd entry',
          {'id': 1},
        ],
      };

      final result = removeWaitingRecord(input, '1', categoryKey: 'hr');

      expect(result['hr'], ['odd entry']);
      expect(input['hr'], hasLength(2));
    });

    test('every input category is present in the result', () {
      final result = removeWaitingRecord(
        _lists(),
        '107',
        categoryKey: 'it_request',
      );

      expect(
        result.keys.toSet(),
        {'hr', 'rfq', 'invoice', 'petty_cash', 'it_request'},
      );
    });
  });
}
