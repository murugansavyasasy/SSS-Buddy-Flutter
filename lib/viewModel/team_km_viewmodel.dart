import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../auth/model/OverallTripDetailsModel.dart';
import '../auth/model/ReportingMembersModel.dart';
import '../auth/model/TeamKmModel.dart';
import '../provider/app_providers.dart';
import '../view/TeamKmPdfExporter.dart';
import '../view/TripExcelExporter.dart';
import 'login_view_model.dart';
import 'reporting_members_dd_viewmodel.dart';

/// File type for the team kilometres export.
enum TeamKmFormat { excel, pdf }

/// What to do with the file: save it where the user picks, or share it.
enum TeamKmAction { save, share }

/// Progress of the Status Report "team kilometres" export.
class TeamKmExportState {
  final bool running;
  final int done;
  final int total;

  const TeamKmExportState({this.running = false, this.done = 0, this.total = 0});
}

/// Loads every team member's trips, totals km for one month and saves or
/// shares the result as an Excel or PDF file.
class TeamKmExportViewModel extends Notifier<TeamKmExportState> {
  /// Members loaded at the same time (one API call each).
  static const _parallel = 4;

  /// Export then Share for the same month reuses the loaded rows for a bit,
  /// instead of calling the API for every member again.
  static const _reuseFor = Duration(minutes: 5);
  ({DateTime month, DateTime at, List<TeamKmRow> rows})? _last;

  @override
  TeamKmExportState build() => const TeamKmExportState();

  /// Rows for [month] (any date in it), for viewing the report in the app.
  /// Export / Share of the same month afterwards reuses them.
  Future<List<TeamKmRow>?> load(DateTime month) async {
    if (state.running) return null;
    state = const TeamKmExportState(running: true);
    try {
      return await _rowsFor(DateTime(month.year, month.month));
    } finally {
      state = const TeamKmExportState();
    }
  }

  /// [month] is any date in the month to export. Returns the saved file's
  /// name, or null when the user cancelled the save screen.
  Future<String?> export(
    DateTime month, {
    TeamKmFormat format = TeamKmFormat.excel,
    TeamKmAction action = TeamKmAction.save,
  }) async {
    if (state.running) return null;
    state = const TeamKmExportState(running: true);
    try {
      final rows = await _rowsFor(DateTime(month.year, month.month));
      final period = DateFormat('yyyy-MM').format(month);
      final (Uint8List bytes, String ext, String mime) = switch (format) {
        TeamKmFormat.excel => (
            Uint8List.fromList(TripExcelExporter.buildTeamKmWorkbook(month: month, rows: rows)),
            'xlsx',
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        TeamKmFormat.pdf => (
            await TeamKmPdfExporter.buildWithAppFonts(month: month, rows: rows),
            'pdf',
            'application/pdf',
          ),
      };
      final name = 'Team_Kilometres_$period.$ext';

      switch (action) {
        case TeamKmAction.save:
          final uri = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mime);
          return uri == null ? null : name;
        case TeamKmAction.share:
          final file = File('${(await getTemporaryDirectory()).path}/$name');
          await file.writeAsBytes(bytes, flush: true);
          await SharePlus.instance.share(ShareParams(
            files: [XFile(file.path, mimeType: mime)],
            subject: 'Team Kilometres - ${DateFormat('MMMM yyyy').format(month)}',
          ));
          return name;
      }
    } finally {
      state = const TeamKmExportState();
    }
  }

  Future<List<TeamKmRow>> _rowsFor(DateTime month) async {
    final last = _last;
    if (last != null && last.month == month && DateTime.now().difference(last.at) < _reuseFor) {
      return last.rows;
    }
    final login = ref.read(loginProvider).value;
    if (login == null) throw Exception('User not logged in');

    final members = await ref.read(reportingmembersProvider.future);
    if (members.isEmpty) throw Exception('No team members found');
    state = TeamKmExportState(running: true, total: members.length);

    final rows = await loadRows(
      members: members,
      month: month,
      fetchTrips: (id) => ref.read(repositoryProvider).getoveralldetails(login.token, id.toString()),
      onProgress: (done) => state = TeamKmExportState(running: true, done: done, total: members.length),
    );
    _last = (month: month, at: DateTime.now(), rows: rows);
    return rows;
  }

  /// One row per member, in the members' order. A member whose trips fail
  /// to load gets an error row instead of stopping the whole export.
  static Future<List<TeamKmRow>> loadRows({
    required List<Reportingmembersmodel> members,
    required DateTime month,
    required Future<List<Overalltripdetailsmodel>> Function(int memberId) fetchTrips,
    void Function(int done)? onProgress,
  }) async {
    final rows = List<TeamKmRow?>.filled(members.length, null);
    var next = 0;
    var done = 0;

    Future<void> worker() async {
      while (next < members.length) {
        final i = next++;
        final m = members[i];
        try {
          final trips = await fetchTrips(m.idmember);
          rows[i] = TeamKmRow.fromTrips(memberId: m.idmember, name: m.membername, trips: trips, month: month);
        } catch (e) {
          rows[i] = TeamKmRow.failed(memberId: m.idmember, name: m.membername, error: e.toString());
        }
        onProgress?.call(++done);
      }
    }

    await Future.wait([for (var w = 0; w < _parallel; w++) worker()]);
    return rows.cast<TeamKmRow>();
  }
}

final teamKmExportProvider =
    NotifierProvider<TeamKmExportViewModel, TeamKmExportState>(TeamKmExportViewModel.new);
