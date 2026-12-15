import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/model/FinancialYearModel.dart';
import '../../auth/model/PaymentSubmissionModel.dart';
import '../../components/master_detail.dart';
import '../../viewModel/payment_submission_viewmodel.dart';
import 'widget/payment_common.dart';

/// Submit payment in four steps: Schools → Invoices (with TDS) → Proofs (AI
/// reads each; one proof per payment when paid in parts) → Check details. One payment can cover several invoices of one
/// or more schools (e.g. a trust paying for its branches). Pops with the new
/// [PaymentSubmission].
class PaymentSubmitView extends ConsumerStatefulWidget {
  const PaymentSubmitView({super.key});

  @override
  ConsumerState<PaymentSubmitView> createState() => _PaymentSubmitViewState();
}

/// Proof files: image or PDF, 10 MB max, up to 10 per submission.
const _maxProofBytes = 10 * 1024 * 1024;
const _maxProofs = 10;
const _proofExtensions = ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'pdf'];

/// Used when GET /payment-modes fails.
final _fallbackModes = [
  for (final v in ['upi', 'neft', 'rtgs', 'imps', 'cheque', 'cash', 'bank_transfer', 'other'])
    Paymentmodemodel(value: v, label: paymentModeLabel(v)),
];

/// A picked proof file and where its upload / AI read stands.
class _Proof {
  final String path;
  final String name;
  double progress = 0;
  bool busy = true;

  /// True while the server reads it (after the upload finished).
  bool reading = false;
  PsExtraction? read;

  /// Stored URL (from the AI read, or the S3 fallback).
  String url = '';

  /// Upload failed completely; the user can retry or remove it.
  String? error;

  // This payment's own details, filled from the AI read.
  final amount = TextEditingController();
  final reference = TextEditingController();
  DateTime? date;
  String? mode;

  /// The AI read amount is fixed: the proof is what accounts match.
  bool get amountLocked => read?.isOk == true && read!.amount > 0;

  _Proof(this.path, this.name);

  bool get isPdf => name.toLowerCase().endsWith('.pdf');
  double get amountValue => parseAmount(amount.text);

  void dispose() {
    amount.dispose();
    reference.dispose();
  }
}

/// An invoice ticked for this payment and the TDS deducted on it.
class _Pick {
  final PsCustomer customer;
  final PsProforma proforma;
  final tds = TextEditingController();

  _Pick(this.customer, this.proforma);

  double get tdsValue => parseAmount(tds.text);
}

class _PaymentSubmitViewState extends ConsumerState<PaymentSubmitView> {
  static const _stepNames = ['Schools', 'Invoices', 'Proof', 'Payment details'];
  int _step = 0;

  /// Furthest step reached; the step bar lets the user jump to any of them.
  int _furthest = 0;
  bool _forward = true;

  // Step 1 · Schools
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// The search sent to the API; changes only when Search is tapped.
  String _query = '';

  /// Ticked schools, in the order picked (a trust can pay for its branches).
  final Map<int, PsCustomer> _schools = {};

  // Step 2 · Invoices: ticked invoices of those schools, by invoice id.
  final Map<int, _Pick> _picks = {};

  /// Schools whose only invoice was already ticked once for the user (so
  /// unticking it sticks).
  final Set<int> _autoPicked = {};

  // Step 3 · Proof
  final List<_Proof> _proofs = [];

  /// Continue was tapped on the Proof step (shows the per-proof errors).
  bool _proofsTried = false;

  // Step 4 · Details
  final _bank = TextEditingController();
  final _notes = TextEditingController();
  /// Why more or less was paid than the invoices need.
  final _reason = TextEditingController();
  bool _tried = false;
  bool _submitting = false;
  String? _serverError;

  @override
  void dispose() {
    _searchFocus.dispose();
    for (final c in [_search, _bank, _notes, _reason]) {
      c.dispose();
    }
    for (final p in _proofs) {
      p.dispose();
    }
    for (final p in _picks.values) {
      p.tds.dispose();
    }
    super.dispose();
  }

  // MARK: Navigation

