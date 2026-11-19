import '../../../core/index.dart';
import '../models/index.dart';

abstract interface class SupportService {
  /// `GET /faqs` — public.
  Future<Result<List<FaqModel>>> fetchFaqs();

  /// `GET /settings/contact` — public.
  Future<Result<ContactInfoModel>> fetchContact();

  /// `GET /customer-care` — public. Active contacts only, already in display
  /// order; `[]` when none are configured.
  Future<Result<List<CustomerCareContactModel>>> fetchCustomerCare();
}
