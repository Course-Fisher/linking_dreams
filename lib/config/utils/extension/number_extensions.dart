extension DoubleFormatting on double {
  /// Compact turnover notation: 12.34 K / 1.20 L / 3.40 Cr / 1.00 Ar.
  String formatTurnOverNotation() {
    final double absValue = abs();
    String suffix;
    double formattedNumber;

    if (absValue >= 1000000000) {
      formattedNumber = absValue / 1000000000;
      suffix = ' Ar';
    } else if (absValue >= 10000000) {
      formattedNumber = absValue / 10000000;
      suffix = ' Cr';
    } else if (absValue >= 100000) {
      formattedNumber = absValue / 100000;
      suffix = ' L';
    } else if (absValue >= 1000) {
      formattedNumber = absValue / 1000;
      suffix = ' K';
    } else {
      return toStringAsFixed(2);
    }

    return '${this < 0 ? '-' : ''}${_truncateTo2Decimal(formattedNumber)}$suffix';
  }

  String _truncateTo2Decimal(double value) {
    final truncated = (value * 100).truncateToDouble() / 100;
    return truncated.toStringAsFixed(2);
  }
}

extension NullableDoubleFormatting on double? {
  String formatTurnOverNotation() {
    if (this == null) return '-';
    return this!.formatTurnOverNotation();
  }
}

extension NumberStringFormatting on String? {
  String formatTurnOverNotation() {
    if (this == null || this!.isEmpty) return '-';
    try {
      final value = double.parse(this!.replaceAll(',', '').trim());
      return value.formatTurnOverNotation();
    } catch (e) {
      return this!;
    }
  }
}
