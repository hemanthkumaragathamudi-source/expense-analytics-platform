class User {
  final int id;
  final String username;
  final String email;
  final String displayCurrency;
  final String? reportingCurrency;

  User({
    required this.id,
    required this.username,
    required this.email,
    this.displayCurrency = 'INR',
    this.reportingCurrency,
  });

  String get effectiveReportingCurrency => reportingCurrency ?? displayCurrency;

  factory User.fromJson(Map<String, dynamic> json) {
    final displayRaw = (json['display_currency'] as String? ?? 'INR').trim().toUpperCase();
    final reportingRaw = (json['reporting_currency'] as String?)?.trim().toUpperCase();
    return User(
      id: json['id'] as int,
      username: json['username'] as String,
      email: json['email'] as String,
      displayCurrency: displayRaw.isEmpty ? 'INR' : displayRaw,
      reportingCurrency: reportingRaw != null && reportingRaw.isNotEmpty ? reportingRaw : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'display_currency': displayCurrency,
      'reporting_currency': reportingCurrency,
    };
  }
}
