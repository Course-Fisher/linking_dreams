extension IterableExtensions<T> on Iterable<T> {
  /// Maximum value produced by [selector] across the elements (0 if empty).
  double maxBy(double Function(T element) selector) {
    if (isEmpty) return 0.0;
    double? maxValue;
    for (final element in this) {
      final value = selector(element);
      if (maxValue == null || value > maxValue) maxValue = value;
    }
    return maxValue!;
  }

  /// Minimum value produced by [selector] across the elements (0 if empty).
  double minBy(double Function(T element) selector) {
    if (isEmpty) return 0.0;
    double? minValue;
    for (final element in this) {
      final value = selector(element);
      if (minValue == null || value < minValue) minValue = value;
    }
    return minValue!;
  }
}