  void _go(int step) {
    FocusScope.of(context).unfocus();
    // An Undo from the previous step must not act on this one.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _forward = step > _step;
      _step = step;
      if (step > _furthest) _furthest = step;
    });
    if (step == 3) _prefill();
  }

  /// Step bar tap: back to any step; forward only to a step already reached,
  /// and only while everything before it is still filled in.
  void _jump(int step) {
    if (step == _step || _submitting) return;
    if (step < _step) return _go(step);
    if (step > _furthest) return;
    if (_schools.isEmpty) return _toast('Select the school first');
    if (step >= 2 && _picks.isEmpty) return _toast('Tick at least one invoice');
    if (step >= 2 && !_tdsOk) return _toast('TDS is more than what is open on an invoice');
    if (step == 3) {
      if (_uploading) return _toast('Wait for the proof to finish reading');
      return _toDetails();
    }
    _go(step);
  }

  void _back() {
    if (_submitting) return;
    if (_step == 0) {
      Navigator.pop(context);
    } else {
      _go(_step - 1);
    }
  }

  bool get _uploading => _proofs.any((p) => p.busy);
  List<_Proof> get _stored => _proofs.where((p) => p.url.isNotEmpty).toList();

  /// The AI read to use: the first one with a reference, else the first ok one.
  PsExtraction? get _ai {
    final ok = [for (final p in _proofs) if (p.read?.isOk == true) p.read!];
    for (final r in ok) {
      if (r.txnRef.isNotEmpty) return r;
    }
    return ok.isEmpty ? null : ok.first;
  }

  // MARK: Step 1 · Schools

  /// Calls the API only when the user taps Search (button or keyboard).
  void _runSearch() {
    _searchFocus.unfocus();
    setState(() => _query = _search.text.trim());
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  void _toggleSchool(PsCustomer c) {
    HapticFeedback.selectionClick();
    if (_schools.containsKey(c.id)) return _removeSchool(c.id);
    setState(() => _schools[c.id] = c);
  }

  /// Drops the school and the invoices ticked for it. With [undo], a
  /// snackbar can put both back (same place, same TDS).
  void _removeSchool(int customerId, {bool undo = false}) {
    final school = _schools[customerId];
    if (school == null) return;
    final index = _schools.keys.toList().indexOf(customerId);
    final removed = _picks.values.where((p) => p.customer.id == customerId).toList();
    final tds = [for (final p in removed) p.tds.text];
    setState(() {
      _schools.remove(customerId);
      _autoPicked.remove(customerId);
      for (final p in removed) {
        _picks.remove(p.proforma.id);
        _disposeLater(p);
      }
    });
    if (!undo) return;
    final n = removed.length;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: _snackMargin(),
        content: Text('Removed ${school.companyName}${n == 0 ? '' : ' and $n invoice${n == 1 ? '' : 's'}'}'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!mounted || _schools.containsKey(customerId)) return;
            setState(() {
              final entries = _schools.entries.toList()..insert(index.clamp(0, _schools.length), MapEntry(customerId, school));
              _schools
                ..clear()
                ..addEntries(entries);
              // Don't auto-tick again: put back exactly what was ticked.
              _autoPicked.add(customerId);
              for (var i = 0; i < removed.length; i++) {
                _picks[removed[i].proforma.id] = _Pick(school, removed[i].proforma)..tds.text = tds[i];
              }
            });
          },
        ),
      ));
  }

  /// Search and tick more schools without leaving the Invoices step.
  Future<void> _addSchools() async {
    FocusScope.of(context).unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: psPageBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => PsTheme(
        child: _SchoolPickerSheet(
          selected: _schools.keys.toSet(),
          onToggle: _toggleSchool,
        ),
      ),
    );
  }

  // MARK: Step 2 · Invoices

  void _toggle(PsCustomer c, PsProforma pf) {
    HapticFeedback.selectionClick();
    setState(() {
      final old = _picks.remove(pf.id);
      if (old == null) {
        _picks[pf.id] = _Pick(c, pf);
      } else {
        _disposeLater(old);
      }
    });
  }

  /// Its TDS field may still be on screen this frame.
  void _disposeLater(_Pick p) => WidgetsBinding.instance.addPostFrameCallback((_) => p.tds.dispose());

  /// Ticked invoices, school by school in the order the schools were picked.
  List<_Pick> get _ordered => [
        for (final id in _schools.keys) ..._picks.values.where((p) => p.customer.id == id),
      ];
  int get _pickedSchools => _picks.values.map((p) => p.customer.id).toSet().length;
  double get _openTotal => _picks.values.fold(0.0, (a, p) => a + p.proforma.claimable);

  String? _tdsError(_Pick p) =>
      p.tdsValue > p.proforma.claimable + 0.001 ? 'More than the ${formatRupees(p.proforma.claimable)} open' : null;

  bool get _tdsOk => _picks.values.every((p) => _tdsError(p) == null);

  // MARK: Step 3 · Proof

  Future<void> _takePhoto() => _pickPhoto(ImageSource.camera);

  Future<void> _fromGallery() => _pickPhoto(ImageSource.gallery);

  Future<void> _pickPhoto(ImageSource source) async {
    if (_proofs.length >= _maxProofs) return _toast('Up to $_maxProofs proofs per submission');
    try {
      final x = await ImagePicker().pickImage(source: source, imageQuality: 85, maxWidth: 2400);
      if (x == null) return;
      final cropped = await _crop(x.path, x.name);
      if (cropped != null) await _addFiles([cropped]);
    } catch (e) {
      _toast(source == ImageSource.camera ? "Couldn't open the camera" : "Couldn't open the gallery");
    }
  }

  Future<void> _chooseFile() async {
    if (_proofs.length >= _maxProofs) return _toast('Up to $_maxProofs proofs per submission');
    try {
      final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: _proofExtensions);
      final files = <(String, String)>[];
      for (final f in picked) {
        if (f.path == null) continue;
        final cropped = await _crop(f.path!, f.name);
        if (cropped != null) files.add(cropped);
      }
      await _addFiles(files);
    } catch (e) {
      _toast("Couldn't open the file");
    }
  }

  /// Lets the user crop a photo before it's uploaded. PDFs (and web) pass
  /// through untouched; null when the user cancels the crop.
  Future<(String, String)?> _crop(String path, String name) async {
    const croppable = {'jpg', 'jpeg', 'png', 'webp', 'heic'};
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    if (kIsWeb || !croppable.contains(ext)) return (path, name);
    final out = await ImageCropper().cropImage(
      sourcePath: path,
      compressQuality: 90,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop proof',
          toolbarColor: psBrand,
          toolbarWidgetColor: Colors.white,
          statusBarLight: false,
          activeControlsWidgetColor: psBrand,
          lockAspectRatio: false,
        ),
        IOSUiSettings(title: 'Crop proof', aspectRatioLockEnabled: false, resetAspectRatioEnabled: true),
      ],
    );
    if (out == null) return null;
    // The cropper always writes a JPEG.
    return (out.path, '${dot < 0 ? name : name.substring(0, dot)}.jpg');
  }

  Future<void> _addFiles(List<(String, String)> files) async {
    final room = _maxProofs - _proofs.length;
    if (files.length > room) _toast('Only $room more proof${room == 1 ? '' : 's'} can be added');
    for (final (path, name) in files.take(room)) {
      final ext = name.split('.').last.toLowerCase();
      if (!_proofExtensions.contains(ext)) {
        _toast('$name is not an image or PDF');
        continue;
      }
      if (await File(path).length() > _maxProofBytes) {
        _toast('$name is over 10 MB');
        continue;
      }
      final p = _Proof(path, name);
      setState(() => _proofs.add(p));
      _upload(p);
    }
  }

  /// Uploads and reads one proof. If the AI read is down the file still
  /// goes to S3, so the user can type the details and submit.
  Future<void> _upload(_Proof p) async {
    final repo = ref.read(paymentSubmissionRepositoryProvider);
    setState(() {
      p
        ..busy = true
        ..error = null
        ..progress = 0
        ..reading = false;
    });
    try {
      final read = await repo.extractProof(p.path, onProgress: (v) {
        if (!mounted) return;
        setState(() {
          p.progress = v;
          if (v >= 1) p.reading = true;
        });
      });
      if (!mounted) return;
      setState(() {
        p.read = read;
        p.url = read.proofUrl;
        _applyRead(p);
      });
      if (p.url.isEmpty) await _fallbackUpload(p);
    } catch (e) {
      // 503 / offline AI: store the file without a read.
      if (!mounted) return;
      setState(() => p.read = PsExtraction(status: 'failed', error: e.toString()));
      await _fallbackUpload(p);
    }
    if (mounted) setState(() => p.busy = false);
  }

  Future<void> _fallbackUpload(_Proof p) async {
    try {
      setState(() => p.reading = false);
      final url = await ref.read(paymentSubmissionRepositoryProvider).uploadProof(p.path, onProgress: (v) {
        if (mounted) setState(() => p.progress = v);
      });
      if (mounted) setState(() => p.url = url);
    } catch (e) {
      if (mounted) setState(() => p.error = e.toString());
    }
  }

  void _removeProof(_Proof p) {
    setState(() => _proofs.remove(p));
    WidgetsBinding.instance.addPostFrameCallback((_) => p.dispose());
  }

  /// Copies what the AI read into the proof's own fields (never over what
  /// the user typed).
  void _applyRead(_Proof p) {
    final r = p.read;
    if (r == null || !r.isOk) return;
    if (r.amount > 0) p.amount.text = _plainAmount(r.amount);
    if (p.date == null && r.txnDate != null && !_isFuture(r.txnDate!)) p.date = r.txnDate;
    if (p.mode == null && r.formMode.isNotEmpty) p.mode = r.formMode.toLowerCase();
    if (p.reference.text.trim().isEmpty && r.txnRef.isNotEmpty) p.reference.text = r.txnRef;
  }

  /// Shown on every proof only when no proof has an amount yet.
  String? _proofAmountError(_Proof p) => _payments.isEmpty ? 'Enter the amount on this proof' : null;

  /// A payment needs its date; a proof without an amount is a supporting page.
  bool _proofOk(_Proof p) => p.date != null;

  /// Proofs that count as payments: stored and with an amount. One left
  /// empty (e.g. a statement's second page) only supports another proof.
  List<_Proof> get _payments => _stored.where((p) => p.amountValue > 0).toList();

  void _toDetails() {
    setState(() => _proofsTried = true);
    if (_payments.isEmpty) return _toast('Enter the amount of at least one payment');
    if (!_payments.every(_proofOk)) return _toast('Pick the date of each payment');
    _go(3);
  }

  Future<void> _pickProofDate(_Proof p) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: p.date ?? today,
      firstDate: DateTime(now.year - 2),
      lastDate: today,
    );
    if (picked != null) setState(() => p.date = picked);
  }

  /// With [aboveBar], floats over this step's bottom bar instead of covering
  /// Continue / Submit (off once the screen is closing).
  void _toast(String m, {bool aboveBar = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(aboveBar
          ? SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, margin: _snackMargin())
          : SnackBar(content: Text(m)));
  }

  /// Room for the bottom bar: summary + button on steps 1–2, button only after.
  EdgeInsets _snackMargin() {
    final bar = switch (_step) {
      0 => _schools.isEmpty ? 0.0 : 112.0,
      1 => _picks.isEmpty ? 0.0 : 112.0,
      _ => 80.0,
    };
    return EdgeInsets.fromLTRB(16, 0, 16, bar == 0 ? 16 : bar + MediaQuery.paddingOf(context).bottom);
  }

  // MARK: Step 4 · Details

  double get _paidTotal => _payments.fold(0.0, (a, p) => a + p.amountValue);

  /// What each ticked invoice gets from this payment, in order.
  List<double> get _settled => settleInOrder([for (final p in _ordered) p.proforma.claimable - p.tdsValue], _paidTotal);

  double get _excess => _paidTotal - _settled.fold(0.0, (a, v) => a + v);

  /// Left unpaid on the ticked invoices after this payment.
  double get _short {
    final settled = _settled;
    final picks = _ordered;
    var short = 0.0;
    for (var i = 0; i < picks.length; i++) {
      short += picks[i].proforma.claimable - picks[i].tdsValue - settled[i];
    }
    return short;
  }

  bool get _amountsDiffer => _excess > 0.005 || _short > 0.005;

  void _prefill() {
    final ai = _ai;
    if (_bank.text.trim().isEmpty && ai != null && ai.payerBank.isNotEmpty) _bank.text = ai.payerBank;
    setState(() {});
  }

  static String _plainAmount(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  static bool _isFuture(DateTime d) {
    final now = DateTime.now();
    return DateTime(d.year, d.month, d.day).isAfter(DateTime(now.year, now.month, now.day));
  }

  /// Last look before sending: amount, what it pays, excess / shortfall.
  Future<bool> _confirmSubmit() async {
    final payments = _payments;
    final n = _picks.length, schools = _pickedSchools;
    final excess = _excess, short = _short;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => PsTheme(
        child: AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          actionsPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          title: const Text('Submit this payment?',
              style: TextStyle(fontFamily: psFont, fontSize: 18, fontWeight: FontWeight.w800, color: psInk)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(color: psTint, borderRadius: BorderRadius.circular(psRadiusControl)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Amount received', style: TextStyle(fontFamily: psFont, fontSize: 12, color: psMuted)),
                    Text(formatRupees(_paidTotal),
                        style: const TextStyle(fontFamily: psFont, fontSize: 24, fontWeight: FontWeight.w800, color: psInk)),
                    if (payments.length > 1)
                      Text('${payments.length} payments',
                          style: const TextStyle(fontFamily: psFont, fontSize: 12.5, color: psSubtle)),
                    const SizedBox(height: 8),
                    Text('For $n invoice${n == 1 ? '' : 's'} · $schools school${schools == 1 ? '' : 's'}',
                        style: const TextStyle(fontFamily: psFont, fontSize: 13.5, fontWeight: FontWeight.w600, color: psBody)),
                  ],
                ),
              ),
              if (excess > 0.005) ...[
                const SizedBox(height: 10),
                PsNote(message: '${formatRupees(excess)} more than the invoices need (excess).'),
              ] else if (short > 0.005) ...[
                const SizedBox(height: 10),
                PsNote(message: '${formatRupees(short)} short: it stays open, to be collected later.'),
              ],
              const SizedBox(height: 12),
              const Text(
                  'Accounts will match it with the bank statement. You can withdraw it while it is pending.',
                  style: TextStyle(fontFamily: psFont, fontSize: 12.5, height: 1.4, color: psMuted)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: TextButton.styleFrom(foregroundColor: psSubtle),
              child: const Text('Review again', style: TextStyle(fontFamily: psFont, fontWeight: FontWeight.w700)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: psBrand,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(psRadiusControl)),
              ),
              child: const Text('Yes, submit', style: TextStyle(fontFamily: psFont, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _tried = true;
      _serverError = null;
    });
    final payments = _payments;
    final needReason = _amountsDiffer && _reason.text.trim().isEmpty;
    if (_picks.isEmpty || !_tdsOk || payments.isEmpty || !payments.every(_proofOk) || needReason || _uploading) return;
    if (!await _confirmSubmit()) return;
    if (!mounted) return;
    final picks = _ordered;
    final first = payments.first;
    final firstRead = first.read?.isOk == true && first.read!.id > 0 ? first.read!.id : null;
    setState(() => _submitting = true);
    try {
      final (created, message) = await ref.read(paymentSubmissionRepositoryProvider).submit(
            SubmitPaymentRequest(
              customerId: picks.first.customer.id,
              invoiceId: picks.first.proforma.id,
              amount: _paidTotal,
              paymentDate: first.date!,
              paymentMethod: first.mode ?? '',
              referenceNumber: first.reference.text.trim(),
              payerBank: _bank.text.trim(),
              notes: _notes.text.trim(),
              proofUrls: [for (final p in _stored) p.url],
              extractionId: firstRead,
              invoices: [
                for (final p in picks)
                  PaymentInvoiceLine(invoiceId: p.proforma.id, customerId: p.customer.id, tdsAmount: p.tdsValue),
              ],
              payments: [
                for (final p in payments)
                  PaymentPart(
                    amount: p.amountValue,
                    paymentDate: p.date!,
                    paymentMethod: p.mode ?? '',
                    referenceNumber: p.reference.text.trim(),
                    proofUrl: p.url,
                    extractionId: p.read?.isOk == true && p.read!.id > 0 ? p.read!.id : null,
                    amountSource: p.amountLocked ? 'ai' : 'manual',
                  ),
              ],
              differenceNote: _amountsDiffer ? _reason.text.trim() : '',
            ),
          );
      if (!mounted) return;
      _toast(message.isEmpty ? 'Payment submitted' : message, aboveBar: false);
      Navigator.pop(context, created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _serverError = e.toString();
      });
    }
  }

  // MARK: Build

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0 && !_submitting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: PsTheme(
        child: Scaffold(
          backgroundColor: psPageBg,
          body: Column(
            children: [
              PsHeader(
                title: 'Submit payment',
                subtitle: 'Step ${_step + 1} of 4 · ${_stepNames[_step]}',
                onBack: _back,
              ),
              _StepBar(current: _step, furthest: _furthest, onTap: _jump),
              Expanded(
                child: AnimatedSwitcher(
                  duration: psReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) {
                    final incoming = child.key == ValueKey(_step);
                    final dx = (incoming == _forward) ? 0.12 : -0.12;
                    return FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(a),
                        child: child,
                      ),
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey(_step),
                    child: switch (_step) {
                      0 => _schoolStep(),
                      1 => _invoiceStep(),
                      2 => _proofStep(),
                      _ => _detailsStep(),
                    },
                  ),
                ),
              ),
              ?_bottomBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _bottomBar() => switch (_step) {
        0 => _schools.isEmpty
            ? null
            : PsBottomBar(
                child: PageWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _summary('${_schools.length} school${_schools.length == 1 ? '' : 's'} selected', ''),
                      const SizedBox(height: 10),
                      PsPrimaryButton(label: 'Continue', onPressed: () => _go(1)),
                    ],
                  ),
                ),
              ),
        1 => _picks.isEmpty
            ? null
            : PsBottomBar(
                child: PageWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _summary(
                        '${_picks.length} invoice${_picks.length == 1 ? '' : 's'} · '
                        '$_pickedSchools school${_pickedSchools == 1 ? '' : 's'}',
                        '${formatRupees(_openTotal)} open',
                      ),
                      const SizedBox(height: 10),
                      PsPrimaryButton(label: 'Continue', onPressed: _tdsOk ? () => _go(2) : null),
                    ],
                  ),
                ),
              ),
        2 => PsBottomBar(
            child: PageWidth(
              child: PsPrimaryButton(
                label: _uploading ? 'Reading the proof…' : 'Continue',
                onPressed: _stored.isEmpty || _uploading ? null : _toDetails,
              ),
            ),
          ),
        _ => PsBottomBar(
            child: PageWidth(
              child: PsPrimaryButton(
                label: 'Submit payment',
                icon: Icons.send_rounded,
                loading: _submitting,
                onPressed: _uploading ? null : _submit,
              ),
            ),
          ),
      };

  /// "2 invoices · 2 schools    ₹37,105 open".
  Widget _summary(String left, String right) => Row(
        children: [
          const Icon(Icons.check_circle_rounded, size: 18, color: psBrand),
          const SizedBox(width: 6),
          Expanded(
            child: Text(left,
                style: const TextStyle(fontFamily: psFont, fontSize: 13.5, fontWeight: FontWeight.w700, color: psInk)),
          ),
          if (right.isNotEmpty)
            Text(right,
                style: const TextStyle(fontFamily: psFont, fontSize: 13.5, fontWeight: FontWeight.w600, color: psSubtle)),
        ],
      );

  Widget _question(String text, {String hint = ''}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: text),
            if (hint.isNotEmpty)
              TextSpan(
                  text: '  $hint',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: psMuted)),
          ]),
          style: const TextStyle(fontFamily: psFont, fontSize: 16, fontWeight: FontWeight.w700, color: psInk),
        ),
      );

  // 1 · Schools
  Widget _schoolStep() {
    final async = ref.watch(psCustomersProvider(_query));
    final side = pageSide(context);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(side, 18, side, 24),
      children: [
        _question('Which schools paid?'),
        const Text('One payment can cover several schools, e.g. a trust paying for its branches.',
            style: TextStyle(fontFamily: psFont, fontSize: 12.5, height: 1.4, color: psMuted)),
        if (_schools.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final c in _schools.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SelectedSchool(customer: c, onRemove: () => _removeSchool(c.id, undo: true)),
            ),
        ],
        const SizedBox(height: 12),
        PsSearchBar(
          controller: _search,
          focusNode: _searchFocus,
          hint: 'School name or dashboard id',
          onChanged: () => setState(() {}),
          onSearch: _runSearch,
          onClear: _clearSearch,
        ),
        const SizedBox(height: 8),
        const Text('Only schools in your team with a pending invoice are listed.',
            style: TextStyle(fontFamily: psFont, fontSize: 12, color: psMuted)),
        const SizedBox(height: 8),
        ...async.when(
          loading: () => const [
            Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator())),
          ],
          error: (e, _) => [PsStateView.error(e, onRetry: () => ref.invalidate(psCustomersProvider(_query)))],
          data: (list) {
            if (list.isEmpty) {
              return [
                PsStateView(
                  icon: Icons.school_outlined,
                  title: _query.isEmpty ? 'No pending invoice' : 'No school found',
                  message: _query.isEmpty
                      ? 'No school in your team has a pending invoice. Raise the PO or ask accounts.'
                      : 'No school matches “$_query” with a pending invoice.',
                ),
              ];
            }
            return [
              for (var i = 0; i < list.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PsAppear(
                    key: ValueKey('c-$_query-${list[i].id}'),
                    index: i,
                    child: _SchoolRow(
                      customer: list[i],
                      selected: _schools.containsKey(list[i].id),
                      onTap: () => _toggleSchool(list[i]),
                    ),
                  ),
                ),
              if (list.length >= 50)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Showing the first 50 — type more to narrow it down.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: psFont, fontSize: 12.5, color: psMuted)),
                ),
            ];
          },
        ),
      ],
    );
  }

  // 2 · Invoices
  Widget _invoiceStep() {
    final side = pageSide(context);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(side, 18, side, 24),
      children: [
        _question('This payment is for', hint: '(tick all that apply)'),
        const Text('Enter the TDS the school deducted on an invoice, if any. Add or remove schools here too.',
            style: TextStyle(fontFamily: psFont, fontSize: 12.5, height: 1.4, color: psMuted)),
        if (_schools.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 24),
            child: PsStateView(
              icon: Icons.school_outlined,
              title: 'No school selected',
              message: 'Add the school (or schools) this payment came from.',
            ),
          ),
        for (final c in _schools.values) ...[
          const SizedBox(height: 14),
          _SchoolHeader(
            customer: c,
            ticked: _picks.values.where((p) => p.customer.id == c.id).length,
            onRemove: () => _removeSchool(c.id, undo: true),
          ),
          const SizedBox(height: 8),
          _invoicesOf(c),
        ],
        const SizedBox(height: 6),
        _AddSchoolButton(onTap: _addSchools),
      ],
    );
  }

  /// One school's open invoices.
  Widget _invoicesOf(PsCustomer c) {
    final async = ref.watch(psProformasProvider(c.id));
    // One invoice → ticked the first time the school is shown.
    final list = async.value;
    if (list != null && list.length == 1 && !_picks.containsKey(list.first.id) && _autoPicked.add(c.id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _schools.containsKey(c.id) && !_picks.containsKey(list.first.id)) {
          setState(() => _picks[list.first.id] = _Pick(c, list.first));
        }
      });
    }
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => PsStateView.error(e, onRetry: () => ref.invalidate(psProformasProvider(c.id))),
      data: (list) => list.isEmpty
          ? const PsNote(message: 'Nothing open: everything already has a submission awaiting the bank.')
          : Column(
              children: [
                for (var i = 0; i < list.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PsAppear(
                      index: i,
                      child: _InvoiceCard(
                        proforma: list[i],
                        pick: _picks[list[i].id],
                        tdsError: _picks[list[i].id] == null ? null : _tdsError(_picks[list[i].id]!),
                        onTap: () => _toggle(c, list[i]),
                        onTdsChanged: () => setState(() {}),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  // 3 · Proof
  Widget _proofStep() {
    final modes = ref.watch(psPaymentModesProvider);
    final options = (modes.value?.isNotEmpty ?? false) ? modes.value! : _fallbackModes;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(pageSide(context), 18, pageSide(context), 24),
      children: [
        _question('Upload the payment proof'),
        Text.rich(
          const TextSpan(children: [
            TextSpan(text: 'UPI screenshot, NEFT advice, cheque photo or deposit slip. For UPI, include the screen that shows the '),
            TextSpan(text: 'UPI Ref No.', style: TextStyle(fontWeight: FontWeight.w700, color: psInk)),
            TextSpan(text: ' Paid in parts (e.g. cheque + UPI)? Upload a proof for each payment.'),
          ]),
          style: const TextStyle(fontFamily: psFont, fontSize: 13.5, height: 1.45, color: psSubtle),
        ),
        const SizedBox(height: 14),
        if (_proofs.isEmpty)
          _pickRow()
        else ...[
          for (final p in _proofs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PsAppear(
                key: ObjectKey(p),
                child: _ProofCard(
                  proof: p,
                  modes: options,
                  showErrors: _proofsTried,
                  amountError: _proofsTried ? _proofAmountError(p) : null,
                  onRemove: _submitting ? null : () => _removeProof(p),
                  onRetry: () => _upload(p),
                  onPickDate: () => _pickProofDate(p),
                  onChanged: () => setState(() {}),
                ),
              ),
            ),
          if (_proofs.length < _maxProofs) ...[
            const SizedBox(height: 4),
            const PsSectionLabel('Add another proof / another payment'),
            _pickRow(compact: true),
          ],
        ],
      ],
    );
  }

  /// Required note when the payment is more or less than the invoices need.
  Widget _reasonField(String label, String hint) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PsFieldLabel(label, required: true),
          TextField(
            controller: _reason,
            maxLines: 3,
            minLines: 2,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontFamily: psFont, fontSize: 15),
            decoration: psInput(hint: hint, error: _tried && _reason.text.trim().isEmpty ? 'Please give the reason' : null),
          ),
        ],
      );

  /// Camera · Gallery · Files. The first proof gets a framed upload panel
  /// with tiles; "add another" uses slim one-line buttons.
  Widget _pickRow({bool compact = false}) {
    final buttons = [
      _PickButton(
          icon: Icons.photo_camera_rounded,
          label: 'Take photo',
          hint: 'Cheque, slip',
          color: psBrand,
          compact: compact,
          onTap: _takePhoto),
      _PickButton(
          icon: Icons.photo_library_rounded,
          label: 'Gallery',
          hint: 'Screenshots',
          color: const Color(0xFF6D4BC3),
          compact: compact,
          onTap: _fromGallery),
      _PickButton(
          icon: Icons.upload_file_rounded,
          label: 'Choose file',
          hint: 'PDF or image',
          color: const Color(0xFFC05621),
          compact: compact,
          onTap: _chooseFile),
    ];
    final row = Row(
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) SizedBox(width: compact ? 8 : 10),
          Expanded(child: buttons[i]),
        ],
      ],
    );
    if (compact) return row;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF1F4FC), Color(0xFFF8F6FE)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: psBrandSoft, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: psBrand.withValues(alpha: 0.12), blurRadius: 10, offset: const Offset(0, 3))],
                ),
                child: const Icon(Icons.cloud_upload_rounded, color: psBrand, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Add the payment proof',
                        style: TextStyle(fontFamily: psFont, fontSize: 15, fontWeight: FontWeight.w700, color: psInk)),
                    SizedBox(height: 1),
                    Text('Image or PDF · up to 10 MB · AI reads it',
                        style: TextStyle(fontFamily: psFont, fontSize: 12, color: psMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          row,
        ],
      ),
    );
  }

  // 4 · Details
  Widget _detailsStep() {
    final payments = _payments;
    final picks = _ordered;
    final settled = _settled;
    final paid = _paidTotal;
    final excess = _excess;
    final ai = _ai;
    final bankFromProof = ai != null && ai.payerBank.isNotEmpty && _bank.text.trim() == ai.payerBank;
    final stillDue = [for (var i = 0; i < picks.length; i++) picks[i].proforma.claimable - picks[i].tdsValue - settled[i]];
    final shortBy = stillDue.fold(0.0, (a, v) => a + v);

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(pageSide(context), 16, pageSide(context), 24),
      children: [
        _TotalBanner(payments: payments, total: paid),
        const SizedBox(height: 20),
        const PsSectionLabel('Payment details'),
        PsFieldLabel("Payer's bank", fromProof: bankFromProof),
        TextField(
          controller: _bank,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.words,
          style: const TextStyle(fontFamily: psFont, fontSize: 15),
          decoration: psInput(hint: 'e.g. State Bank of India'),
        ),
        const SizedBox(height: 16),
        const PsFieldLabel('Notes for accounts'),
        TextField(
          controller: _notes,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontFamily: psFont, fontSize: 15),
          decoration: psInput(hint: 'Anything accounts should know'),
        ),
        const SizedBox(height: 22),
        _question('How this payment settles the invoices'),
        _Settlement(picks: picks, settled: settled, stillDue: stillDue),
        if (excess > 0.005) ...[
          const SizedBox(height: 12),
          _InfoBox(
            children: [
              TextSpan(text: '${formatRupees(paid)} — '),
              TextSpan(text: '${formatRupees(excess)} more', style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(
                  text: ' than the selected invoices. Explain the excess (e.g. advance for the next term or another '
                      'invoice). Accounts will decide where it goes.'),
            ],
          ),
          const SizedBox(height: 12),
          _reasonField('Reason for the excess', 'e.g. advance for Term 2, or the school paid more…'),
        ] else if (shortBy > 0.005) ...[
          const SizedBox(height: 12),
          _InfoBox(
            warn: true,
            children: [
              TextSpan(text: '${formatRupees(shortBy)} short', style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(
                  text: ' of the selected invoices. If the school deducted TDS, enter it against each invoice '
                      '(Invoices step). The rest is treated as '),
              const TextSpan(text: 'to be collected later', style: TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(
                  text: ': explain it below. A part-paid proforma is split into a tax invoice for what is paid and a '
                      'new proforma for the balance.'),
            ],
          ),
          const SizedBox(height: 12),
          _reasonField('Reason for the shortfall', 'e.g. second instalment in January; the balance will be collected…'),
        ],
        if (_tried && payments.isEmpty) ...[
          const SizedBox(height: 14),
          const PsNote(message: 'Add at least one proof (go back to the Proof step).', error: true),
        ],
        if (_serverError != null) ...[
          const SizedBox(height: 14),
          PsNote(message: _serverError!, error: true),
        ],
      ],
    );
  }
}

