import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_cropper_platform_interface/image_cropper_platform_interface.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:sssbuddy/auth/model/FinancialYearModel.dart';
import 'package:sssbuddy/auth/model/PaymentSubmissionModel.dart';
import 'package:sssbuddy/core/network/DioClient.dart';
import 'package:sssbuddy/provider/user_session_provider.dart';
import 'package:sssbuddy/repository/payment_submission_repository.dart';
import 'package:sssbuddy/view/payment_submission/payment_submission_detail_view.dart';
import 'package:sssbuddy/view/payment_submission/payment_submissions_view.dart';
import 'package:sssbuddy/view/payment_submission/payment_submit_view.dart';
import 'package:sssbuddy/viewModel/payment_submission_viewmodel.dart';

// ── Fakes ──────────────────────────────────────────────────────────────

class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> calls = [];
  Map<String, dynamic> Function(RequestOptions o) reply = (_) => {'status': 'success', 'data': []};
  int statusCode = 200;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    calls.add(o);
    return ResponseBody.fromString(jsonEncode(reply(o)), statusCode, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _FakeDioClient implements DioClient {
  final Dio _dio;
  _FakeDioClient(_Adapter a) : _dio = Dio(BaseOptions(baseUrl: 'https://api.test/'))..httpClientAdapter = a;
  @override
  Dio get dio => _dio;
  @override
  Future<String?> getToken() async => 'tkn';
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _pendingJson = {
  'id': 501,
  'customerId': 499,
  'customerName': 'Akila Bharathi Matriculation School, Poyyur',
  'invoiceId': 17188,
  'invoiceNumber': 'PRO/25661/E/10/26-27',
  'invoiceStatus': 'pending',
  'amount': '20650.00',
  'paymentDate': '2026-11-20',
  'paymentMethod': 'upi',
  'referenceNumber': '632412345678',
  'payerBank': 'State Bank of India',
  'status': 'pending',
  'bankTxn': null,
  'submittedAt': '2026-11-24T05:11:00.000Z',
  'submittedBy': 42,
  'submittedByName': 'Venkataravi C R',
  'source': 'app',
  'supportingDocs': [
    {'url': 'https://s3.test/PROOF_1.jpg'},
  ],
};

class _FakeRepo implements PaymentSubmissionRepository {
  List<PaymentSubmission> rows = [PaymentSubmission.fromJson(_pendingJson)];
  final List<String> statuses = [];
  final List<String> searches = [];
  final List<int> withdrawn = [];

  @override
  Future<PsPage> fetchSubmissions({
    String status = '',
    bool mine = true,
    int page = 1,
    int limit = 25,
    String search = '',
  }) async {
    statuses.add(status);
    searches.add(search);
    return PsPage(
      items: rows
          .where((r) => status.isEmpty || r.status == status)
          .where((r) => search.isEmpty || r.customerName.toLowerCase().contains(search.toLowerCase()))
          .toList(),
      page: 1,
      totalPages: 1,
    );
  }

  final List<String> schoolSearches = [];

  @override
  Future<List<PsCustomer>> fetchCustomers({String search = ''}) async {
    schoolSearches.add(search);
    return _customers.where((c) => search.isEmpty || c.companyName.toLowerCase().contains(search.toLowerCase())).toList();
  }

  static const _customers = [
    PsCustomer(id: 499, companyName: 'Akila Bharathi Matriculation School', dashboardId: '2662', proformaCount: 1, pendingTotal: 20650),
    PsCustomer(id: 512, companyName: 'Green Park School', dashboardId: '3101', proformaCount: 2, pendingTotal: 30000),
  ];

  @override
  Future<List<PsProforma>> fetchProformas(int customerId) async => customerId == 512
      ? const [
          PsProforma(id: 17301, invoiceNumber: 'PRO/30001/E/11/26-27', total: 20000, claimable: 20000),
          PsProforma(id: 17302, invoiceNumber: 'PRO/30002/E/11/26-27', total: 10000, claimable: 10000),
        ]
      : const [
          PsProforma(id: 17188, invoiceNumber: 'PRO/25661/E/10/26-27', total: 20650, claimable: 10650, submittedPending: 10000),
        ];

  final List<SubmitPaymentRequest> submitted = [];

  @override
  Future<(PaymentSubmission, String)> submit(SubmitPaymentRequest req) async {
    submitted.add(req);
    return (rows.first, 'Payment submitted');
  }

  @override
  Future<List<Paymentmodemodel>> fetchPaymentModes() async => [Paymentmodemodel(value: 'upi', label: 'UPI')];

  @override
  Future<PaymentSubmission> fetchSubmission(int id) async => rows.firstWhere((r) => r.id == id);

  @override
  Future<void> withdraw(int id) async {
    withdrawn.add(id);
    rows = [PaymentSubmission.fromJson({..._pendingJson, 'status': 'withdrawn'})];
  }

  final List<String> extracted = [];
  PsExtraction extraction = const PsExtraction(status: 'ok', proofUrl: 'https://s3/proof.jpg');

  @override
  Future<String> uploadProof(String path, {void Function(double)? onProgress}) async => 'https://s3/typed.jpg';

  @override
  Future<PsExtraction> extractProof(String path, {void Function(double)? onProgress}) async {
    extracted.add(path);
    return extraction;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Camera that "takes" [path].
class _FakeCamera extends ImagePickerPlatform {
  final String path;
  final List<ImageSource> sources = [];
  _FakeCamera(this.path);
  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async {
    sources.add(source);
    return XFile(path, name: 'IMG_1.heic');
  }
}

/// Cropper that returns [croppedPath], or null (cancelled) when it's null.
class _FakeCropper extends ImageCropperPlatform {
  final String? croppedPath;
  final List<String> sources = [];
  _FakeCropper(this.croppedPath);
  @override
  Future<CroppedFile?> cropImage({
    required String sourcePath,
    int? maxWidth,
    int? maxHeight,
    CropAspectRatio? aspectRatio,
    ImageCompressFormat compressFormat = ImageCompressFormat.jpg,
    int compressQuality = 90,
    List<PlatformUiSettings>? uiSettings,
  }) async {
    sources.add(sourcePath);
    return croppedPath == null ? null : CroppedFile(croppedPath!);
  }
}

class _Session extends UserSessionNotifier {
  final String userId;
  _Session(this.userId);
  @override
  Future<UserSession?> build() async => UserSession(
        employeeName: 'Venkataravi C R',
        employeeId: 'E1',
        employeerole: '',
        schoolUserId: '',
        userId: userId,
        token: 'tkn',
      );
}

Widget _app(_FakeRepo repo, Widget home, {String userId = '42'}) => ProviderScope(
      overrides: [
        paymentSubmissionRepositoryProvider.overrideWithValue(repo),
        userSessionProvider.overrideWith(() => _Session(userId)),
      ],
      child: MaterialApp(home: home),
    );

Future<void> _phone(WidgetTester t) async {
  t.view.physicalSize = const Size(1170, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

void main() {
  group('Model', () {
    test('status chip follows status + bankTxn', () {
      SubmissionStage stage(Map<String, dynamic> extra) =>
          PaymentSubmission.fromJson({..._pendingJson, ...extra}).stage;
      expect(stage({}), SubmissionStage.awaitingBank);
      expect(stage({'bankTxn': {'status': 'suggested', 'amount': '20650.00', 'valueDate': '2026-11-21'}}),
          SubmissionStage.foundInBank);
      expect(stage({'status': 'done'}), SubmissionStage.receipted);
      expect(stage({'status': 'rejected'}), SubmissionStage.rejected);
      expect(stage({'status': 'withdrawn'}), SubmissionStage.withdrawn);
    });

    test('status label is the API status, readable', () {
      String label(String st) => PaymentSubmission.fromJson({'id': 1, 'status': st}).statusLabel;
      expect(label('pending'), 'Pending');
      expect(label('DONE'), 'Done');
      expect(label('in_review'), 'In review');
      expect(PaymentSubmission.fromJson({'id': 1}).statusLabel, 'Pending');
      expect(PaymentSubmission.fromJson({'id': 1, 'status': {'label': 'Under review'}}).statusLabel, 'Under review');
    });

    test('amounts are parsed from strings; ₹ uses Indian grouping', () {
      final s = PaymentSubmission.fromJson(_pendingJson);
      expect(s.amount, 20650);
      expect(formatRupees(1917500), '₹19,17,500');
      expect(formatRupees(19175.5), '₹19,175.50');
      expect(parseAmount('19175.00'), 19175);
      expect(parseAmount(null), 0);
      expect(s.supportingDocs, ['https://s3.test/PROOF_1.jpg']);
    });

    test('withdraw only for the submitter while pending', () {
      final s = PaymentSubmission.fromJson(_pendingJson);
      expect(s.canWithdraw('42'), isTrue);
      expect(s.canWithdraw('7'), isFalse);
      expect(PaymentSubmission.fromJson({..._pendingJson, 'status': 'done'}).canWithdraw('42'), isFalse);
    });

    test('proforma, customer and AI read parse the documented shapes', () {
      final p = PsProforma.fromJson({
        'id': 17020,
        'invoiceNumber': 'PRO/25390/E/08/26-27',
        'invoiceDate': '2026-08-01',
        'periodStart': '2026-06-01',
        'periodEnd': '2026-08-31',
        'total': '20650',
        'pendingAmount': '20650.00',
        'submittedPending': '10000.00',
        'claimable': 10650,
      });
      expect(p.claimable, 10650);
      expect(p.submittedPending, 10000);
      expect(p.period, 'Jun–Aug 2026');

      final c = PsCustomer.fromJson({
        'id': 2484,
        'companyName': 'AKD Matriculation School',
        'dashboardId': '6494',
        'proformaCount': 1,
        'pendingTotal': '19175.00',
      });
      expect((c.id, c.pendingTotal, c.dashboardId), (2484, 19175.0, '6494'));

      final r = PsExtraction.fromJson({
        'id': 41,
        'status': 'ok',
        'paymentMode': 'cash_deposit',
        'txnRef': '632412345678',
        'txnDate': '2026-11-20',
        'amount': 20650,
        'confidence': 0.95,
        'warnings': ['Paid to account …7739, which is not one of our bank accounts.'],
        'proofUrl': 'https://s3.test/PROOF_1.jpg',
      });
      expect(r.isOk, isTrue);
      expect(r.formMode, 'cash');
      expect(r.txnDate, DateTime(2026, 11, 20));
      expect(r.warnings, hasLength(1));
    });

    test('submit body matches the API', () {
      final body = SubmitPaymentRequest(
        customerId: 499,
        invoiceId: 17188,
        amount: 20650,
        paymentDate: DateTime(2026, 11, 20),
        paymentMethod: 'upi',
        referenceNumber: '632412345678',
        payerBank: 'State Bank of India',
        proofUrls: const ['https://s3.test/PROOF_1.jpg'],
        extractionId: 41,
      ).toJson();
      expect(body, {
        'customerId': 499,
        'invoiceId': 17188,
        'amount': 20650,
        'paymentDate': '2026-11-20',
        'paymentMethod': 'upi',
        'referenceNumber': '632412345678',
        'payerBank': 'State Bank of India',
        'notes': '',
        'proofUrls': ['https://s3.test/PROOF_1.jpg'],
        'extractionId': 41,
      });
    });
  });

  // POST /payment-submissions response with two invoices (one with TDS).
  final multiJson = {
    ..._pendingJson,
    'id': 3,
    'customerId': 2484,
    'invoiceId': 17115,
    'amount': '19175.00',
    'customerName': 'AKD Matriculation School, Alambadi, Villupuram',
    'dashboardId': '6494',
    'invoiceNumber': 'PRO/25476/E/09/26-27',
    'invoiceStatus': 'proforma',
    'amountSource': 'ai',
    'invoicesTotal': '34175.00',
    'tdsTotal': '300.00',
    'excessAmount': '0.00',
    'laterAmount': '0.00',
    'differenceNote': null,
    'invoices': [
      {
        'invoiceId': 17115,
        'invoiceNumber': 'PRO/25476/E/09/26-27',
        'invoiceStatus': 'proforma',
        'customerId': 2484,
        'customerName': 'AKD Matriculation School, Alambadi, Villupuram',
        'claimedAmount': '19175.00',
        'tdsAmount': '0.00',
        'cashAmount': '19175.00',
      },
      {
        'invoiceId': 17321,
        'invoiceNumber': '1092/E/10/26-27',
        'invoiceStatus': 'active',
        'claimedAmount': '15000.00',
        'tdsAmount': '300.00',
        'cashAmount': '14700.00',
      },
    ],
    'warnings': [],
  };

  test('submission with several invoices, TDS and totals', () {
    final s = PaymentSubmission.fromJson(multiJson);
    expect((s.isMulti, s.invoices.length, s.dashboardId, s.amountSource), (true, 2, '6494', 'ai'));
    expect((s.invoicesTotal, s.tdsTotal, s.excessAmount, s.laterAmount, s.differenceNote), (34175.0, 300.0, 0.0, 0.0, ''));
    final b = s.invoices[1];
    expect((b.invoiceId, b.isTaxInvoice, b.customerName, b.claimedAmount, b.tdsAmount, b.cashAmount),
        (17321, true, '', 15000.0, 300.0, 14700.0));
    expect(s.invoiceSummary, 'PRO/25476/E/09/26-27 +1 more');
    expect(PaymentSubmission.fromJson(_pendingJson).invoiceSummary, 'PRO/25661/E/10/26-27', reason: 'old shape');
  });

  test('submit body lists every invoice with its TDS', () {
    final body = SubmitPaymentRequest(
      customerId: 499,
      invoiceId: 17188,
      amount: 29999.5,
      paymentDate: DateTime(2026, 12, 1),
      invoices: const [
        PaymentInvoiceLine(invoiceId: 17188, customerId: 499),
        PaymentInvoiceLine(invoiceId: 17301, customerId: 512, tdsAmount: 300),
      ],
    ).toJson();
    expect(body['amount'], 29999.5);
    expect(body['invoices'], [
      {'invoiceId': 17188, 'customerId': 499, 'tdsAmount': 0},
      {'invoiceId': 17301, 'customerId': 512, 'tdsAmount': 300},
    ]);
  });

  test('a payment settles invoices in order; the rest is excess', () {
    expect(settleInOrder([12105, 12105, 15000], 52200), [12105, 12105, 15000], reason: '₹12,990 excess');
    expect(settleInOrder([12105, 12105, 15000], 5000), [5000, 0, 0]);
    expect(settleInOrder([10650, 19700], 25000), [10650, 14350]);
  });

  group('Repository HTTP', () {
    late _Adapter adapter;
    late PaymentSubmissionRepository repo;
    setUp(() {
      adapter = _Adapter();
      repo = PaymentSubmissionRepository(_FakeDioClient(adapter));
    });

    test('list = GET /payment-submissions with filters, bearer and paging', () async {
      adapter.reply = (_) => {
            'status': 'success',
            'data': [_pendingJson],
            'pagination': {'page': 1, 'totalPages': 3},
          };
      final page = await repo.fetchSubmissions(status: 'pending', mine: false);
      final o = adapter.calls.single;
      expect(o.method, 'GET');
      expect(o.path, 'api/mobile/payment-submissions');
      expect(o.headers['Authorization'], 'Bearer tkn');
      expect(o.queryParameters, {'status': 'pending', 'mine': false, 'page': 1, 'limit': 25});

      await repo.fetchSubmissions(search: 'PRO/25661');
      expect(adapter.calls.last.queryParameters['search'], 'PRO/25661');
      expect(page.items.single.id, 501);
      expect(page.totalPages, 3);
    });

    test('403 reaches the screen as ApiException(403) for the no-access state', () async {
      adapter
        ..statusCode = 403
        ..reply = (_) => {'status': 'error', 'message': 'Forbidden'};
      await expectLater(
        repo.fetchSubmissions(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403)),
      );
    });

    test('customers, proformas, detail and withdraw paths', () async {
      adapter.reply = (o) => o.path.endsWith('/501')
          ? {'status': 'success', 'data': _pendingJson}
          : {'status': 'success', 'data': []};
      await repo.fetchCustomers(search: 'matric');
      await repo.fetchProformas(499);
      final d = await repo.fetchSubmission(501);
      await repo.withdraw(501);
      expect(adapter.calls.map((c) => '${c.method} ${c.uri.path}${c.uri.query.isEmpty ? '' : '?${c.uri.query}'}'), [
        'GET /api/mobile/payment-submissions/customers?search=matric',
        'GET /api/mobile/payment-submissions/customers/499/proformas',
        'GET /api/mobile/payment-submissions/501',
        'POST /api/mobile/payment-submissions/501/withdraw',
      ]);
      expect(d.customerName, startsWith('Akila'));
      expect(adapter.calls.every((c) => c.headers['Authorization'] == 'Bearer tkn'), isTrue);
    });

    test('every call carries the login token (extract, modes, submit too)', () async {
      final dir = Directory.systemTemp.createTempSync('ps_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final proof = File('${dir.path}/proof.jpg')..writeAsBytesSync([1, 2, 3]);
      adapter.reply = (_) => {'status': 'success', 'data': {'id': 41, 'status': 'ok', 'proofUrl': 'https://s3.test/p.jpg'}};
      final read = await repo.extractProof(proof.path);
      final extract = adapter.calls.last;
      expect('${extract.method} ${extract.path}', 'POST api/mobile/payment-submissions/extract');
      expect(extract.data, isA<FormData>());
      expect((extract.data as FormData).files.single.key, 'proof');
      expect(read.proofUrl, 'https://s3.test/p.jpg');

      adapter.reply = (_) => {'status': 'success', 'data': [{'value': 'upi', 'label': 'UPI'}]};
      await repo.fetchPaymentModes();
      adapter.reply = (_) => {'status': 'success', 'data': _pendingJson};
      await repo.submit(SubmitPaymentRequest(customerId: 1, invoiceId: 2, amount: 1, paymentDate: DateTime(2026)));
      await repo.fetchSubmissions();
      await repo.fetchCustomers();
      await repo.fetchProformas(1);
      await repo.fetchSubmission(501);
      await repo.withdraw(501);

      expect(adapter.calls, hasLength(8));
      for (final c in adapter.calls) {
        expect(c.headers['Authorization'], 'Bearer tkn', reason: '${c.method} ${c.path}');
      }
    });

    test('submit = POST JSON; 409 surfaces the message', () async {
      adapter.reply = (_) => {'status': 'success', 'message': 'Payment submitted', 'data': _pendingJson};
      final (created, message) = await repo.submit(SubmitPaymentRequest(
        customerId: 499,
        invoiceId: 17188,
        amount: 100,
        paymentDate: DateTime(2026, 11, 20),
      ));
      expect(adapter.calls.single.method, 'POST');
      expect(adapter.calls.single.path, 'api/mobile/payment-submissions');
      expect((created.id, message), (501, 'Payment submitted'));

      adapter
        ..statusCode = 409
        ..reply = (_) => {'status': 'error', 'message': 'Reference already submitted'};
      await expectLater(
        repo.submit(SubmitPaymentRequest(customerId: 1, invoiceId: 2, amount: 1, paymentDate: DateTime(2026))),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409)),
      );
    });
  });

  group('Screens', () {
    testWidgets('list shows the card and filters by tab', (t) async {
      await _phone(t);
      final repo = _FakeRepo();
      await t.pumpWidget(_app(repo, const PaymentSubmissionsView()));
      await t.pumpAndSettle();
      expect(find.text('Akila Bharathi Matriculation School, Poyyur'), findsOneWidget);
      expect(find.text('₹20,650'), findsOneWidget);
      expect(find.text('PENDING'), findsOneWidget);

      await t.tap(find.text('Receipted'));
      await t.pumpAndSettle();
      expect(repo.statuses.last, 'done');
      expect(find.text('No receipted submissions.'), findsOneWidget);
    });

    testWidgets('search box sends search to the API and can be cleared', (t) async {
      await _phone(t);
      final repo = _FakeRepo();
      await t.pumpWidget(_app(repo, const PaymentSubmissionsView()));
      await t.pumpAndSettle();

      // Hidden until the header's search icon is tapped.
      expect(find.byType(TextField), findsNothing);
      await t.tap(find.byTooltip('Search'));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);

      final calls = repo.searches.length;
      await t.enterText(find.byType(TextField), 'kairali');
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(repo.searches.length, calls, reason: 'typing alone must not call the API');
      await t.tap(find.widgetWithText(FilledButton, 'Search'));
      await t.pumpAndSettle();
      expect(repo.searches.length, calls + 1);
      expect(repo.searches.last, 'kairali');
      expect(find.text('No match'), findsOneWidget);

      await t.tap(find.text('Clear search'));
      await t.pumpAndSettle();
      expect(repo.searches.last, '');
      expect(find.text('Akila Bharathi Matriculation School, Poyyur'), findsOneWidget);

      // Keyboard Search also runs it.
      await t.enterText(find.byType(TextField), 'akila');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(repo.searches.last, 'akila');
      expect(find.text('Akila Bharathi Matriculation School, Poyyur'), findsOneWidget);

      // Closing hides the box and drops the search.
      await t.tap(find.byTooltip('Close search'));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(repo.searches.last, '');
    });

    testWidgets('ticking a school neither refetches nor replays the list', (t) async {
      await _phone(t);
      final repo = _FakeRepo();
      await t.pumpWidget(_app(repo, const PaymentSubmitView()));
      await t.pumpAndSettle();
      final searches = repo.schoolSearches.length;
      Iterable<double> greenPark() => t
          .widgetList<Opacity>(find.ancestor(of: find.textContaining('Green Park'), matching: find.byType(Opacity)))
          .map((o) => o.opacity);
      for (var round = 0; round < 2; round++) {
        await t.tap(find.text('Akila Bharathi Matriculation School').last);
        await t.pump(const Duration(milliseconds: 16));
        expect(greenPark(), everyElement(1.0), reason: 'rows below must not fade in again');
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await t.pumpAndSettle();
        ScaffoldMessenger.of(t.element(find.byType(PaymentSubmitView))).hideCurrentSnackBar();
        await t.pumpAndSettle();
      }
      expect(repo.schoolSearches.length, searches);
    });

    testWidgets('submit flow: school → invoice (pre-ticked) → proof', (t) async {
      await _phone(t);
      await t.pumpWidget(_app(_FakeRepo(), const PaymentSubmitView()));
      await t.pumpAndSettle();
      expect(find.text('Step 1 of 4 · Schools'), findsOneWidget);
      await t.tap(find.text('Akila Bharathi Matriculation School'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.text('Step 2 of 4 · Invoices'), findsOneWidget);
      expect(find.text('₹10,000 awaiting bank'), findsOneWidget);
      expect(find.text('₹10,650'), findsOneWidget, reason: 'open');
      expect(find.text('of ₹20,650'), findsOneWidget);
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.text('Step 3 of 4 · Proof'), findsOneWidget);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.text('Choose file'), findsOneWidget);
    });

    for (final (button, source, cancel) in [
      ('Take photo', ImageSource.camera, false),
      ('Gallery', ImageSource.gallery, false),
      ('Take photo', ImageSource.camera, true),
    ]) {
      testWidgets(cancel ? 'cancelling the crop adds no proof' : '$button image is cropped before upload', (t) async {
        final dir = (await t.runAsync(() => Directory.systemTemp.createTemp('ps_crop')))!;
        addTearDown(() => dir.deleteSync(recursive: true));
        final shot = File('${dir.path}/IMG_1.heic')..writeAsBytesSync([1, 2, 3]);
        final cropped = File('${dir.path}/crop_1.jpg')..writeAsBytesSync([4, 5]);
        final camera = _FakeCamera(shot.path);
        ImagePickerPlatform.instance = camera;
        final cropper = _FakeCropper(cancel ? null : cropped.path);
        ImageCropperPlatform.instance = cropper;

        await _phone(t);
        final repo = _FakeRepo();
        await t.pumpWidget(_app(repo, const PaymentSubmitView()));
        await t.pumpAndSettle();
        await t.tap(find.text('Akila Bharathi Matriculation School'));
        await t.pumpAndSettle();
        await t.tap(find.text('Continue'));
        await t.pumpAndSettle();
        await t.tap(find.text('Continue'));
        await t.pumpAndSettle();

        expect(find.text('Gallery'), findsOneWidget);
        await t.tap(find.text(button));
        for (var i = 0; i < 20; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await t.pump();
        }
        await t.pumpAndSettle();

        expect(camera.sources, [source]);
        expect(cropper.sources, [shot.path], reason: 'the photo goes to the cropper first');
        if (cancel) {
          expect(repo.extracted, isEmpty);
        } else {
          expect(repo.extracted, [cropped.path], reason: 'the cropped image is what gets uploaded');
          expect(find.text('IMG_1.jpg'), findsOneWidget);
        }
      });
    }

    Future<void> waitUpload(WidgetTester t) async {
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump();
      }
      await t.pumpAndSettle();
    }

    testWidgets('one payment for invoices of two schools, with TDS', (t) async {
      final dir = (await t.runAsync(() => Directory.systemTemp.createTemp('ps_multi')))!;
      addTearDown(() => dir.deleteSync(recursive: true));
      final shot = File('${dir.path}/IMG_1.jpg')..writeAsBytesSync([1, 2, 3]);
      ImagePickerPlatform.instance = _FakeCamera(shot.path);
      ImageCropperPlatform.instance = _FakeCropper(shot.path);

      await _phone(t);
      final repo = _FakeRepo()
        ..extraction = PsExtraction(
            status: 'ok', proofUrl: 'https://s3/proof.jpg', amount: 25000, txnDate: DateTime(2026, 12, 1), txnRef: 'UTR9');
      await t.pumpWidget(_app(repo, const PaymentSubmitView()));
      await t.pumpAndSettle();

      // Step 1: tick two schools; Remove drops one.
      await t.tap(find.text('Akila Bharathi Matriculation School'));
      await t.pumpAndSettle();
      await t.tap(find.text('Green Park School'));
      await t.pumpAndSettle();
      expect(find.text('2 schools selected'), findsOneWidget);
      expect(find.text('Remove'), findsNWidgets(2));
      await t.tap(find.text('Remove').last);
      await t.pumpAndSettle();
      expect(find.text('1 school selected'), findsOneWidget);
      t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).hideCurrentSnackBar();
      await t.pumpAndSettle();
      await t.tap(find.text('Green Park School'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();

      // Step 2: grouped by school; the single-invoice school is pre-ticked.
      expect(find.text('Step 2 of 4 · Invoices'), findsOneWidget);
      expect(find.text('AKILA BHARATHI MATRICULATION SCHOOL'), findsOneWidget);
      expect(find.text('GREEN PARK SCHOOL'), findsOneWidget);
      expect(find.text('1 invoice · 1 school'), findsOneWidget);
      expect(find.text('TDS deducted'), findsOneWidget);
      await t.tap(find.text('PRO/30001/E/11/26-27'));
      await t.pumpAndSettle();
      expect(find.text('2 invoices · 2 schools'), findsOneWidget);
      expect(find.text('₹30,650 open'), findsOneWidget);

      // TDS over what is open blocks Continue.
      await t.enterText(find.byType(TextField).last, '25000');
      await t.pumpAndSettle();
      expect(find.text('More than the ₹20,000 open'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '300');
      await t.pumpAndSettle();

      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      await t.tap(find.text('Take photo'));
      await waitUpload(t);
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();

      // Details: the proof's ₹25,000 settles invoices in order; ₹5,350 short.
      expect(find.text('Step 4 of 4 · Payment details'), findsOneWidget);
      expect(find.textContaining('Total ₹25,000', findRichText: true), findsOneWidget);
      expect(find.text('₹10,650'), findsWidgets, reason: 'first invoice fully settled');
      expect(find.text('₹14,350'), findsOneWidget, reason: 'second gets the rest');
      expect(find.text('₹5,350'), findsNWidgets(2), reason: 'still due on it and in the total');
      await t.scrollUntilVisible(find.textContaining('₹5,350 short', findRichText: true), 200,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      expect(find.textContaining('₹5,350 short', findRichText: true), findsOneWidget);

      // Shortfall needs a reason.
      await t.tap(find.text('Submit payment').last);
      await t.pumpAndSettle();
      expect(find.text('Please give the reason'), findsOneWidget);
      expect(repo.submitted, isEmpty);
      await t.enterText(find.widgetWithText(TextField, 'e.g. second instalment in January; the balance will be collected…'),
          'Balance in January');
      await t.pumpAndSettle();
      await t.tap(find.text('Submit payment').last);
      await t.pumpAndSettle();
      expect(find.text('Submit this payment?'), findsOneWidget);
      expect(find.text('₹25,000'), findsWidgets);
      expect(find.text('For 2 invoices · 2 schools'), findsOneWidget);
      expect(find.text('₹5,350 short: it stays open, to be collected later.'), findsOneWidget);
      await t.tap(find.text('Review again'));
      await t.pumpAndSettle();
      expect(repo.submitted, isEmpty, reason: 'nothing sent without confirming');
      await t.tap(find.text('Submit payment').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Yes, submit'));
      await t.pumpAndSettle();

      final r = repo.submitted.single;
      expect((r.customerId, r.invoiceId, r.amount, r.referenceNumber), (499, 17188, 25000.0, 'UTR9'));
      expect([for (final i in r.invoices) (i.customerId, i.invoiceId, i.tdsAmount)], [
        (499, 17188, 0.0),
        (512, 17301, 300.0),
      ]);
      expect([for (final p in r.payments) (p.amount, p.referenceNumber, p.proofUrl, apiDate(p.paymentDate))], [
        (25000.0, 'UTR9', 'https://s3/proof.jpg', '2026-12-01'),
      ]);
      expect(r.differenceNote, 'Balance in January');
    });

    testWidgets('invoices step: remove a school (no undo) and add schools from a sheet', (t) async {
      await _phone(t);
      await t.pumpWidget(_app(_FakeRepo(), const PaymentSubmitView()));
      await t.pumpAndSettle();
      await t.tap(find.text('Akila Bharathi Matriculation School'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.textContaining('1 ticked'), findsOneWidget, reason: 'single invoice auto-ticked');

      // Remove drops the school and its ticked invoice, with no Undo.
      await t.tap(find.text('Remove'));
      await t.pumpAndSettle();
      expect(find.text('No school selected'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
      expect(find.text('Undo'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      // Add schools back without leaving the step.
      await t.tap(find.text('Add school'));
      await t.pumpAndSettle();
      expect(find.text('Add schools'), findsOneWidget);
      await t.tap(find.text('Akila Bharathi Matriculation School').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Green Park School').last);
      await t.pumpAndSettle();
      expect(find.text('Done · 2 schools selected'), findsOneWidget);
      await t.tap(find.text('Done · 2 schools selected'));
      await t.pumpAndSettle();
      expect(find.text('AKILA BHARATHI MATRICULATION SCHOOL'), findsOneWidget);
      expect(find.text('GREEN PARK SCHOOL'), findsOneWidget);
      expect(find.textContaining('nothing ticked'), findsOneWidget, reason: '2 invoices: none auto-ticked');
      expect(t.takeException(), isNull);
    });

    testWidgets('a proof that is not a payment proof: type its amount (sent as manual)', (t) async {
      final dir = (await t.runAsync(() => Directory.systemTemp.createTemp('ps_nap')))!;
      addTearDown(() => dir.deleteSync(recursive: true));
      final shot = File('${dir.path}/IMG_1.jpg')..writeAsBytesSync([1, 2, 3]);
      ImagePickerPlatform.instance = _FakeCamera(shot.path);
      ImageCropperPlatform.instance = _FakeCropper(shot.path);

      await _phone(t);
      final repo = _FakeRepo()..extraction = const PsExtraction(status: 'not_a_proof');
      await t.pumpWidget(_app(repo, const PaymentSubmitView()));
      await t.pumpAndSettle();
      await t.tap(find.text('Akila Bharathi Matriculation School'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      await t.tap(find.text('Take photo'));
      await waitUpload(t);

      expect(find.text('This does not look like a payment proof.'), findsOneWidget);
      expect(find.textContaining('The AI could not read the amount'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Amount on this proof'), findsOneWidget);

      // No amount anywhere → can't continue yet.
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.text('Enter the amount on this proof'), findsOneWidget);
      expect(find.text('Step 3 of 4 · Proof'), findsOneWidget);

      await t.enterText(find.byType(TextField).first, '5000');
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.text('Pick the date'), findsOneWidget);
      t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).hideCurrentSnackBar();
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Pick date'));
      await t.pumpAndSettle();
      await t.tap(find.text('Pick date'));
      await t.pumpAndSettle();
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();

      expect(find.text('Step 4 of 4 · Payment details'), findsOneWidget);
      expect(find.textContaining('Total ₹5,000', findRichText: true), findsOneWidget);
      final reason = find.widgetWithText(TextField, 'e.g. second instalment in January; the balance will be collected…');
      await t.scrollUntilVisible(reason, 200, scrollable: find.byType(Scrollable).first);
      await t.enterText(reason, 'Rest next month');
      await t.pumpAndSettle();
      await t.tap(find.text('Submit payment').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Yes, submit'));
      await t.pumpAndSettle();

      final part = repo.submitted.single.payments.single;
      expect((part.amount, part.amountSource, part.proofUrl), (5000.0, 'manual', 'https://s3/typed.jpg'));
    });

    testWidgets('step bar: jump back from Payment details to any step, and forward again', (t) async {
      final dir = (await t.runAsync(() => Directory.systemTemp.createTemp('ps_steps')))!;
      addTearDown(() => dir.deleteSync(recursive: true));
      final shot = File('${dir.path}/IMG_1.jpg')..writeAsBytesSync([1, 2, 3]);
      ImagePickerPlatform.instance = _FakeCamera(shot.path);
      ImageCropperPlatform.instance = _FakeCropper(shot.path);

      await _phone(t);
      final repo = _FakeRepo()
        ..extraction = PsExtraction(status: 'ok', proofUrl: 'https://s3/p.jpg', amount: 10650, txnDate: DateTime(2026, 12, 1));
      await t.pumpWidget(_app(repo, const PaymentSubmitView()));
      await t.pumpAndSettle();

      // Not reached yet: tapping Proof does nothing.
      await t.tap(find.byKey(const ValueKey('step-2')));
      await t.pumpAndSettle();
      expect(find.text('Step 1 of 4 · Schools'), findsOneWidget);

      await t.tap(find.text('Akila Bharathi Matriculation School'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      await t.tap(find.text('Take photo'));
      await waitUpload(t);
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.text('Step 4 of 4 · Payment details'), findsOneWidget);

      // Straight back to step 1, then forward again to Proof and Payment.
      await t.tap(find.byKey(const ValueKey('step-0')));
      await t.pumpAndSettle();
      expect(find.text('Step 1 of 4 · Schools'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('step-2')));
      await t.pumpAndSettle();
      expect(find.text('Step 3 of 4 · Proof'), findsOneWidget);
      expect(find.text('IMG_1.jpg'), findsOneWidget, reason: 'nothing lost');
      await t.tap(find.byKey(const ValueKey('step-3')));
      await t.pumpAndSettle();
      expect(find.text('Step 4 of 4 · Payment details'), findsOneWidget);

      // Untick the only invoice: Payment can't be reached until one is ticked.
      await t.tap(find.byKey(const ValueKey('step-1')));
      await t.pumpAndSettle();
      await t.tap(find.text('PRO/25661/E/10/26-27'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('step-3')));
      await t.pumpAndSettle();
      expect(find.text('Step 2 of 4 · Invoices'), findsOneWidget);
      expect(find.text('Tick at least one invoice'), findsOneWidget);
    });

    testWidgets('school picker searches only when Search is tapped', (t) async {
      await _phone(t);
      final repo = _FakeRepo();
      await t.pumpWidget(_app(repo, const PaymentSubmitView()));
      await t.pumpAndSettle();
      expect(repo.schoolSearches, ['']);

      await t.enterText(find.byType(TextField), 'kairali');
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(repo.schoolSearches, [''], reason: 'typing alone must not call the API');

      await t.tap(find.widgetWithText(FilledButton, 'Search'));
      await t.pumpAndSettle();
      expect(repo.schoolSearches.last, 'kairali');
      expect(find.text('No school found'), findsOneWidget);

      await t.tap(find.byTooltip('Clear search'));
      await t.pumpAndSettle();
      expect(find.text('Akila Bharathi Matriculation School'), findsOneWidget);
    });

    testWidgets('detail: submitter can withdraw a pending submission', (t) async {
      await _phone(t);
      final repo = _FakeRepo();
      await t.pumpWidget(_app(repo, const PaymentSubmissionDetailView(id: 501)));
      await t.pumpAndSettle();
      expect(find.text('Waiting for the credit to appear in an uploaded statement'), findsOneWidget);
      expect(find.text('PENDING'), findsOneWidget, reason: 'chip shows the detail API status');
      await t.tap(find.text('Withdraw submission'));
      await t.pumpAndSettle();
      await t.tap(find.text('Withdraw'));
      await t.pumpAndSettle();
      expect(repo.withdrawn, [501]);
      expect(find.text('WITHDRAWN'), findsOneWidget);
      expect(find.text('Withdraw submission'), findsNothing);
    });

    testWidgets('detail lists every invoice with TDS and cash', (t) async {
      await _phone(t);
      final repo = _FakeRepo()..rows = [PaymentSubmission.fromJson(multiJson)];
      await t.pumpWidget(_app(repo, const PaymentSubmissionDetailView(id: 3)));
      await t.pumpAndSettle();
      expect(find.text('2 invoices'), findsOneWidget);
      expect(find.text('PRO/25476/E/09/26-27'), findsOneWidget);
      expect(find.text('1092/E/10/26-27'), findsOneWidget);
      expect(find.text('TAX INVOICE'), findsOneWidget);
      expect(find.text('− ₹300'), findsNWidgets(2), reason: 'invoice TDS and TDS total');
      expect(find.text('₹14,700'), findsOneWidget);
      expect(find.text('₹34,175'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('detail: someone else sees no Withdraw', (t) async {
      await _phone(t);
      await t.pumpWidget(_app(_FakeRepo(), const PaymentSubmissionDetailView(id: 501), userId: '7'));
      await t.pumpAndSettle();
      expect(find.text('Withdraw submission'), findsNothing);
    });
  });
}
