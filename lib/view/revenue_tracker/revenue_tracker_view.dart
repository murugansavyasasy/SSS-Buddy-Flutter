import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../Values/Colors/app_colors.dart';
import '../../auth/model/RevenueTrackerModel.dart';
import '../../components/toolbar_layout.dart';
import '../../core/network/DioClient.dart';
import '../../auth/model/FinancialYearModel.dart';
import '../../viewModel/financialyear_dd_viewmodel.dart';
import '../../viewModel/revenue_tracker_viewmodel.dart';
import '../collections/widget/collections_widgets.dart';
import 'revenue_excel_exporter.dart';
import 'widget/revenue_widgets.dart';

/// Company-wide Revenue Tracker: pick Overview (the full year) or a month from the strip
/// across the top (or swipe), then Billing, Collection and Pending as three
/// separate cards (never compared with each other).
class RevenueTrackerView extends ConsumerStatefulWidget {
  const RevenueTrackerView({super.key});

  @override
  ConsumerState<RevenueTrackerView> createState() => _RevenueTrackerViewState();
}

class _RevenueTrackerViewState extends ConsumerState<RevenueTrackerView> {
  /// Year picked in the dropdown; null = not picked (use the current one).
  int? _fyId;

  /// The year to load: the picked one, else the financial year containing
  /// today (from the year list, not the server's default). Null only when the
  /// year list could not be loaded; the server then picks.
  int? get _yearId => _fyId ?? currentFinancialYear(ref.read(financialyearProvider).value ?? const [])?.id;

  /// 0 = Full year, i + 1 = month i.
  int _page = 0;
  PageController? _pages;

  /// Financial year the pages were set up for.
  Object? _pagesFor;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  /// Once per year shown: open on the Overview.
  void _setUpPages(RevenueTracker data) {
    final id = data.financialYear.id;
    if (_pagesFor == id && _pages != null) return;
    _pagesFor = id;
    final old = _pages;
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _page = 0;
    _pages = PageController(initialPage: _page);
  }

  void _select(int page) {
    setState(() => _page = page);
    final pc = _pages;
    if (pc == null || !pc.hasClients) return;
    if (colReduceMotion(context) || (page - (pc.page ?? 0)).abs() > 2) {
      pc.jumpToPage(page);
    } else {
      pc.animateToPage(page, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  bool _exporting = false;

  Future<void> _download(RevenueTracker data, BuildContext buttonContext) async {
    if (_exporting) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      await RevenueExcelExporter.exportAndShare(data, shareOrigin: origin);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text("Couldn't create the Excel file: $e")));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(revenueTrackerProvider(_yearId));
    try {
      await ref.read(revenueTrackerProvider(_yearId).future);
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
    final AsyncValue<RevenueTracker> async = _fyId == null && yearsAsync.isLoading && !yearsAsync.hasValue
        ? const AsyncLoading()
        : ref.watch(revenueTrackerProvider(_yearId));
    final shownFy = _yearId ?? async.value?.financialYear.id;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.primary,
        floatingActionButton: switch (async.value) {
          final data? when data.rows.isNotEmpty => Builder(
            builder: (buttonContext) => FloatingActionButton.extended(
              heroTag: 'revenue-excel',
              tooltip: 'Download Excel',
              backgroundColor: const Color(0xFF15803D),
              foregroundColor: Colors.white,
              onPressed: _exporting ? null : () => _download(data, buttonContext),
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : const Icon(Icons.download_rounded),
              label: const Text('Excel', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          _ => null,
        },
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
                _pagesFor = null;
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
                child: async.when(
                  skipLoadingOnRefresh: true,
                  loading: () => const Center(child: CircularProgressIndicator(color: colAccent)),
                  error: (e, _) => _ErrorState(error: e, onRetry: () => ref.invalidate(revenueTrackerProvider(_yearId))),
                  data: _content,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(RevenueTracker data) {
    if (data.rows.isEmpty) {
      return const Center(
        child: Text('No months in this year yet', style: TextStyle(color: colMuted)),
      );
    }
    _setUpPages(data);
    final rows = data.rows;
    final ci = data.currentIndex;
    return Column(
      children: [
        const SizedBox(height: 14),
        RevMonthStrip(data: data, selected: _page.clamp(0, rows.length), onSelect: _select),
        const SizedBox(height: 10),
        Expanded(
          child: PageView.builder(
            key: ValueKey(data.financialYear.id),
            controller: _pages,
            itemCount: rows.length + 1,
            onPageChanged: (p) => setState(() => _page = p),
            itemBuilder: (_, p) => p == 0
                ? RevOverview(data: data, onOpenMonth: (i) => _select(i + 1), onRefresh: _refresh)
                : RevPeriodView(
                    row: rows[p - 1],
                    title: rows[p - 1].month == null
                        ? rows[p - 1].monthLabel
                        : DateFormat('MMMM yyyy').format(rows[p - 1].month!),
                    current: p - 1 == ci,
                    future: data.isFuture(p - 1),
                    onRefresh: _refresh,
                  ),
          ),
        ),
      ],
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
            Text(
              forbidden ? 'No access' : "Couldn't load",
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colInk),
            ),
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