// MARK: - Widgets

/// Schools · Invoices · Proof · Payment, under the header. Done steps show a
/// tick; any step already reached can be tapped to go back and edit it.
class _StepBar extends StatelessWidget {
  final int current;
  final int furthest;
  final ValueChanged<int> onTap;

  const _StepBar({required this.current, required this.furthest, required this.onTap});

  static const _labels = ['Schools', 'Invoices', 'Proof', 'Payment'];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: psBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _labels.length; i++)
            Expanded(
              child: _StepDot(
                key: ValueKey('step-$i'),
                index: i,
                label: _labels[i],
                done: i < current || (i <= furthest && i != current),
                current: i == current,
                reachable: i <= furthest,
                lineBefore: i > 0,
                lineAfter: i < _labels.length - 1,
                lineBeforeDone: i <= furthest,
                lineAfterDone: i < furthest,
                onTap: i <= furthest && i != current ? () => onTap(i) : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  final int index;
  final String label;
  final bool done;
  final bool current;
  final bool reachable;
  final bool lineBefore;
  final bool lineAfter;
  final bool lineBeforeDone;
  final bool lineAfterDone;
  final VoidCallback? onTap;

  const _StepDot({
    super.key,
    required this.index,
    required this.label,
    required this.done,
    required this.current,
    required this.reachable,
    required this.lineBefore,
    required this.lineAfter,
    required this.lineBeforeDone,
    required this.lineAfterDone,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Widget line(bool show, bool on) => Expanded(
          child: Container(
            height: 2,
            color: !show ? Colors.transparent : (on ? psBrand : psBorder),
          ),
        );
    final Color fill = current || done ? psBrand : Colors.white;
    final Color ring = current || done ? psBrand : (reachable ? psBrandSoft : psStrongBorder);
    return Semantics(
      button: onTap != null,
      selected: current,
      label: 'Step ${index + 1}, $label${done && !current ? ', done' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            children: [
              Row(
                children: [
                  line(lineBefore, lineBeforeDone),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                      border: Border.all(color: ring, width: 2),
                      boxShadow: current
                          ? [BoxShadow(color: psBrand.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 2))]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: done && !current
                        ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                        : Text('${index + 1}',
                            style: TextStyle(
                                fontFamily: psFont,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: current ? Colors.white : (reachable ? psBrand : psMuted))),
                  ),
                  line(lineAfter, lineAfterDone),
                ],
              ),
              const SizedBox(height: 5),
              Text(label,
                  maxLines: 1,
                  style: TextStyle(
                      fontFamily: psFont,
                      fontSize: 12,
                      fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                      color: current ? psInk : (reachable ? psBrand : psMuted))),
            ],
          ),
        ),
      ),
    );
  }
}

