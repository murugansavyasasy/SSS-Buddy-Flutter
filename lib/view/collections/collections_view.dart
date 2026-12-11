import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../Values/Colors/app_colors.dart';
import '../../auth/model/CollectionsMonthwiseModel.dart';
import '../../auth/model/LeaderboardModel.dart';
import '../../components/master_detail.dart';
import '../../components/toolbar_layout.dart';
import '../../core/network/DioClient.dart';
import '../../viewModel/collections_viewmodel.dart';
import '../../auth/model/FinancialYearModel.dart';
import '../../viewModel/financialyear_dd_viewmodel.dart';
import 'widget/collections_leaderboard.dart';
import 'widget/collections_overview.dart';
import 'widget/collections_widgets.dart';

enum CollectionsTab { overview, leaderboard }

/// Route arguments for [CollectionsView].
class CollectionsArgs {
  final CollectionsTab tab;

  /// Open narrowed to this account manager.
  final int? accountManagerId;

  const CollectionsArgs({this.tab = CollectionsTab.overview, this.accountManagerId});
}

/// Collections & Leaderboard, one module on GET collections/monthwise:
/// Overview (year total, month-by-month, top collectors; or one person)
/// and Leaderboard (people ranked by money collected this month / quarter
/// / year). One financial-year picker for both.
class CollectionsView extends ConsumerStatefulWidget {
  final CollectionsArgs args;

  const CollectionsView({super.key, this.args = const CollectionsArgs()});

  @override
  ConsumerState<CollectionsView> createState() => _CollectionsViewState();
}

class _CollectionsViewState extends ConsumerState<CollectionsView> {
  late CollectionsTab _tab = widget.args.tab;

  /// Year picked in the dropdown; null = not picked (use the current one).
  int? _fyId;

  /// The year to load: the picked one, else the financial year containing
  /// today (from the year list, not the server's default). Null only when the
  /// year list could not be loaded; the server then picks.
  int? get _yearId => _fyId ?? currentFinancialYear(ref.read(financialyearProvider).value ?? const [])?.id;

  /// Overview narrowed to one person (null = everyone in scope).
  late int? _managerId = widget.args.accountManagerId;
  String? _managerName;

  /// Tab the person was opened from (back returns there).
  CollectionsTab _personFrom = CollectionsTab.overview;

  /// Month picked on the chart; null = the current month.
  int? _month;
  LbPeriod _period = LbPeriod.month;

  CollectionsQuery get _overviewQuery => (financialYearId: _yearId, accountManagerId: _managerId);
  CollectionsQuery get _everyoneQuery => (financialYearId: _yearId, accountManagerId: null);
  CollectionsQuery get _shownQuery => _tab == CollectionsTab.overview ? _overviewQuery : _everyoneQuery;

  bool get _canClearPerson => _managerId != null && _managerId != widget.args.accountManagerId;

