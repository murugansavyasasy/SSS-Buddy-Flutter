import 'package:dio/dio.dart';

import '../auth/model/CollectionsMonthwiseModel.dart';
import '../auth/model/MonthCollectionModel.dart';
import '../auth/model/RevenueTrackerModel.dart';
import '../core/network/DioClient.dart';
import 'app_endpoint.dart';

/// Money reports: collections (home card, Collections & Leaderboard) and the
/// company-wide Revenue Tracker.
class CollectionsRepository {
  final DioClient _client;

  CollectionsRepository(this._client);

  Future<Options> _options() async {
    final token = await _client.getToken();
    return Options(headers: {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      'Accept': 'application/json',
    });
  }

  /// GET [path] and return its `data` object; `status: error` bodies and
  /// Dio errors become [ApiException].
  Future<Map<String, dynamic>> _getData(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _client.dio.get(path, queryParameters: query, options: await _options());
      final body = res.data;
      if (body is Map) {
        final status = body['status']?.toString().toLowerCase();
        if (status == 'error' || status == 'failed') {
          throw ApiException((body['message'] ?? 'Request failed').toString(),
              statusCode: res.statusCode);
        }
        final data = body['data'];
        if (data is Map) return data.cast<String, dynamic>();
      }
      return const {};
    } on DioException catch (e) {
      final err = e.error;
      if (err is ApiException) throw err;
      throw ApiException(e.message ?? 'Something went wrong. Please try again.',
          statusCode: e.response?.statusCode);
    }
  }

  /// This month's billing and collection, scoped by the user's hierarchy.
  Future<MonthCollection> fetchCurrentMonth() async =>
      MonthCollection.fromJson(await _getData(AppEndpoint.collectionsCurrentMonth));

  /// Money collected per month of a financial year (default: the current
  /// one), for the user's scope, or for one person with [accountManagerId]
  /// (403 if that person is outside the user's team).
  Future<CollectionsMonthwise> fetchMonthwise({int? financialYearId, int? accountManagerId}) async =>
      CollectionsMonthwise.fromJson(await _getData(
        AppEndpoint.collectionsMonthwise,
        query: {
          'financialYearId': ?financialYearId,
          'accountManagerId': ?accountManagerId,
        },
      ));

  /// Company-wide month-wise billing, collection and pending for a
  /// financial year (default: the one containing today). 403 for roles
  /// without access.
  Future<RevenueTracker> fetchRevenueTracker({int? financialYearId}) async =>
      RevenueTracker.fromJson(await _getData(
        AppEndpoint.revenueTracker,
        query: {'financialYearId': ?financialYearId},
      ));
}