/// A school in the search results; tap to tick or untick it.
class _SchoolRow extends StatelessWidget {
  final PsCustomer customer;
  final bool selected;
  final VoidCallback onTap;

  const _SchoolRow({required this.customer, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final count = '${c.proformaCount} pending invoice${c.proformaCount == 1 ? '' : 's'}';
    return Semantics(
      checked: selected,
      child: PsCard(
        onTap: onTap,
        selected: selected,
        child: Row(
          children: [
            _Tick(selected: selected),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.companyName,
                      style: const TextStyle(fontFamily: psFont, fontSize: 14, height: 1.3, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(children: [
                      if (c.dashboardId.isNotEmpty) TextSpan(text: '#${c.dashboardId}', style: psMono),
                      if (c.dashboardId.isNotEmpty) const TextSpan(text: ' · '),
                      TextSpan(text: count),
                    ]),
                    style: const TextStyle(fontFamily: psFont, fontSize: 12, color: psSubtle),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text('Pending', style: TextStyle(fontFamily: psFont, fontSize: 11, color: psMuted)),
                Text(formatRupees(c.pendingTotal),
                    style: const TextStyle(fontFamily: psFont, fontSize: 14, fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Invoices step: a school's name, how many of its invoices are ticked, Remove.
class _SchoolHeader extends StatelessWidget {
  final PsCustomer customer;
  final int ticked;
  final VoidCallback onRemove;

  const _SchoolHeader({required this.customer, required this.ticked, required this.onRemove});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(customer.companyName.toUpperCase(),
                    style: const TextStyle(
                        fontFamily: psFont,
                        fontSize: 12,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: psSubtle)),
                Text(
                  [
                    if (customer.dashboardId.isNotEmpty) '#${customer.dashboardId}',
                    ticked == 0 ? 'nothing ticked' : '$ticked ticked',
                  ].join(' · '),
                  style: TextStyle(
                      fontFamily: psFont, fontSize: 12, color: ticked == 0 ? psWarn : psMuted),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('Remove', style: TextStyle(fontFamily: psFont, fontWeight: FontWeight.w700)),
            style: TextButton.styleFrom(foregroundColor: psDanger, visualDensity: VisualDensity.compact),
          ),
        ],
      );
}

/// Dashed-look "Add school" button under the schools.
class _AddSchoolButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AddSchoolButton({required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(psRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(psRadius),
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(psRadius),
              border: Border.all(color: psBrandSoft, width: 1.5),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_circle_outline_rounded, color: psBrand, size: 20),
                SizedBox(width: 8),
                Text('Add school',
                    style: TextStyle(fontFamily: psFont, fontSize: 15, fontWeight: FontWeight.w700, color: psBrand)),
              ],
            ),
          ),
        ),
      );
}

/// Bottom sheet: search schools and tick / untick them.
class _SchoolPickerSheet extends ConsumerStatefulWidget {
  final Set<int> selected;
  final ValueChanged<PsCustomer> onToggle;

  const _SchoolPickerSheet({required this.selected, required this.onToggle});

  @override
  ConsumerState<_SchoolPickerSheet> createState() => _SchoolPickerSheetState();
}

class _SchoolPickerSheetState extends ConsumerState<_SchoolPickerSheet> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  String _query = '';
  late final Set<int> _selected = {...widget.selected};

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toggle(PsCustomer c) {
    widget.onToggle(c);
    setState(() => _selected.contains(c.id) ? _selected.remove(c.id) : _selected.add(c.id));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(psCustomersProvider(_query));
    final n = _selected.length;
    // Shrinks above the keyboard so Done stays reachable.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 120),
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88 - keyboard,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(color: psStrongBorder, borderRadius: BorderRadius.circular(99)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 6, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Add schools',
                      style: TextStyle(fontFamily: psFont, fontSize: 18, fontWeight: FontWeight.w700, color: psInk)),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: psSubtle),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: PsSearchBar(
              controller: _search,
              focusNode: _focus,
              hint: 'School name or dashboard id',
              onChanged: () => setState(() {}),
              onSearch: () {
                _focus.unfocus();
                setState(() => _query = _search.text.trim());
              },
              onClear: () {
                _search.clear();
                setState(() => _query = '');
              },
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => PsStateView.error(e, onRetry: () => ref.invalidate(psCustomersProvider(_query))),
              data: (list) => list.isEmpty
                  ? PsStateView(
                      icon: Icons.school_outlined,
                      title: 'No school found',
                      message: _query.isEmpty
                          ? 'No school in your team has a pending invoice.'
                          : 'No school matches “$_query” with a pending invoice.',
                    )
                  : ListView.separated(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _SchoolRow(
                        customer: list[i],
                        selected: _selected.contains(list[i].id),
                        onTap: () => _toggle(list[i]),
                      ),
                    ),
            ),
          ),
          PsBottomBar(
            child: PsPrimaryButton(
              label: n == 0 ? 'Done' : 'Done · $n school${n == 1 ? '' : 's'} selected',
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Square tick box.
class _Tick extends StatelessWidget {
  final bool selected;
  const _Tick({required this.selected});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: selected ? psBrand : Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? psBrand : const Color(0xFF939DAE), width: 2),
        ),
        child: selected ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
      );
}

/// A ticked school with Remove.
class _SelectedSchool extends StatelessWidget {
  final PsCustomer customer;
  final VoidCallback onRemove;
  const _SelectedSchool({required this.customer, required this.onRemove});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(color: psTint, borderRadius: BorderRadius.circular(psRadiusControl)),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: customer.companyName),
                  if (customer.dashboardId.isNotEmpty)
                    TextSpan(
                        text: '  #${customer.dashboardId}',
                        style: psMono.copyWith(fontSize: 12, fontWeight: FontWeight.w400, color: psMuted)),
                ]),
                style: const TextStyle(fontFamily: psFont, fontSize: 14, height: 1.3, fontWeight: FontWeight.w700, color: psInk),
              ),
            ),
            TextButton(
              onPressed: onRemove,
              style: TextButton.styleFrom(foregroundColor: psDanger),
              child: const Text('Remove', style: TextStyle(fontFamily: psFont, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

/// An open invoice of a school: tick it, then enter the TDS deducted on it.
class _InvoiceCard extends StatelessWidget {
  final PsProforma proforma;

  /// Set when ticked.
  final _Pick? pick;
  final String? tdsError;
  final VoidCallback onTap;
  final VoidCallback onTdsChanged;

  const _InvoiceCard({
    required this.proforma,
    required this.pick,
    required this.tdsError,
    required this.onTap,
    required this.onTdsChanged,
  });

  static const _radius = 16.0;

  @override
  Widget build(BuildContext context) {
    final p = proforma;
    final selected = pick != null;
    final meta = [psDate(p.invoiceDate), p.period].where((e) => e.isNotEmpty).join(' · ');
    final tds = pick?.tdsValue ?? 0;
    return Semantics(
      checked: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF7F9FE) : Colors.white,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: selected ? psBrand : psBorder, width: selected ? 1.6 : 1),
          boxShadow: selected
              ? [BoxShadow(color: psBrand.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 3))]
              : psShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(_radius),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(padding: const EdgeInsets.only(top: 1), child: _Tick(selected: selected)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.invoiceNumber,
                                style: psMono.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: psInk)),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                p.isTaxInvoice
                                    ? const PsChip(label: 'Tax invoice', background: psSuccessBg, foreground: psSuccess)
                                    : const PsChip(label: 'Proforma', background: psWarnBg, foreground: psWarn),
                                if (meta.isNotEmpty)
                                  Text(meta, style: const TextStyle(fontFamily: psFont, fontSize: 12, color: psMuted)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('OPEN',
                              style: TextStyle(
                                  fontFamily: psFont,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: psMuted)),
                          const SizedBox(height: 1),
                          Text(formatRupees(p.claimable),
                              style: const TextStyle(
                                  fontFamily: psFont, fontSize: 17, fontWeight: FontWeight.w800, color: psInk)),
                          if ((p.total - p.claimable).abs() > 0.005)
                            Text('of ${formatRupees(p.total)}',
                                style: const TextStyle(fontFamily: psFont, fontSize: 11.5, color: psMuted)),
                        ],
                      ),
                    ],
                  ),
                  if (p.submittedPending > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 34, top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: psWarnBg, borderRadius: BorderRadius.circular(20)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.hourglass_top_rounded, size: 13, color: psWarn),
                              const SizedBox(width: 4),
                              Text('${formatRupees(p.submittedPending)} awaiting bank',
                                  style: const TextStyle(
                                      fontFamily: psFont, fontSize: 11.5, fontWeight: FontWeight.w600, color: psWarn)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (pick != null) ...[
                    const SizedBox(height: 12),
                    // Taps here edit the TDS; they must not untick the card.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: Container(
                        margin: const EdgeInsets.only(left: 34),
                        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: psBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('TDS deducted',
                                        style: TextStyle(
                                            fontFamily: psFont, fontSize: 13, fontWeight: FontWeight.w700, color: psBody)),
                                    const SizedBox(height: 1),
                                    Text(
                                      tds > 0 ? 'Due ${formatRupees(p.claimable - tds)}' : 'Optional',
                                      style: const TextStyle(fontFamily: psFont, fontSize: 11.5, color: psMuted),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 132,
                              child: _AmountField(
                                controller: pick!.tds,
                                error: tdsError,
                                onChanged: onTdsChanged,
                                dense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "₹47,200 Cheque + ₹5,000 UPI = Total ₹52,200".
class _TotalBanner extends StatelessWidget {
  final List<_Proof> payments;
  final double total;
  const _TotalBanner({required this.payments, required this.total});

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final p in payments)
        '${formatRupees(p.amountValue)}${(p.mode ?? '').isEmpty ? '' : ' ${paymentModeLabel(p.mode!)}'}',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: psTint, borderRadius: BorderRadius.circular(psRadius)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(children: [
              if (parts.length > 1) TextSpan(text: '${parts.join(' + ')} = '),
              const TextSpan(text: 'Total '),
              TextSpan(text: formatRupees(total), style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
            style: const TextStyle(fontFamily: psFont, fontSize: 15, height: 1.35, color: psInk),
          ),
          if (parts.length > 1) ...[
            const SizedBox(height: 4),
            const Text(
                'Each proof is matched to its own bank credit; the receipts are posted once all of them are in the bank.',
                style: TextStyle(fontFamily: psFont, fontSize: 12, height: 1.35, color: psMuted)),
          ],
        ],
      ),
    );
  }
}

/// Per invoice: Open, TDS, From this payment, Still due; then the totals.
class _Settlement extends StatelessWidget {
  final List<_Pick> picks;
  final List<double> settled;
  final List<double> stillDue;

  const _Settlement({required this.picks, required this.settled, required this.stillDue});

  static String _money(double v) => v.abs() < 0.005 ? '—' : formatRupees(v);

  Widget _cell(String label, String value, {bool bold = false, TextAlign align = TextAlign.right, Color color = psInk}) =>
      Expanded(
        child: Column(
          crossAxisAlignment: align == TextAlign.right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            // Same height for one- and two-line labels keeps the figures in line.
            SizedBox(
              height: 28,
              child: Align(
                alignment: align == TextAlign.right ? Alignment.bottomRight : Alignment.bottomLeft,
                child: Text(label,
                    textAlign: align,
                    style: const TextStyle(
                        fontFamily: psFont, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: psMuted)),
              ),
            ),
            const SizedBox(height: 2),
            Text(value,
                textAlign: align,
                style: TextStyle(
                    fontFamily: psFont,
                    fontSize: 13.5,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: color)),
          ],
        ),
      );

  Widget _numbers(double open, double tds, double from, double due, {bool bold = false}) => Row(
        children: [
          _cell('OPEN', formatRupees(open), bold: bold, align: TextAlign.left),
          _cell('TDS', _money(tds), bold: bold),
          _cell('FROM THIS\nPAYMENT', formatRupees(from), bold: true),
          _cell('STILL\nDUE', _money(due), bold: bold, color: due > 0.005 ? psWarn : psInk),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final open = picks.fold(0.0, (a, p) => a + p.proforma.claimable);
    final tds = picks.fold(0.0, (a, p) => a + p.tdsValue);
    final from = settled.fold(0.0, (a, v) => a + v);
    final due = stillDue.fold(0.0, (a, v) => a + v);
    return PsCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < picks.length; i++) ...[
            if (i > 0) const Divider(height: 22, color: psBorder),
            Text(picks[i].proforma.invoiceNumber,
                style: psMono.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: psInk)),
            Text(picks[i].customer.companyName,
                style: const TextStyle(fontFamily: psFont, fontSize: 12.5, height: 1.3, color: psSubtle)),
            const SizedBox(height: 8),
            _numbers(picks[i].proforma.claimable, picks[i].tdsValue, settled[i], stillDue[i]),
          ],
          if (picks.length > 1) ...[
            const Divider(height: 24, thickness: 1.5, color: psStrongBorder),
            const Text('Total',
                style: TextStyle(fontFamily: psFont, fontSize: 13.5, fontWeight: FontWeight.w800, color: psInk)),
            const SizedBox(height: 6),
            _numbers(open, tds, from, due, bold: true),
          ],
        ],
      ),
    );
  }
}

