part of 'resources_cubit.dart';

enum ResourcesStatus { loading, success, failure }

class ResourcesState {
  const ResourcesState({
    this.status = ResourcesStatus.loading,
    this.resources = const [],
    this.failure,
  });

  final ResourcesStatus status;
  final List<ResourceModel> resources;
  final Failure? failure;
}
