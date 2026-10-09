import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'support_state.dart';

/// Loads the Help & support page: FAQs and contact channels, fetched together
/// and failing independently — a missing contact block still leaves the FAQs
/// readable, and vice versa.
class SupportCubit extends AppCubit<SupportState> {
  SupportCubit(this._service) : super(const SupportState());

  final SupportService _service;

  Future<void> load() async {
    emit(const SupportState(status: SupportStatus.loading));
    final faqsFuture = _service.fetchFaqs();
    final contactFuture = _service.fetchContact();
    final faqs = await faqsFuture;
    final contact = await contactFuture;
    if (isClosed) return;
    // Both failing is the only failure the screen shows as such.
    if (faqs.isFailure && contact.isFailure) {
      safeEmit(
        SupportState(
          status: SupportStatus.failure,
          failure: (faqs as ResultFailure<List<FaqModel>>).failure,
        ),
      );
      return;
    }
    safeEmit(
      SupportState(
        status: SupportStatus.success,
        faqs: faqs.dataOrNull ?? const [],
        contact: contact.dataOrNull,
      ),
    );
  }
}