/// Light blue explanation box.
class _InfoBox extends StatelessWidget {
  final List<InlineSpan> children;

  /// Amber (shortfall) instead of blue.
  final bool warn;
  const _InfoBox({required this.children, this.warn = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: warn ? psWarnBg : psTint,
          borderRadius: BorderRadius.circular(psRadiusControl),
          border: Border.all(color: warn ? const Color(0xFFF5D491) : psBrandSoft),
        ),
        child: Text.rich(
          TextSpan(children: children),
          style: TextStyle(fontFamily: psFont, fontSize: 13.5, height: 1.4, color: warn ? psWarn : psBrandDark),
        ),
      );
}

/// ₹ amount box.
class _AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String? error;
  final VoidCallback onChanged;

  /// Placeholder; when not "0" the ₹ shows only once something is typed.
  final String hint;

  /// Short inline box (TDS on an invoice card).
  final bool dense;

  const _AmountField({
    required this.controller,
    required this.error,
    required this.onChanged,
    this.hint = '0',
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
        onChanged: (_) => onChanged(),
        style: TextStyle(fontFamily: psFont, fontSize: dense ? 15 : 16, fontWeight: FontWeight.w600),
        decoration: psInput(
          hint: hint,
          prefix: hint != '0' && controller.text.isEmpty
              ? const SizedBox(width: 12)
              : const Padding(
                  padding: EdgeInsets.only(left: 12, right: 4),
                  child: Text('₹', style: TextStyle(fontFamily: psFont, fontSize: 16, color: psSubtle)),
                ),
          error: error,
        ).copyWith(
          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          contentPadding: dense ? const EdgeInsets.fromLTRB(0, 9, 12, 9) : null,
          // A worded hint has to fit a half-width field.
          hintStyle: hint == '0'
              ? null
              : const TextStyle(fontFamily: psFont, fontSize: 15, fontWeight: FontWeight.w400, color: psMuted),
        ),
      );
}

