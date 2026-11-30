import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:course_fisher/feature/index.dart';

import '../../../../core/index.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The [HomeCubit] is provided once above the navigation shell (see
    // `MainNavigationScreen`) so the Home and Explore tabs share a single
    // fetched dataset — categories are loaded here and reused there.
    return const AdPopupHost(screen: AdScreen.home, child: _HomeView());
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  @override
  Widget build(BuildContext context) {
    return BaseScaffoldWrapper(
      // A pull refreshes the promo inventory alongside the dashboard. Without
      // it the ads would be whatever was fetched at launch for the rest of
      // the session, since the cubit only ever loads once.
      onPullToRefresh: () => Future.wait([
        context.read<HomeCubit>().loadDashboard(),
        locator<AdvertisementCubit>().load(),
      ]),
      isScreenScrollable: true,
      extendBehindNavBar: true,
      body: BlocBuilder<HomeCubit, HomeState>(
        builder: (context, state) {
          return AnimatedContentSwitcher(
            expand: true,
            child: switch (state.status) {
              HomeStatus.initial || HomeStatus.loading => const HomeSkeleton(
                key: ValueKey('home-loading'),
              ),
              HomeStatus.success => HomeDashboardView(
                key: const ValueKey('home-success'),
                data: state.data!,
              ),
            },
          );
        },
      ),
    );
  }
}
