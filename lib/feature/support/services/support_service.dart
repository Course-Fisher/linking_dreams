import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class SupportService {
  /// `GET /faqs` — public.
  Future<Result<List<FaqModel>>> fetchFaqs();

  /// `GET /settings/contact` — public.
  Future<Result<ContactInfoModel>> fetchContact();
}
