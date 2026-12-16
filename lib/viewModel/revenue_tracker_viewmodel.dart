import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/model/RevenueTrackerModel.dart';
import 'collections_viewmodel.dart';

/// No silent retries: failures show a Retry (or "No access") state.
Duration? _noRetry(int retryCount, Object error) => null;

/// Revenue Tracker for a financial year (null = the one containing today).
final revenueTrackerProvider = FutureProvider.autoDispose.family<RevenueTracker, int?>(
  retry: _noRetry,
  (ref, financialYearId) =>
      ref.read(collectionsRepositoryProvider).fetchRevenueTracker(financialYearId: financialYearId),
);
