part of 'support_cubit.dart';

enum SupportStatus { loading, success, failure }

class SupportState {
  const SupportState({
    this.status = SupportStatus.loading,
    this.faqs = const [],
    this.contact,
    this.failure,
  });

  final SupportStatus status;
  final List<FaqModel> faqs;
  final ContactInfoModel? contact;
  final Failure? failure;

  /// FAQs grouped by category, in first-seen order. Uncategorised ones land
  /// under an empty key and are drawn without a heading.
  Map<String, List<FaqModel>> get faqsByCategory {
    final groups = <String, List<FaqModel>>{};
    for (final faq in faqs) {
      groups.putIfAbsent(faq.category ?? '', () => []).add(faq);
    }
    return groups;
  }
}