class _PickButton extends StatelessWidget {
  final IconData icon;
  final String label;

  /// One or two words under the label on the big tiles.
  final String hint;
  final Color color;
  final VoidCallback onTap;

  /// Slim one-line button for "Add another proof".
  final bool compact;
  const _PickButton({
    required this.icon,
    required this.label,
    required this.hint,
    required this.color,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(compact ? 12 : 14);
    return Material(
      color: Colors.white,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        splashColor: color.withValues(alpha: 0.10),
        child: Ink(
          decoration: BoxDecoration(
            // Filled, or the shadow shows through as grey.
            color: Colors.white,
            borderRadius: radius,
            border: Border.all(color: compact ? psBrandSoft : psBorder),
            boxShadow: compact ? null : psShadow,
          ),
          child: compact
              ? SizedBox(
                  height: 46,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 17, color: color),
                          const SizedBox(width: 5),
                          // Small enough that all three fit at 360 wide (same size, none shrunk).
                          Text(label,
                              maxLines: 1,
                              style: const TextStyle(
                                  fontFamily: psFont, fontSize: 12.5, fontWeight: FontWeight.w700, color: psInk)),
                        ],
                      ),
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
                  child: Column(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: color, size: 23),
                      ),
                      const SizedBox(height: 10),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label,
                            maxLines: 1,
                            style: const TextStyle(
                                fontFamily: psFont, fontSize: 14, fontWeight: FontWeight.w700, color: psInk)),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(hint,
                            maxLines: 1, style: const TextStyle(fontFamily: psFont, fontSize: 11.5, color: psMuted)),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// One proof = one payment: file, upload / read status, what the AI read,
/// its warnings, then this payment's amount, date, mode and reference.
class _ProofCard extends StatelessWidget {
  final _Proof proof;
  final List<Paymentmodemodel> modes;
  final bool showErrors;
  final String? amountError;
  final VoidCallback? onRemove;
  final VoidCallback onRetry;
  final VoidCallback onPickDate;
  final VoidCallback onChanged;

