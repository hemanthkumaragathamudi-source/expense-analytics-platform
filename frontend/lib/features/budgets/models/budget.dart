class Budget {
  final int id;
  final int userId;
  final int categoryId;
  final double amount;
  final String currency;
  final int month;
  final int year;

  Budget({
    required this.id,
    required this.userId,
    required this.categoryId,
    required this.amount,
    this.currency = 'INR',
    required this.month,
    required this.year,
  });

  factory Budget.fromJson(Map<String, dynamic> json) {
    return Budget(
      id: json['id'] as int,
      userId: json['user_id'] as int,
      categoryId: json['category_id'] as int,
      amount: (json['amount'] as num).toDouble(),
      currency: (json['currency'] as String? ?? 'INR').toUpperCase(),
      month: json['month'] as int,
      year: json['year'] as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'category_id': categoryId,
      'amount': amount,
      'currency': currency,
      'month': month,
      'year': year,
    };
  }
}
