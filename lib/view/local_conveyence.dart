import 'package:sssbuddy/components/ResponsiveCardList.dart';
import 'package:sssbuddy/components/app_states.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../Values/Colors/app_colors.dart';
import '../auth/model/LocalConveyenceModel.dart';
import '../components/LocalConveyenceCard.dart';
import '../components/master_detail.dart';
import '../components/split_view_toggle.dart';
import '../utils/app_logger.dart';
import '../components/toolbar_layout.dart';
import '../viewModel/local_conveyence_viewmodel.dart';
import '../viewModel/login_view_model.dart';
import 'add_localconvenyence.dart';
import 'dashboard.dart';
import 'local_conveyence_detail.dart';

class LocalConveyence extends ConsumerStatefulWidget {
  const LocalConveyence({super.key});

  @override
  ConsumerState<LocalConveyence> createState() => _LocalConveyenceState();
}

class _LocalConveyenceState extends ConsumerState<LocalConveyence> {
  /// iPad split view: the claim shown on the right.
  Localconveyencemodel? _selected;

  /// iPad only: split view (list + detail) or the full-width card grid.
  bool _split = true;

  void _openDetails(Localconveyencemodel item, bool split) {
    if (split) {
      setState(() => _selected = item);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LocalConveyenceDetail(item: item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localconveyenceAsync = ref.watch(localConvienceProvider);
    final loginState = ref.watch(loginProvider);
    final loginData = loginState.value;
    final VimsUserTypeId = loginData?.roleName;
    final tablet = isMasterDetail(context);
    final split = tablet && _split;

    // Keep the right pane on a claim that is still in the (filtered) list.
    final items = localconveyenceAsync.value ?? const <Localconveyencemodel>[];
    Localconveyencemodel? selected;
    if (split && items.isNotEmpty) {
      selected = items.firstWhere(
        (e) => e.idLocalExpense == _selected?.idLocalExpense,
        orElse: () => items.first,
      );
    }

    Widget list(List<Localconveyencemodel> list) => ResponsiveCardList(
          spacing: 0,
          // Bottom: clear the add button (ResponsiveCardList
          // adds the navigation-bar inset).
          padding: EdgeInsets.fromLTRB(sidePadding(context), 20, sidePadding(context), 80),
          itemCount: list.length,
          itemBuilder: (context, index) {
            final item = list[index];
            return LocalConveyenceCard(
              item: item,
              VimsUserTypeId: VimsUserTypeId,
              selected: split && item.idLocalExpense == selected?.idLocalExpense,
              onDelete: () {
                AppLogger.debug("Delete Type: $item");
              },
              onDetails: () => _openDetails(item, split),
              // ✏️ EDIT
              onEdit: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddLocalConveyence(),
                  ),
                );
              },
            );
          },
        );

    final listArea = localconveyenceAsync.when(
      data: (all) {
        if (all.isEmpty) {
          return const AppEmptyView(title: 'No conveyance entries', message: 'Your local travel claims will show up here.', icon: Icons.directions_car_outlined);
        }
        return list(all);
      },
      error: (e, _) => AppErrorView(error: e, onRetry: () => ref.invalidate(localConvienceProvider)),
      loading: () => const AppListSkeleton(),
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          ref.read(localConvienceProvider.notifier).filter('');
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

          floatingActionButton: FloatingActionButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AddLocalConveyence()),
              );
            },
            backgroundColor: AppColors.primary,
            child: const Icon(Icons.add, color: Colors.white),
          ),
          // Split view: keep the add button on the list side.
          floatingActionButtonLocation:
              split ? FloatingActionButtonLocation.startFloat : null,

          body: Column(
            children: [
              ToolbarLayout(
                title: "Local Conveyence",
                navigateTo: const Dashboard(),
                searchHint: "Search name....",
                onSearch: (query) =>
                    ref.read(localConvienceProvider.notifier).filter(query),
                onRefresh: () => ref.invalidate(localConvienceProvider),
                trailing: tablet
                    ? SplitViewToggle(
                        split: split,
                        onTap: () => setState(() => _split = !_split),
                      )
                    : null,
              ),
              Expanded(
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(25),
                      topRight: Radius.circular(25),
                    ),
                  ),
                  child: split
                      ? MasterDetailLayout(
                          master: listArea,
                          detail: selected == null
                              ? const MasterDetailPlaceholder(
                                  icon: Icons.directions_car_outlined,
                                  title: 'Select a claim',
                                  message: 'Its bill breakdown shows here.',
                                )
                              : LocalConveyenceDetailBody(
                                  key: ValueKey(selected.idLocalExpense),
                                  item: selected,
                                ),
                        )
                      : listArea,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
