import '../../../core/index.dart';
import '../models/index.dart';
import 'support_service.dart';

class SupportServiceImpl implements SupportService {
  const SupportServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<FaqModel>>> fetchFaqs() {
    return _apiClient.get<List<FaqModel>>(
      ApiEndpoints.faqs,
      parser: (json) {
        final faqs = parseJsonList(
          json,
          FaqModel.fromJson,
        ).where((f) => f.question.isNotEmpty).toList();
        // Admin order when sent; otherwise as returned.
        if (faqs.any((f) => f.order != null)) {
          faqs.sort((a, b) => (a.order ?? 0).compareTo(b.order ?? 0));
        }
        return faqs;
      },
    );
  }

  @override
  Future<Result<ContactInfoModel>> fetchContact() {
    return _apiClient.get<ContactInfoModel>(
      ApiEndpoints.settingsContact,
      parser: (json) => ContactInfoModel.fromJson(json as Map<String, dynamic>),
    );
  }
}
