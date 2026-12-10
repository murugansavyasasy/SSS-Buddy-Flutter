import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/model/CollectionsMonthwiseModel.dart';
import '../auth/model/LeaderboardModel.dart';
import '../auth/model/MonthCollectionModel.dart';
import '../provider/app_providers.dart';
import '../repository/collections_repository.dart';

final collectionsRepositoryProvider = Provider<CollectionsRepository>(
  (ref) => CollectionsRepository(ref.read(dioProvider)),
);

/// No silent retries: failures show a Retry state (or hide the home card).
Duration? _noRetry(int retryCount, Object error) => null;

/// This month's billing + collection for the home card.
final monthCollectionProvider = FutureProvider.autoDispose<MonthCollection>(
  retry: _noRetry,
  (ref) => ref.read(collectionsRepositoryProvider).fetchCurrentMonth(),
);

/// Which month-wise data to load: null financial year = the current one,
/// null manager = everyone in the user's scope.
typedef CollectionsQuery = ({int? financialYearId, int? accountManagerId});

const CollectionsQuery currentYearEveryone = (financialYearId: null, accountManagerId: null);

/// Month-wise collections for the Collections screen and the leaderboard.
final collectionsMonthwiseProvider =
    FutureProvider.autoDispose.family<CollectionsMonthwise, CollectionsQuery>(
  retry: _noRetry,
  (ref, q) => ref.read(collectionsRepositoryProvider).fetchMonthwise(
        financialYearId: q.financialYearId,
        accountManagerId: q.accountManagerId,
      ),
);

/// Home leaderboard card: this month's ranking (current financial year).
final dashboardLeaderboardProvider = FutureProvider.autoDispose<List<RankedEntry>>((ref) async {
  final data = await ref.watch(collectionsMonthwiseProvider(currentYearEveryone).future);
  return rankEntries(leaderboardFrom(data, LbPeriod.month));
});
