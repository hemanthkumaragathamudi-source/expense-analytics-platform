import 'package:intl/intl.dart';

class CurrencyOption {
  final String code;
  final String name;
  final String symbol;
  final int decimalDigits;

  const CurrencyOption({
    required this.code,
    required this.name,
    required this.symbol,
    required this.decimalDigits,
  });

  String get displayLabel => '$code ($symbol) — $name';
}

class AppCurrency {
  AppCurrency._();

  static const String defaultCode = 'INR';
  static const String symbol = '₹';
  static const String inputPrefix = '$symbol ';

  static const List<CurrencyOption> supportedCurrencies = [
    CurrencyOption(code: 'INR', name: 'Indian Rupee', symbol: '₹', decimalDigits: 2),
    CurrencyOption(code: 'USD', name: 'US Dollar', symbol: r'$', decimalDigits: 2),
    CurrencyOption(code: 'EUR', name: 'Euro', symbol: '€', decimalDigits: 2),
    CurrencyOption(code: 'GBP', name: 'British Pound', symbol: '£', decimalDigits: 2),
    CurrencyOption(code: 'JPY', name: 'Japanese Yen', symbol: '¥', decimalDigits: 0),
    CurrencyOption(code: 'AUD', name: 'Australian Dollar', symbol: r'A$', decimalDigits: 2),
    CurrencyOption(code: 'CAD', name: 'Canadian Dollar', symbol: r'C$', decimalDigits: 2),
    CurrencyOption(code: 'CHF', name: 'Swiss Franc', symbol: 'CHF ', decimalDigits: 2),
    CurrencyOption(code: 'CNY', name: 'Chinese Yuan', symbol: '¥', decimalDigits: 2),
    CurrencyOption(code: 'HKD', name: 'Hong Kong Dollar', symbol: r'HK$', decimalDigits: 2),
    CurrencyOption(code: 'SGD', name: 'Singapore Dollar', symbol: r'S$', decimalDigits: 2),
    CurrencyOption(code: 'AED', name: 'UAE Dirham', symbol: 'AED ', decimalDigits: 2),
    CurrencyOption(code: 'SAR', name: 'Saudi Riyal', symbol: 'SAR ', decimalDigits: 2),
    CurrencyOption(code: 'KRW', name: 'South Korean Won', symbol: '₩', decimalDigits: 0),
    CurrencyOption(code: 'NZD', name: 'New Zealand Dollar', symbol: r'NZ$', decimalDigits: 2),
    CurrencyOption(code: 'SEK', name: 'Swedish Krona', symbol: 'kr ', decimalDigits: 2),
    CurrencyOption(code: 'NOK', name: 'Norwegian Krone', symbol: 'kr ', decimalDigits: 2),
    CurrencyOption(code: 'DKK', name: 'Danish Krone', symbol: 'kr ', decimalDigits: 2),
    CurrencyOption(code: 'ZAR', name: 'South African Rand', symbol: 'R ', decimalDigits: 2),
    CurrencyOption(code: 'BRL', name: 'Brazilian Real', symbol: r'R$', decimalDigits: 2),
    CurrencyOption(code: 'MXN', name: 'Mexican Peso', symbol: r'MX$', decimalDigits: 2),
    CurrencyOption(code: 'MYR', name: 'Malaysian Ringgit', symbol: 'RM', decimalDigits: 2),
    CurrencyOption(code: 'THB', name: 'Thai Baht', symbol: '฿', decimalDigits: 2),
    CurrencyOption(code: 'IDR', name: 'Indonesian Rupiah', symbol: 'Rp ', decimalDigits: 0),
    CurrencyOption(code: 'PHP', name: 'Philippine Peso', symbol: '₱', decimalDigits: 2),
    CurrencyOption(code: 'TRY', name: 'Turkish Lira', symbol: '₺', decimalDigits: 2),
  ];

  static final Map<String, CurrencyOption> _byCode = {
    for (final option in supportedCurrencies) option.code: option,
  };

  static String normalizeCode(String? code) {
    final normalized = (code ?? '').trim().toUpperCase();
    return normalized.isEmpty ? defaultCode : normalized;
  }

  static CurrencyOption? optionFor(String? code) {
    return _byCode[normalizeCode(code)];
  }

  static String symbolFor(String? code) {
    final normalized = normalizeCode(code);
    return _byCode[normalized]?.symbol ?? '$normalized ';
  }

  static String inputPrefixFor(String? code) {
    final s = symbolFor(code);
    return s.endsWith(' ') ? s : '$s ';
  }

  static int decimalDigitsFor(String? code) {
    return _byCode[normalizeCode(code)]?.decimalDigits ?? 2;
  }

  static String format(
    num amount, {
    String currency = defaultCode,
    int? decimalDigits,
  }) {
    final digits = decimalDigits ?? decimalDigitsFor(currency);
    final isNegative = amount < 0;
    final absAmount = amount.abs();
    final formatter = NumberFormat.decimalPattern('en_US')
      ..minimumFractionDigits = digits
      ..maximumFractionDigits = digits;
    final prefix = isNegative ? '-' : '';
    return '$prefix${symbolFor(currency)}${formatter.format(absAmount)}';
  }

  static String formatSigned(
    num amount, {
    required bool isIncome,
    String currency = defaultCode,
    int? decimalDigits,
  }) {
    final digits = decimalDigits ?? decimalDigitsFor(currency);
    final sign = isIncome ? '+' : '-';
    final formatter = NumberFormat.decimalPattern('en_US')
      ..minimumFractionDigits = digits
      ..maximumFractionDigits = digits;
    return '$sign${symbolFor(currency)}${formatter.format(amount.abs())}';
  }

  /// Preserves multi-currency insight and summary strings returned by the backend.
  static String normalizeDisplayText(String text) => text;
}
