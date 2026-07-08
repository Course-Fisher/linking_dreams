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
      appBar: AppBar(
        title: const Text('Home'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => locator<AuthCubit>().signOut(),
          ),
        ],
      ),
      onPullToRefresh: () => context.read<HomeCubit>().loadDashboard(),
      isScreenScrollable: true,
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.showSnackBar('Primary FAB tapped 🎨'),
        child: const Icon(Icons.palette_outlined),
      ),
      body: BlocConsumer<HomeCubit, HomeState>(
        listenWhen: (previous, current) => previous.status != current.status,
        listener: (context, state) {
          // Surface refresh failures as a snackbar (the full-page error view
          // below only shows on a cold load when there's no data to keep).
          if (state.status == HomeStatus.failure &&
              state.data != null &&
              state.failure != null) {
            context.showSnackBar(state.failure!.displayMessage, isError: true);
          }
        },
        builder: (context, state) {
          // Once we have data, keep it on screen through refreshes and errors.
          if (state.data != null) {
            return HomeDashboardView(data: state.data!);
          }
          if (state.status == HomeStatus.failure) {
            return AppErrorView(
              failure: state.failure!,
              onRetry: () => context.read<HomeCubit>().loadDashboard(),
            );
          }
          return const Center(child: CircularProgressIndicator());
        },
      ),
    );
  }
}
