part of 'certificates_cubit.dart';

enum CertificatesStatus { loading, success, failure }

class CertificatesState {
  const CertificatesState({
    this.status = CertificatesStatus.loading,
    this.certificates = const [],
    this.failure,
  });

  final CertificatesStatus status;
  final List<CertificateModel> certificates;
  final Failure? failure;
}