  const _ProofCard({
    required this.proof,
    required this.modes,
    required this.showErrors,
    required this.amountError,
    required this.onRemove,
    required this.onRetry,
    required this.onPickDate,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = proof;
    final r = p.read;
    final (status, color) = p.error != null
        ? ("Couldn't upload · ${p.error}", psDanger)
        : p.busy
            ? (p.reading ? 'Reading the proof…' : 'Uploading ${(p.progress * 100).round()}%', psBrand)
            : r == null
                ? ('Uploaded · type the details below', psSuccess)
                : r.isOk
                    ? ('', psSuccess)
                    : r.notAProof
                        ? ('', psWarn)
                        : ("Uploaded · couldn't read it, type the details below", psWarn);
    final ready = !p.busy && p.url.isNotEmpty;
    final modeValue = modes.any((m) => m.value.toLowerCase() == p.mode) ? p.mode : null;

    final amountField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PsFieldLabel('Amount', required: true, fromProof: p.amountLocked, compact: true),
        p.amountLocked
            ? InputDecorator(
                // Lock in the same slot as Date's calendar icon: same height, and it shows it can't be edited.
                decoration: psInput(
                  suffix: const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(Icons.lock_outline_rounded, color: psMuted, size: 18),
                  ),
                ).copyWith(
                  fillColor: psNeutralBg,
                  suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 20),
                ),
                child: Text(formatRupees(p.amountValue),
                    style: const TextStyle(fontFamily: psFont, fontSize: 15, fontWeight: FontWeight.w700)),
              )
            : _AmountField(controller: p.amount, error: amountError, onChanged: onChanged, hint: 'Amount on this proof'),
      ],
    );
    final dateField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Needed once this proof is a payment (has an amount).
        PsFieldLabel('Date', required: p.amountValue > 0, compact: true),
        InkWell(
          onTap: onPickDate,
          borderRadius: BorderRadius.circular(psRadiusControl),
          child: InputDecorator(
            decoration: psInput(
              hint: 'Pick date',
              error: showErrors && p.date == null && p.amountValue > 0 ? 'Pick the date' : null,
              suffix: const Padding(
                padding: EdgeInsets.only(right: 10),
                child: Icon(Icons.event_rounded, color: psSubtle, size: 20),
              ),
            ).copyWith(suffixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 20)),
            isEmpty: p.date == null,
            // One line, same height as Amount; shrinks rather than wraps.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(psDate(p.date),
                  maxLines: 1,
                  style: const TextStyle(fontFamily: psFont, fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ],
    );
    final modeField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PsFieldLabel('Mode', compact: true),
        DropdownButtonFormField<String>(
          initialValue: modeValue,
          isExpanded: true,
          hint: const Text('Select', style: TextStyle(fontFamily: psFont, color: psMuted)),
          decoration: psInput(),
          borderRadius: BorderRadius.circular(psRadiusControl),
          items: [
            for (final m in modes)
              DropdownMenuItem(
                value: m.value.toLowerCase(),
                child: Text(m.label.isEmpty ? paymentModeLabel(m.value) : m.label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: psFont, fontSize: 15, fontWeight: FontWeight.w600, color: psInk)),
              ),
          ],
          onChanged: (v) {
            p.mode = v;
            onChanged();
          },
        ),
      ],
    );
    final helper = PsHelperText(p.amountLocked
        ? 'Amount is read from the proof and cannot be changed. Upload the correct proof if it is wrong.'
        : 'The AI could not read the amount — type the amount on this proof (accounts will see it was typed), or '
            'leave it empty if this page only supports another proof.');

    return PsCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(p.isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                  size: 20, color: p.isPdf ? psDanger : psBrand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: psFont, fontSize: 14, fontWeight: FontWeight.w600, color: psBrand)),
              ),
              if (p.error != null)
                IconButton(
                  tooltip: 'Retry',
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, color: psBrand),
                ),
              TextButton(
                onPressed: p.busy ? null : onRemove,
                style: TextButton.styleFrom(foregroundColor: psDanger),
                child: const Text('Remove', style: TextStyle(fontFamily: psFont, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        if (p.busy) ...[
                          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(status,
                              style: TextStyle(fontFamily: psFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
                        ),
                      ],
                    ),
                  ),
                if (p.busy && !p.reading)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: p.progress, minHeight: 4, backgroundColor: psTint),
                    ),
                  ),
                if (!p.busy && r != null && r.notAProof)
                  const PsNote(message: 'This does not look like a payment proof.'),
                if (r != null && r.isOk) _ReadGrid(read: r),
                if (r != null && r.isOk)
                  for (final w in r.warnings) ...[
                    const SizedBox(height: 8),
                    PsNote(message: w),
                  ],
                if (ready) ...[
                  const SizedBox(height: 12),
                  // AI amount (locked): Amount | Date, then Mode. Typed amount:
                  // full-width Amount so its hint fits, then Date | Mode.
                  if (p.amountLocked) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: amountField), const SizedBox(width: 10), Expanded(child: dateField)],
                    ),
                    helper,
                    const SizedBox(height: 12),
                    modeField,
                  ] else ...[
                    amountField,
                    helper,
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: dateField), const SizedBox(width: 10), Expanded(child: modeField)],
                    ),
                  ],
                  const SizedBox(height: 12),
                  const PsFieldLabel('Reference (UTR / UPI Ref / cheque / slip no.)', compact: true),
                  TextField(
                    controller: p.reference,
                    textCapitalization: TextCapitalization.characters,
                    style: psMono.copyWith(fontSize: 15, color: psInk),
                    decoration: psInput(hint: 'Helps match the bank credit'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What the AI read from one proof.
class _ReadGrid extends StatelessWidget {
  final PsExtraction read;
  const _ReadGrid({required this.read});

  Widget _item(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: const TextStyle(
                  fontFamily: psFont, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: psBrand)),
          const SizedBox(height: 2),
          Text(value.isEmpty ? '—' : value,
              style: const TextStyle(fontFamily: psFont, fontSize: 13.5, height: 1.3, color: psInk)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final r = read;
    final paidTo = [r.payeeName, r.payeeAccount].where((e) => e.isNotEmpty).join(' · ');
    final items = [
      _item('Amount', r.amount > 0 ? formatRupees(r.amount) : ''),
      _item('Date', psDate(r.txnDate)),
      _item('Mode', paymentModeLabel(r.paymentMode)),
      _item('Status', r.txnStatus),
      _item('Paid to', paidTo),
      _item('AI confidence', '${(r.confidence * 100).round()}%'),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: psTint,
        borderRadius: BorderRadius.circular(psRadiusControl),
        border: Border.all(color: psBrandSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: items[i]),
                const SizedBox(width: 10),
                Expanded(child: items[i + 1]),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
