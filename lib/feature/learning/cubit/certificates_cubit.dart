import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'certificates_state.dart';

/// Drives the Certificates screen: `GET /certificates`, newest first.
class CertificatesCubit extends AppCubit<CertificatesState> {
  CertificatesCubit(this._service) : super(const CertificatesState());

  final LearningService _service;

  Future<void> load() async {
    emit(const CertificatesState(status: CertificatesStatus.loading));
    final result = await _service.fetchCertificates();
    if (isClosed) return;
    safeEmit(
      result.when(
        success: (certificates) {
          final sorted = [...certificates]
            ..sort((a, b) {
              final aAt = a.issuedAt, bAt = b.issuedAt;
              if (aAt != null && bAt != null) return bAt.compareTo(aAt);
              return b.id.compareTo(a.id);
            });
          return CertificatesState(
            status: CertificatesStatus.success,
            certificates: sorted,
          );
        },
        failure: (failure) => CertificatesState(
          status: CertificatesStatus.failure,
          failure: failure,
        ),
      ),
    );
  }
}