  void _openPerson(int? id, String name) {
    if (id == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _personFrom = _tab;
      _managerId = id;
      _managerName = name;
      _month = null;
      _tab = CollectionsTab.overview;
    });
  }

  void _showEveryone() => setState(() {
        _managerId = null;
        _managerName = null;
        _month = null;
      });

  /// Back while looking at a person: leave the person, return to the tab
  /// they were opened from.
  void _backFromPerson() => setState(() {
        _managerId = null;
        _managerName = null;
        _month = null;
        _tab = _personFrom;
      });

  Future<void> _refresh() async {
    final q = _shownQuery;
    ref.invalidate(collectionsMonthwiseProvider(q));
    try {
      await ref.read(collectionsMonthwiseProvider(q).future);
    } catch (_) {
      // The error state shows it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final yearsAsync = ref.watch(financialyearProvider);
    final years = yearsAsync.value ?? const [];
    // Wait for the year list before loading, so the server's default year
    // never flashes up first.
    final AsyncValue<CollectionsMonthwise> async = _fyId == null && yearsAsync.isLoading && !yearsAsync.hasValue
        ? const AsyncLoading()
        : ref.watch(collectionsMonthwiseProvider(_shownQuery));
    final shownFy = _yearId ?? async.value?.financialYear.id;

    return PopScope(
      // Back first leaves a person picked on this screen (only while they
      // are on screen), then the screen.
      canPop: !(_tab == CollectionsTab.overview && _canClearPerson),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backFromPerson();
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
                title: 'Collections',
                onRefresh: _refresh,
                financialYearList: [
                  for (final y in years) {'id': y.id.toString(), 'name': y.label},
                ],
                selectedFinancialYearId: shownFy?.toString(),
                onFinancialYearChanged: (id, _) => setState(() {
                  _fyId = int.tryParse(id);
                  _month = null;
                }),
              ),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: colPage,
                    borderRadius: BorderRadius.only(topLeft: Radius.circular(25), topRight: Radius.circular(25)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                            pageSide(context, maxWidth: colMaxWidth), 16, pageSide(context, maxWidth: colMaxWidth), 12),
                        child: ColCentered(
                          child: ColSegmented(
                            labels: const ['Overview', 'Leaderboard'],
                            icons: const [Icons.insights_rounded, Icons.emoji_events_rounded],
                            selected: _tab.index,
                            onChanged: (i) => setState(() => _tab = CollectionsTab.values[i]),
                          ),
                        ),
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: colReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 200),
                          child: KeyedSubtree(
                            key: ValueKey('${_tab.name}-$_shownQuery'),
                            child: async.when(
                              skipLoadingOnRefresh: true,
                              loading: () => const Center(child: CircularProgressIndicator(color: colAccent)),
                              error: (e, _) => _ErrorState(
                                error: e,
                                onRetry: () => ref.invalidate(collectionsMonthwiseProvider(_shownQuery)),
                                onShowEveryone:
                                    _tab == CollectionsTab.overview && _managerId != null ? _showEveryone : null,
                              ),
                              data: (data) => _tab == CollectionsTab.overview ? _overview(data) : _leaderboard(data),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overview(CollectionsMonthwise data) {
    final person = _managerId == null ? null : data.byAccountManager.where((p) => p.id == _managerId).firstOrNull;
    return ColOverview(
      data: data,
      personName: _managerId == null ? null : (person?.name ?? _managerName ?? 'Selected person'),
      personIsMe: person?.isMe ?? false,
      onClearPerson: _canClearPerson ? _showEveryone : null,
      selectedMonth: _month,
      onSelectMonth: (i) => setState(() => _month = i),
      onOpenPerson: (p) => _openPerson(p.id, p.name),
      onOpenLeaderboard: () => setState(() {
        _tab = CollectionsTab.leaderboard;
        _period = LbPeriod.year;
      }),
      onRefresh: _refresh,
    );
  }

  Widget _leaderboard(CollectionsMonthwise data) => ColLeaderboard(
        data: data,
        period: _period,
        onPeriod: (p) => setState(() => _period = p),
        onOpen: (m) => _openPerson(int.tryParse(m.id), m.name),
      );
}

class _ErrorState extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  final VoidCallback? onShowEveryone;

  const _ErrorState({required this.error, required this.onRetry, this.onShowEveryone});

  @override
  Widget build(BuildContext context) {
    final forbidden = error is ApiException && (error as ApiException).statusCode == 403;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(forbidden ? Icons.lock_outline_rounded : Icons.cloud_off_rounded, size: 42, color: colMuted),
            const SizedBox(height: 10),
            Text(forbidden ? 'Not in your team' : "Couldn't load",
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colInk)),
            const SizedBox(height: 4),
            Text('$error', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: colMuted)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              children: [
                if (onShowEveryone != null)
                  OutlinedButton(onPressed: onShowEveryone, child: const Text('Show everyone')),
                if (!forbidden) FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
