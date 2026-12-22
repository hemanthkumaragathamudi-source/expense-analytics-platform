import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:etracker/features/historical_import/services/historical_import_adapter.dart';

void main() {
  const adapter = HistoricalImportAdapter();

  group('HistoricalImportAdapter', () {
    test('parses full valid JSON with categories, budgets, and transactions', () {
      final jsonStr = jsonEncode({
        'default_currency': 'INR',
        'categories': [
          {'name': 'Groceries', 'type': 'EXPENSE'},
          {'name': 'Salary', 'type': 'INCOME'},
        ],
        'budgets': [
          {
            'category_name': 'Groceries',
            'amount': 500.0,
            'month': 10,
            'year': 2023,
          }
        ],
        'transactions': [
          {
            'date': '2023-10-15',
            'amount': 45.50,
            'transaction_type': 'EXPENSE',
            'category_name': 'Groceries',
            'payment_method_name': 'Credit Card',
            'description': 'Weekly food',
            'notes': 'Trader Joes',
          },
          {
            'date': '2023-10-01',
            'amount': 3000.0,
            'transaction_type': 'INCOME',
            'category_name': 'Salary',
          }
        ],
      });

      final preview = adapter.processJson(
        jsonStr,
        fileName: 'backup.json',
        fileSizeBytes: 1024,
      );

      expect(preview.fileName, 'backup.json');
      expect(preview.categoriesCount, 2);
      expect(preview.expenseCategoriesCount, 1);
      expect(preview.incomeCategoriesCount, 1);
      expect(preview.budgetsCount, 1);
      expect(preview.transactionsCount, 2);
      expect(preview.expenseTransactionsCount, 1);
      expect(preview.incomeTransactionsCount, 1);
      expect(preview.totalExpenseAmount, 45.50);
      expect(preview.totalIncomeAmount, 3000.0);
      expect(preview.earliestTransactionDate, DateTime(2023, 10, 1));
      expect(preview.latestTransactionDate, DateTime(2023, 10, 15));
      expect(preview.clientWarnings, isEmpty);

      // Verify payload matches backend schema
      final payload = preview.adaptedPayload;
      expect(payload.containsKey('users'), isFalse);
      expect(payload.containsKey('payment_methods'), isFalse);
      expect(payload['categories'], hasLength(2));
      expect(payload['budgets'], hasLength(1));
      expect(payload['transactions'], hasLength(2));
    });

    test('adapts legacy template structure by excluding users and payment_methods and stripping username', () {
      final jsonStr = jsonEncode({
        'users': [
          {
            'username': 'old_user',
            'email': 'old@example.com',
          }
        ],
        'payment_methods': [
          {'name': 'Credit Card'},
          {'name': 'Cash'},
        ],
        'categories': [
          {
            'username': 'old_user',
            'name': 'Utilities',
            'type': 'EXPENSE',
          }
        ],
        'budgets': [
          {
            'username': 'old_user',
            'category_name': 'Utilities',
            'amount': 150.0,
            'month': 5,
            'year': 2024,
          }
        ],
        'transactions': [
          {
            'username': 'old_user',
            'category_name': 'Utilities',
            'payment_method_name': 'Credit Card',
            'date': '2024-05-10',
            'amount': 85.20,
            'transaction_type': 'EXPENSE',
          }
        ],
      });

      final preview = adapter.processJson(
        jsonStr,
        fileName: 'legacy_template.json',
        fileSizeBytes: 2048,
      );

      // Check warnings include exclusion notes
      expect(preview.clientWarnings.any((w) => w.contains("'users'")), isTrue);
      expect(preview.clientWarnings.any((w) => w.contains("'payment_methods'")), isTrue);

      // Verify payload excludes users and payment_methods
      final payload = preview.adaptedPayload;
      expect(payload.containsKey('users'), isFalse);
      expect(payload.containsKey('payment_methods'), isFalse);

      // Verify username is stripped from category, budget, and transaction
      final cat = (payload['categories'] as List).first as Map<String, dynamic>;
      expect(cat.containsKey('username'), isFalse);
      expect(cat['name'], 'Utilities');

      final budget = (payload['budgets'] as List).first as Map<String, dynamic>;
      expect(budget.containsKey('username'), isFalse);
      expect(budget['category_name'], 'Utilities');

      final tx = (payload['transactions'] as List).first as Map<String, dynamic>;
      expect(tx.containsKey('username'), isFalse);
      expect(tx['category_name'], 'Utilities');
      expect(tx['amount'], 85.20);
    });

    test('throws on empty JSON string', () {
      expect(
        () => adapter.processJson('   ', fileName: 'empty.json', fileSizeBytes: 0),
        throwsA(isA<HistoricalImportValidationException>().having(
          (e) => e.message,
          'message',
          contains('empty'),
        )),
      );
    });

    test('throws concise formatted message on malformed JSON without internal exception prefix', () {
      const malformedMultiline = '{\n  "categories": [\n    {"name": "BrokenJson';

      expect(
        () => adapter.processJson(
          malformedMultiline,
          fileName: 'bad.json',
          fileSizeBytes: malformedMultiline.length,
        ),
        throwsA(
          isA<HistoricalImportValidationException>().having(
            (e) => e.message,
            'message',
            allOf(
              startsWith('Invalid JSON format:'),
              contains('Unterminated string'),
              contains('(line 3, character 25)'),
              isNot(contains('FormatException')),
              isNot(contains('FormatUnterminated')),
              isNot(contains('\n')),
            ),
          ),
        ),
      );
    });

    test('throws when JSON root is not an object', () {
      expect(
        () => adapter.processJson('[1, 2, 3]', fileName: 'array.json', fileSizeBytes: 10),
        throwsA(isA<HistoricalImportValidationException>().having(
          (e) => e.message,
          'message',
          contains('Root must be a JSON object'),
        )),
      );
    });

    test('throws when category has invalid type', () {
      final jsonStr = jsonEncode({
        'categories': [
          {'name': 'Food', 'type': 'UNKNOWN'}
        ]
      });

      expect(
        () => adapter.processJson(jsonStr, fileName: 'test.json', fileSizeBytes: 100),
        throwsA(isA<HistoricalImportValidationException>().having(
          (e) => e.message,
          'message',
          contains("invalid type 'UNKNOWN'"),
        )),
      );
    });

    test('throws when budget has non-positive amount or invalid month', () {
      final jsonBadAmount = jsonEncode({
        'budgets': [
          {'category_name': 'Food', 'amount': -10.0, 'month': 5, 'year': 2024}
        ]
      });

      expect(
        () => adapter.processJson(jsonBadAmount, fileName: 'test.json', fileSizeBytes: 100),
        throwsA(isA<HistoricalImportValidationException>().having(
          (e) => e.message,
          'message',
          contains('non-positive amount'),
        )),
      );

      final jsonBadMonth = jsonEncode({
        'budgets': [
          {'category_name': 'Food', 'amount': 100.0, 'month': 13, 'year': 2024}
        ]
      });

      expect(
        () => adapter.processJson(jsonBadMonth, fileName: 'test.json', fileSizeBytes: 100),
        throwsA(isA<HistoricalImportValidationException>().having(
          (e) => e.message,
          'message',
          contains('invalid \'month\' (13)'),
        )),
      );
    });

    test('throws when transaction has invalid date format', () {
      for (final malformedDate in ['not-a-date', '2024-1-5', '2024/10/15', '2024-10-15T12:00:00']) {
        final jsonBadDate = jsonEncode({
          'transactions': [
            {
              'date': malformedDate,
              'amount': 25.0,
              'category_name': 'Food',
              'transaction_type': 'EXPENSE',
            }
          ]
        });

        expect(
          () => adapter.processJson(jsonBadDate, fileName: 'test.json', fileSizeBytes: 100),
          throwsA(isA<HistoricalImportValidationException>().having(
            (e) => e.message,
            'message',
            contains("invalid date '$malformedDate'"),
          )),
        );
      }
    });

    test('accepts valid leap date 2024-02-29 without altering it', () {
      final jsonStr = jsonEncode({
        'transactions': [
          {
            'date': '2024-02-29',
            'amount': 12.50,
            'category_name': 'Food',
            'transaction_type': 'EXPENSE',
          }
        ]
      });

      final preview = adapter.processJson(jsonStr, fileName: 'leap.json', fileSizeBytes: 100);
      expect(preview.transactionsCount, 1);
      expect(preview.earliestTransactionDate, DateTime(2024, 2, 29));
      final tx = (preview.adaptedPayload['transactions'] as List).first as Map<String, dynamic>;
      expect(tx['date'], '2024-02-29');
    });

    test('rejects invalid calendar dates (2023-02-29, 2024-02-30, 2024-13-01)', () {
      for (final invalidDate in ['2023-02-29', '2024-02-30', '2024-13-01', '2024-00-10', '2024-04-31']) {
        final jsonStr = jsonEncode({
          'transactions': [
            {
              'date': invalidDate,
              'amount': 25.0,
              'category_name': 'Food',
              'transaction_type': 'EXPENSE',
            }
          ]
        });

        expect(
          () => adapter.processJson(jsonStr, fileName: 'invalid_cal.json', fileSizeBytes: 100),
          throwsA(isA<HistoricalImportValidationException>().having(
            (e) => e.message,
            'message',
            contains(invalidDate),
          )),
        );
      }
    });

    test('rejects transaction and budget amounts less than 0.01 after rounding (0.004)', () {
      final txSubCentJson = jsonEncode({
        'transactions': [
          {
            'date': '2024-10-15',
            'amount': 0.004,
            'category_name': 'Food',
            'transaction_type': 'EXPENSE',
          }
        ]
      });

      expect(
        () => adapter.processJson(txSubCentJson, fileName: 'subcent.json', fileSizeBytes: 100),
        throwsA(isA<HistoricalImportValidationException>().having(
          (e) => e.message,
          'message',
          contains('at least 0.01 after rounding to two decimal places'),
        )),
      );

      final budgetSubCentJson = jsonEncode({
        'budgets': [
          {
            'category_name': 'Food',
            'amount': 0.004,
            'month': 10,
            'year': 2024,
          }
        ]
      });

      expect(
        () => adapter.processJson(budgetSubCentJson, fileName: 'subcent_budget.json', fileSizeBytes: 100),
        throwsA(isA<HistoricalImportValidationException>().having(
          (e) => e.message,
          'message',
          contains('at least 0.01 after rounding to two decimal places'),
        )),
      );
    });

    test('accepts minimum valid 0.01 and half-up 0.005 amounts for budgets and transactions', () {
      final jsonStr = jsonEncode({
        'budgets': [
          {'category_name': 'Food', 'amount': 0.01, 'month': 10, 'year': 2024},
        ],
        'transactions': [
          {
            'date': '2024-10-15',
            'amount': 0.01,
            'category_name': 'Food',
            'transaction_type': 'EXPENSE',
          },
          {
            'date': '2024-10-16',
            'amount': 0.005,
            'category_name': 'Food',
            'transaction_type': 'EXPENSE',
          }
        ]
      });

      final preview = adapter.processJson(jsonStr, fileName: 'min_valid.json', fileSizeBytes: 150);
      expect(preview.budgetsCount, 1);
      expect(preview.transactionsCount, 2);
      expect((preview.adaptedPayload['budgets'] as List).first['amount'], 0.01);
      expect((preview.adaptedPayload['transactions'] as List).first['amount'], 0.01);
    });

    test('supports same category name under EXPENSE and INCOME', () {
      final jsonStr = jsonEncode({
        'categories': [
          {'name': 'Freelance', 'type': 'EXPENSE'},
          {'name': 'Freelance', 'type': 'INCOME'},
        ]
      });

      final preview = adapter.processJson(jsonStr, fileName: 'test.json', fileSizeBytes: 100);
      expect(preview.categoriesCount, 2);
      expect(preview.expenseCategoriesCount, 1);
      expect(preview.incomeCategoriesCount, 1);
    });

    test('groups totals per currency and warns on mixed currencies', () {
      final jsonStr = jsonEncode({
        'categories': [
          {'name': 'Travel', 'type': 'EXPENSE'},
          {'name': 'Salary', 'type': 'INCOME'},
        ],
        'budgets': [
          {'category_name': 'Travel', 'amount': 500.0, 'currency': 'USD', 'month': 3, 'year': 2025},
        ],
        'transactions': [
          {
            'date': '2025-03-01',
            'amount': 120.0,
            'currency': 'USD',
            'category_name': 'Travel',
            'transaction_type': 'EXPENSE',
          },
          {
            'date': '2025-03-02',
            'amount': 8000.0,
            'currency': 'INR',
            'category_name': 'Travel',
            'transaction_type': 'EXPENSE',
          },
          {
            'date': '2025-03-05',
            'amount': 2000.0,
            'currency': 'EUR',
            'category_name': 'Salary',
            'transaction_type': 'INCOME',
          },
        ],
      });

      final preview = adapter.processJson(jsonStr, fileName: 'mixed.json', fileSizeBytes: 300);
      expect(preview.hasMixedCurrencies, isTrue);
      expect(preview.requiresCurrencyConfirmation, isFalse);
      expect(preview.currenciesPresent, ['EUR', 'INR', 'USD']);
      expect(preview.expenseTotalsByCurrency, {'USD': 120.0, 'INR': 8000.0});
      expect(preview.incomeTotalsByCurrency, {'EUR': 2000.0});
      expect(preview.budgetTotalsByCurrency, {'USD': 500.0});
      expect(preview.clientWarnings.any((w) => w.contains('Mixed currencies detected')), isTrue);
    });

    test('flags legacy records without currency for explicit user confirmation', () {
      final jsonStr = jsonEncode({
        'transactions': [
          {
            'date': '2025-03-01',
            'amount': 50.0,
            'category_name': 'Food',
            'transaction_type': 'EXPENSE',
          },
        ],
      });

      final preview = adapter.processJson(jsonStr, fileName: 'legacy.json', fileSizeBytes: 120);
      expect(preview.requiresCurrencyConfirmation, isTrue);
      expect(preview.missingCurrencyRecordsCount, 1);
      expect(
        preview.clientWarnings.any((w) => w.contains('Explicit confirmation is required')),
        isTrue,
      );
    });

    test('rejects unsupported currency codes cleanly', () {
      final jsonStr = jsonEncode({
        'transactions': [
          {
            'date': '2025-03-01',
            'amount': 50.0,
            'currency': 'ZZZ',
            'category_name': 'Food',
            'transaction_type': 'EXPENSE',
          },
        ],
      });

      expect(
        () => adapter.processJson(jsonStr, fileName: 'bad_cur.json', fileSizeBytes: 120),
        throwsA(isA<HistoricalImportValidationException>()),
      );
    });
  });
}

