from dataclasses import dataclass
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from typing import Dict, List


DEFAULT_CURRENCY = "INR"


@dataclass(frozen=True)
class CurrencySpec:
    code: str
    name: str
    symbol: str
    decimal_digits: int = 2


SUPPORTED_CURRENCIES: Dict[str, CurrencySpec] = {
    "INR": CurrencySpec("INR", "Indian Rupee", "₹", 2),
    "USD": CurrencySpec("USD", "US Dollar", "$", 2),
    "EUR": CurrencySpec("EUR", "Euro", "€", 2),
    "GBP": CurrencySpec("GBP", "British Pound", "£", 2),
    "JPY": CurrencySpec("JPY", "Japanese Yen", "¥", 0),
    "CAD": CurrencySpec("CAD", "Canadian Dollar", "CA$", 2),
    "AUD": CurrencySpec("AUD", "Australian Dollar", "A$", 2),
    "CHF": CurrencySpec("CHF", "Swiss Franc", "CHF", 2),
    "SGD": CurrencySpec("SGD", "Singapore Dollar", "S$", 2),
    "CNY": CurrencySpec("CNY", "Chinese Yuan", "CN¥", 2),
    "AED": CurrencySpec("AED", "UAE Dirham", "AED", 2),
    "HKD": CurrencySpec("HKD", "Hong Kong Dollar", "HK$", 2),
    "NZD": CurrencySpec("NZD", "New Zealand Dollar", "NZ$", 2),
    "SEK": CurrencySpec("SEK", "Swedish Krona", "kr", 2),
    "NOK": CurrencySpec("NOK", "Norwegian Krone", "kr", 2),
    "DKK": CurrencySpec("DKK", "Danish Krone", "kr", 2),
    "PLN": CurrencySpec("PLN", "Polish Zloty", "zł", 2),
    "ZAR": CurrencySpec("ZAR", "South African Rand", "R", 2),
    "MXN": CurrencySpec("MXN", "Mexican Peso", "MX$", 2),
    "BRL": CurrencySpec("BRL", "Brazilian Real", "R$", 2),
    "KRW": CurrencySpec("KRW", "South Korean Won", "₩", 0),
    "THB": CurrencySpec("THB", "Thai Baht", "฿", 2),
    "MYR": CurrencySpec("MYR", "Malaysian Ringgit", "RM", 2),
    "IDR": CurrencySpec("IDR", "Indonesian Rupiah", "Rp", 2),
    "PHP": CurrencySpec("PHP", "Philippine Peso", "₱", 2),
    "TRY": CurrencySpec("TRY", "Turkish Lira", "₺", 2),
}


def list_supported_currencies() -> List[CurrencySpec]:
    """Return all supported currencies ordered by ISO 4217 code."""
    return [SUPPORTED_CURRENCIES[code] for code in sorted(SUPPORTED_CURRENCIES.keys())]


def validate_currency_code(raw_code: object) -> str:
    """Validate and normalize an ISO 4217 currency code to uppercase."""
    if not isinstance(raw_code, str):
        raise ValueError("Currency code must be a valid 3-letter ISO 4217 string")
    normalized = raw_code.strip().upper()
    if len(normalized) != 3 or not normalized.isascii() or not normalized.isalpha():
        raise ValueError(f"Invalid currency code '{raw_code}'. Expected a 3-letter ISO 4217 code.")
    if normalized not in SUPPORTED_CURRENCIES:
        raise ValueError(f"Unsupported currency code '{normalized}'.")
    return normalized


def get_currency_spec(code: str) -> CurrencySpec:
    normalized = validate_currency_code(code)
    return SUPPORTED_CURRENCIES[normalized]


def get_currency_decimal_digits(code: str) -> int:
    return get_currency_spec(code).decimal_digits


def quantize_monetary(amount: Decimal | float | int | str, currency: str) -> Decimal:
    """Quantize a monetary amount to the target currency's minor-unit precision."""
    digits = get_currency_decimal_digits(currency)
    try:
        dec = amount if isinstance(amount, Decimal) else Decimal(str(amount))
    except (InvalidOperation, ValueError) as exc:
        raise ValueError("Invalid monetary amount") from exc

    if not dec.is_finite():
        raise ValueError("Monetary amount must be finite")

    quantum = Decimal(1) if digits == 0 else Decimal(10) ** (-digits)
    return dec.quantize(quantum, rounding=ROUND_HALF_UP)


def to_minor_units(amount: Decimal | float | int | str, currency: str) -> int:
    """Convert a monetary amount to exact integer minor units for the given currency."""
    digits = get_currency_decimal_digits(currency)
    quantized = quantize_monetary(amount, currency)
    scale = Decimal(10) ** digits
    return int((quantized * scale).to_integral_value(rounding=ROUND_HALF_UP))
