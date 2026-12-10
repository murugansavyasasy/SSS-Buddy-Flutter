import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../Values/Colors/app_colors.dart';
import '../../auth/model/RevenueTrackerModel.dart';
import '../../components/master_detail.dart';
import '../../components/toolbar_layout.dart';
import '../../core/network/DioClient.dart';
import '../../viewModel/financialyear_dd_viewmodel.dart';
import '../../viewModel/revenue_tracker_viewmodel.dart';
import '../collections/widget/collections_widgets.dart';
import 'widget/revenue_widgets.dart';

/// Company-wide Revenue Tracker: Billing, Collection and Pending as three
/// separate tabs (never compared with each other), each with the year's
/// total, a month-by-month chart and one card per month.
class RevenueTrackerView extends ConsumerStatefulWidget {
  const RevenueTrackerView({super.key});

  @override
  ConsumerState<RevenueTrackerView> createState() => _RevenueTrackerViewState();
}

class _RevenueTrackerViewState extends ConsumerState<RevenueTrackerView> {
  /// null = the financial year containing today.
  int? _fyId;
  RevenueSection _section = RevenueSection.billing;
  final _scroll = ScrollController();
  final _monthKeys = <int, GlobalKey>{};

  /// Financial year already scrolled to its current month.
  Object? _scrolledFor;

  GlobalKey _keyFor(int i) => _monthKeys.putIfAbsent(i, GlobalKey.new);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _jumpTo(int i) {
    final ctx = _monthKeys[i]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.05,
      duration: colReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  /// Once per year shown: bring this month's card into view.
  void _scrollToCurrentOnce(RevenueTracker data) {
    final id = data.financialYear.id;
    if (_scrolledFor == id) return;
    _scrolledFor = id;
    final ci = data.currentIndex;
    if (ci < 3) return; // already near the top
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jumpTo(ci);
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(revenueTrackerProvider(_fyId));
    try {
      await ref.read(revenueTrackerProvider(_fyId).future);
    } catch (_) {
      // The error state shows it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(revenueTrackerProvider(_fyId));
    final years = ref.watch(financialyearProvider).value ?? const [];
    final shownFy = _fyId ?? async.value?.financialYear.id;

    return AnnotatedRegion<SystemUiOverlayStyle>(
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
              title: 'Revenue Tracker',
              onRefresh: _refresh,
              financialYearList: [
                for (final y in years) {'id': y.id.toString(), 'name': y.label},
              ],
              selectedFinancialYearId: shownFy?.toString(),
              onFinancialYearChanged: (id, _) => setState(() {
                _fyId = int.tryParse(id);
                _scrolledFor = null;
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
                          labels: [for (final s in RevenueSection.values) s.label],
                          icons: [for (final s in RevenueSection.values) revSectionIcon(s)],
                          selected: _section.index,
                          onChanged: (i) => setState(() => _section = RevenueSection.values[i]),
                        ),
                      ),
                    ),
                    Expanded(
                      child: async.when(
                        skipLoadingOnRefresh: true,
                        loading: () => const Center(child: CircularProgressIndicator(color: colAccent)),
                        error: (e, _) => _ErrorState(error: e, onRetry: () => ref.invalidate(revenueTrackerProvider(_fyId))),
                        data: _content,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(RevenueTracker data) {
    _scrollToCurrentOnce(data);
    final side = pageSide(context, maxWidth: colMaxWidth);
    final ci = data.currentIndex;
    final maxPending = data.rows.fold<double>(0, (m, r) => r.pendingToCollect > m ? r.pendingToCollect : m);
    return RefreshIndicator(
      color: colAccent,
      onRefresh: _refresh,
      child: SingleChildScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(side, 4, side, 24 + MediaQuery.paddingOf(context).bottom),
        child: ColCentered(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: RevSummaryCard(key: ValueKey(_section), data: data, section: _section),
              ),
              const SizedBox(height: 16),
              if (data.rows.isNotEmpty) ...[
                RevMonthChart(data: data, section: _section, onTapMonth: _jumpTo),
                const SizedBox(height: 20),
                const ColSectionTitle('Months'),
                for (var i = 0; i < data.rows.length; i++)
                  Padding(
                    key: _keyFor(i),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: RevMonthCard(
                      row: data.rows[i],
                      section: _section,
                      current: i == ci,
                      future: data.isFuture(i),
                      maxPending: maxPending,
                    ),
                  ),
              ] else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text('No months in this year yet', textAlign: TextAlign.center, style: TextStyle(color: colMuted)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const _ErrorState({required this.error, required this.onRetry});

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
            Text(forbidden ? 'No access' : "Couldn't load",
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colInk)),
            const SizedBox(height: 4),
            Text(
              forbidden ? "Your role can't see the Revenue Tracker. Ask your admin to enable it." : '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: colMuted),
            ),
            if (!forbidden) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }
}
