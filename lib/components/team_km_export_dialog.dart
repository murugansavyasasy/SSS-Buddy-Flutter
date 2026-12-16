import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../Values/Colors/app_colors.dart';
import '../view/team_km_report_view.dart';
import '../viewModel/team_km_viewmodel.dart';
import 'MonthDropdown.dart';

/// Status Report: "Export" button that opens [TeamKmExportDialog].
class TeamKmExportButton extends StatelessWidget {
  const TeamKmExportButton({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Export team kilometres',
    child: FilledButton.icon(
      onPressed: () =>
          showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const TeamKmExportDialog()),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.download_rounded, size: 20),
      label: const Text('Export'),
    ),
  );
}

/// Pick a month, then view the report in the app, or pick Excel or PDF and
/// save (Export) or share a file of each member's km for that month.
class TeamKmExportDialog extends ConsumerStatefulWidget {
  const TeamKmExportDialog({super.key});

  @override
  ConsumerState<TeamKmExportDialog> createState() => _TeamKmExportDialogState();
}

class _TeamKmExportDialogState extends ConsumerState<TeamKmExportDialog> {
  /// Last 12 months, most recent first; first-of-month dates.
  final List<DateTime> _months = [for (var i = 0; i < 12; i++) DateTime(DateTime.now().year, DateTime.now().month - i)];
  late DateTime _month = _months.first;
  TeamKmFormat _format = TeamKmFormat.excel;
  String? _error;

  /// Export = save where the user picks; Share = the share sheet.
  Future<void> _run(TeamKmAction action) async {
    setState(() => _error = null);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final name = await ref.read(teamKmExportProvider.notifier).export(_month, format: _format, action: action);
      // Save screen cancelled: stay here so they can try again or share.
      if (name == null || !mounted) return;
      Navigator.of(context).pop();
      if (action == TeamKmAction.save) {
        messenger?.showSnackBar(SnackBar(content: Text('Saved $name')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// View = load the rows and open them on a screen in the app.
  Future<void> _view() async {
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    try {
      final rows = await ref.read(teamKmExportProvider.notifier).load(_month);
      if (rows == null || !mounted) return;
      navigator.pop();
      navigator.push(
        MaterialPageRoute(
          builder: (_) => TeamKmReportView(month: _month, rows: rows),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(teamKmExportProvider);

    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 16, 8, 0),
      title: Row(
        children: [
          const Expanded(
            child: Text('Team kilometres', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: progress.running ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Every team member\'s km and amount for the selected month and the month before.',
            style: TextStyle(fontSize: 14, color: Colors.black54, height: 1.4),
          ),
          const SizedBox(height: 16),
          if (progress.running) ...[
            LinearProgressIndicator(
              value: progress.total == 0 ? null : progress.done / progress.total,
              color: AppColors.primary,
              backgroundColor: AppColors.primary.withValues(alpha: 0.15),
            ),
            const SizedBox(height: 10),
            Text(
              progress.total == 0 ? 'Getting team members…' : 'Loading ${progress.done} of ${progress.total} members…',
              style: const TextStyle(fontSize: 13.5),
            ),
          ] else
            MonthDropdown(
              months: _months,
              selected: _month,
              onChanged: (m) {
                if (m != null) setState(() => _month = m);
              },
            ),
          if (!progress.running) ...[
            const SizedBox(height: 14),
            const Text('Save as', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<TeamKmFormat>(
                segments: const [
                  ButtonSegment(value: TeamKmFormat.excel, label: Text('Excel')),
                  ButtonSegment(value: TeamKmFormat.pdf, label: Text('PDF')),
                ],
                selected: {_format},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => _format = s.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: AppColors.primary.withValues(alpha: 0.15),
                  selectedForegroundColor: AppColors.primary,
                ),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13.5)),
          ],
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      actions: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: progress.running ? null : _view,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.08),
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('View in app'),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: progress.running ? null : () => _run(TeamKmAction.share),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      minimumSize: const Size(0, 46),
                      side: BorderSide(color: AppColors.primary.withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Share'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: progress.running ? null : () => _run(TeamKmAction.save),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Export'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
