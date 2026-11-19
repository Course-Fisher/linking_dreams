import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:course_fisher/feature/course/index.dart';

import '../../../../core/index.dart';

class ResourcesScreen extends StatelessWidget {
  const ResourcesScreen({super.key, required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ResourcesCubit>(
      create: (_) => locator<ResourcesCubit>()..load(courseId),
      child: const _ResourcesView(),
    );
  }
}

class _ResourcesView extends StatelessWidget {
  const _ResourcesView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ResourcesCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Resources')),
      isScreenScrollable: true,
      onPullToRefresh: cubit.retry,
      body: BlocBuilder<ResourcesCubit, ResourcesState>(
        builder: (context, state) {
          switch (state.status) {
            case ResourcesStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case ResourcesStatus.failure:
              return AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              );
            case ResourcesStatus.success:
              if (state.resources.isEmpty) {
                return ScrollableStateBody(
                  child: Text(
                    'No resources yet.',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: state.resources.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) =>
                    ResourceTile(resource: state.resources[index]),
              );
          }
        },
      ),
    );
  }
}
