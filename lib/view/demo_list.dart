import 'package:sssbuddy/components/ResponsiveCardList.dart';
import 'package:sssbuddy/components/app_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../components/DemoCard.dart';
import '../components/master_detail.dart';
import '../components/toolbar_layout.dart';
import '../Values/Colors/app_colors.dart';
import '../viewModel/demolist_view_model.dart';
import 'dashboard.dart';

class DemoListView extends ConsumerWidget {
  const DemoListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demoAsync = ref.watch(demoviewProvider);
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          ref.read(demoviewProvider.notifier).filter('');
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Colors.white,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: AppColors.primary,
          body: Column(
            children: [
              ToolbarLayout(
                title: "Demo List",
                navigateTo: const Dashboard(),
                searchHint: "Search school name....",
                onSearch: (query) =>
                    ref.read(demoviewProvider.notifier).filter(query),
                onRefresh: () => ref.invalidate(demoviewProvider),

                onBackPressed: () {
                  ref.read(demoviewProvider.notifier).filter('');
                  Navigator.pop(context);
                },
              ),

              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF2F5F9),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(25),
                      topRight: Radius.circular(25),
                    ),
                  ),
                  child: demoAsync.when(
                    loading: () => const AppListSkeleton(),
                    error: (e, _) => AppErrorView(error: e, onRetry: () => ref.invalidate(demoviewProvider)),
                    data: (list) {
                      if (list.isEmpty) {
                        return const AppEmptyView(title: 'No demos yet', message: 'Create a demo and it will appear here.', icon: Icons.record_voice_over_outlined);
                      }
                      return ResponsiveCardList(
                        padding: EdgeInsets.fromLTRB(
                            isTablet(context) ? sidePadding(context) : 14,
                            16,
                            isTablet(context) ? sidePadding(context) : 14,
                            16),
                        spacing: 12,
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          final item = list[index];
                          return DemoCard(item: item);
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
