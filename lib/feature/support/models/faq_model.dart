/// One entry of `GET /faqs`. Parsed leniently — the question/answer keys
/// have a few plausible spellings and `category` is optional.
class FaqModel {
  const FaqModel({
    required this.id,
    required this.question,
    required this.answer,
    this.category,
    this.order,
  });

  final int id;
  final String question;
  final String answer;
  final String? category;
  final int? order;

  factory FaqModel.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return FaqModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      question: (json['question'] ?? json['title'] ?? '').toString().trim(),
      answer: (json['answer'] ?? json['body'] ?? json['content'] ?? '')
          .toString()
          .trim(),
      category: switch (category) {
        final String s when s.trim().isNotEmpty => s.trim(),
        final Map<dynamic, dynamic> m =>
          (m['title'] ?? m['name'])?.toString().trim(),
        _ => null,
      },
      order: (json['order'] as num?)?.toInt(),
    );
  }
}
