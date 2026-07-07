import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:linking_dreams/feature/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<HomeCubit>(
      create: (_) => locator<HomeCubit>()..loadDashboard(),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  @override
  Widget build(BuildContext context) {
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Home')),
      onPullToRefresh: () => context.read<HomeCubit>().loadDashboard(),
      isScreenScrollable: true,
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.showSnackBar('Primary FAB tapped 🎨'),
        child: const Icon(Icons.palette_outlined),
      ),
      body: BlocBuilder<HomeCubit, HomeState>(
        builder: (context, state) {
          switch (state.status) {
            case HomeStatus.initial:
            case HomeStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case HomeStatus.failure:
              return AppErrorView(
                failure: state.failure!,
                onRetry: () => context.read<HomeCubit>().loadDashboard(),
              );
            case HomeStatus.success:
              return HomeDashboardView(data: state.data!);
          }
        },
      ),
    );
  }
}
