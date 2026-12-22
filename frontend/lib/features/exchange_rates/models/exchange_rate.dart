class ExchangeRateRecord {
  final int id;
  final int? userId;
  final String baseCurrency;
  final String quoteCurrency;
  final double rate;
  final DateTime rateDate;
  final String source;

  const ExchangeRateRecord({
    required this.id,
    this.userId,
    required this.baseCurrency,
    required this.quoteCurrency,
    required this.rate,
    required this.rateDate,
    required this.source,
  });

  bool get isManual => userId != null || source == 'manual';

  factory ExchangeRateRecord.fromJson(Map<String, dynamic> json) {
    return ExchangeRateRecord(
      id: (json['id'] as num).toInt(),
      userId: (json['user_id'] as num?)?.toInt(),
      baseCurrency: (json['base_currency'] as String? ?? 'INR').toUpperCase(),
      quoteCurrency: (json['quote_currency'] as String? ?? 'INR').toUpperCase(),
      rate: (json['rate'] as num).toDouble(),
      rateDate: DateTime.parse(json['rate_date'] as String),
      source: json['source'] as String? ?? 'unknown',
    );
  }
}
