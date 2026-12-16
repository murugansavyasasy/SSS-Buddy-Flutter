import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Values/Colors/app_colors.dart';
import '../auth/model/OverallTripDetailsModel.dart';
import 'StatusBadge.dart';
import 'TimeInfo.dart';
import 'VisitTile.dart';
class TripCard extends StatelessWidget {

  final Overalltripdetailsmodel trip;
  final bool isExpanded;
  final VoidCallback onExpand;

  /// Opens this trip's route on the map; the button is hidden when null.
  final VoidCallback? onViewRouteMap;

  const TripCard({
    super.key,
    required this.trip,
    required this.isExpanded,
    required this.onExpand,
    this.onViewRouteMap,
  });

  /// "09:10 AM"; the date is in the day header. An end on another day gets
  /// its date too ("08 Dec, 01:15 AM"). Unparsable values are shown as sent.
  static String? _clock(DateTime? d, String? raw, {DateTime? sameDayAs}) {
    if (d == null) {
      final r = raw?.trim() ?? '';
      return r.isEmpty || r.toLowerCase() == 'null' ? null : r;
    }
    final otherDay = sameDayAs != null &&
        (d.year != sameDayAs.year || d.month != sameDayAs.month || d.day != sameDayAs.day);
    return DateFormat(otherDay ? 'dd MMM, hh:mm a' : 'hh:mm a').format(d);
  }

  /// Closed: how long the trip took; still running: when it started.
  String _subtitle() {
    final start = trip.startDateTime, end = trip.endDateTime;
    if (start != null && end != null && end.isAfter(start)) {
      final d = end.difference(start);
      final h = d.inHours, m = d.inMinutes % 60;
      return 'Duration ${h > 0 ? '${h}h ' : ''}${m}m';
    }
    return 'Started ${_clock(start, trip.start_time) ?? '—'}';
  }

  double? _toCoord(dynamic value) {
    final s = (value ?? '').toString().trim();
    if (s.isEmpty) return null;
    try {
      return DistanceCalculator.parseCoordinate(s);
    } catch (_) {
      return null;
    }
  }

  List<double>? _point(dynamic lat, dynamic lon) {
    final la = _toCoord(lat);
    final lo = _toCoord(lon);
    if (la == null || lo == null) return null;
    return [la, lo];
  }

  bool get _hasEnd =>
      (trip.end_latitude ?? '').toString().trim().isNotEmpty &&
          (trip.end_longitude ?? '').toString().trim().isNotEmpty;

  List<double?> _legDistances(List<dynamic> visits) {
    final pts = <List<double>?>[
      _point(trip.start_latitude, trip.start_longitude),
      for (final v in visits) _point(v.school_latitude, v.school_longitude),
      if (_hasEnd) _point(trip.end_latitude, trip.end_longitude),
    ];

    final raw = <double?>[];
    var rawTotal = 0.0;

    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      if (a == null || b == null) {
        raw.add(null);
        continue;
      }
      final km =
          DistanceCalculator.distanceBetween(a[0], a[1], b[0], b[1]) / 1000.0;
      raw.add(km);
      rawTotal += km;
    }

    final total = trip.totalDistanceKm;
    final scale = rawTotal > 0 ? total / rawTotal : 0.0;

    return raw.map((r) => r == null ? null : r * scale).toList();
  }

  @override
  Widget build(BuildContext context) {

    final isClosed =
        trip.is_closed == 1;

    final visits =
    trip.visit_details
        .where(
          (v) =>
      v.school_name != null &&
          v.school_name!
              .trim()
              .isNotEmpty,
    )
        .toList();

    final legs = visits.isEmpty ? <double?>[] : _legDistances(visits);

    String nameOf(int i) => visits[i].school_name!.trim();

    return Container(
      margin:
      const EdgeInsets.only(bottom: 12),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
        BorderRadius.circular(14),

        boxShadow: [
          BoxShadow(
            color:
            Colors.black.withOpacity(0.07),
            blurRadius: 8,
            offset:
            const Offset(0, 2),
          ),
        ],

        border: Border.all(
          color: isClosed
              ? Colors.green.withOpacity(0.3)
              : Colors.orange.withOpacity(0.3),
        ),
      ),

      child: Column(
        children: [

          Padding(
            padding:
            const EdgeInsets.all(14),

            child: Row(
              children: [

                Container(
                  padding:
                  const EdgeInsets.all(9),

                  decoration:
                  BoxDecoration(
                    color: AppColors.primary
                        .withOpacity(0.1),
                    borderRadius:
                    BorderRadius.circular(10),
                  ),

                  child: Icon(
                    Icons
                        .directions_car_rounded,
                    color:
                    AppColors.primary,
                    size: 20,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.start,

                    children: [

                      Text(
                        'Trip #${trip.trip_id}',
                        style:
                        const TextStyle(
                          fontWeight:
                          FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),

                      const SizedBox(height: 2),

                      Text(
                        _subtitle(),
                        style: TextStyle(
                          color:
                          Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),

                StatusBadge(
                  isClosed: isClosed,
                ),
              ],
            ),
          ),

          // ============================
          // START / END
          // ============================

          Padding(
            padding:
            const EdgeInsets.symmetric(
              horizontal: 14,
            ),

            child: Row(
              children: [

                TimeInfo(
                  label: 'Start',
                  time: _clock(trip.startDateTime, trip.start_time),
                  icon:
                  Icons.play_circle_outline,
                ),

                const SizedBox(width: 8),

                Expanded(
                  child: Container(
                    height: 1,
                    color:
                    Colors.grey.shade200,
                  ),
                ),

                const SizedBox(width: 8),

                TimeInfo(
                  label: 'End',
                  time: _clock(trip.endDateTime, trip.end_time, sameDayAs: trip.startDateTime) ??
                      (isClosed ? null : 'In progress'),
                  icon:
                  Icons.stop_circle_outlined,
                  alignRight: true,
                ),
              ],
            ),
          ),

          // ============================
          // TOTAL DISTANCE
          // ============================

          Padding(
            padding:
            const EdgeInsets.fromLTRB(
              14,
              12,
              14,
              0,
            ),

            child: Row(
              children: [

                Icon(
                  Icons.route_rounded,
                  size: 18,
                  color:
                  Colors.grey.shade500,
                ),

                const SizedBox(width: 8),

                Text(
                  'Total Distance',
                  style: TextStyle(
                    color:
                    Colors.grey.shade600,
                    fontSize: 13,
                    fontWeight:
                    FontWeight.w500,
                  ),
                ),

                const Spacer(),

                Text(
                  '${trip.totalDistanceKm.toStringAsFixed(2)} Km',
                  style:
                  const TextStyle(
                    fontWeight:
                    FontWeight.w600,
                    fontSize: 14,
                    color:
                    Colors.black87,
                  ),
                ),
              ],
            ),
          ),

          if (visits.isNotEmpty) ...[

            const SizedBox(height: 10),

            const Divider(
              height: 1,
              indent: 14,
              endIndent: 14,
            ),

            InkWell(
              onTap: onExpand,

              child: Padding(
                padding:
                const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),

                child: Row(
                  children: [

                    Container(
                      padding:
                      const EdgeInsets.all(7),

                      decoration:
                      BoxDecoration(
                        color: AppColors.primary
                            .withOpacity(0.08),
                        borderRadius:
                        BorderRadius.circular(8),
                      ),

                      child: Icon(
                        Icons
                            .location_on_outlined,
                        size: 17,
                        color:
                        AppColors.primary,
                      ),
                    ),

                    const SizedBox(width: 9),

                    Expanded(
                      child: Text(
                        '${visits.length} ${visits.length == 1 ? 'visit' : 'visits'}',
                        style:
                        const TextStyle(
                          fontSize: 13,
                          fontWeight:
                          FontWeight.w600,
                        ),
                      ),
                    ),

                    Icon(
                      isExpanded
                          ? Icons
                          .keyboard_arrow_up_rounded
                          : Icons
                          .keyboard_arrow_down_rounded,
                      color:
                      Colors.grey.shade600,
                    ),
                  ],
                ),
              ),
            ),

            AnimatedCrossFade(
              duration:
              const Duration(
                milliseconds: 250,
              ),

              crossFadeState:
              isExpanded
                  ? CrossFadeState
                  .showSecond
                  : CrossFadeState
                  .showFirst,

              firstChild:
              const SizedBox.shrink(),

              secondChild:
              Padding(
                padding:
                const EdgeInsets.only(
                  left: 14,
                  right: 14,
                  bottom: 8,
                ),

                child: Column(
                  children: [

                    for (var i = 0; i < visits.length; i++) ...[
                      _LegDistanceRow(
                        from: i == 0 ? 'Start' : nameOf(i - 1),
                        to: nameOf(i),
                        km: i < legs.length ? legs[i] : null,
                      ),

                      VisitTile(
                        visit: visits[i],
                      ),
                    ],
                    if (_hasEnd && legs.length > visits.length)
                      _LegDistanceRow(
                        from: nameOf(visits.length - 1),
                        to: 'End',
                        km: legs[visits.length],
                      ),
                  ],
                ),
              ),
            ),
          ],

          if (onViewRouteMap != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: onViewRouteMap,
                  icon: const Icon(Icons.map_outlined, size: 15),
                  label: const Text(
                    'View Route Map',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ),

          const SizedBox(height: 6),
        ],
      ),
    );
  }
}
class _LegDistanceRow extends StatelessWidget {
  final String from;
  final String to;
  final double? km;

  const _LegDistanceRow({
    required this.from,
    required this.to,
    required this.km,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            Icons.alt_route_rounded,
            size: 15,
            color: AppColors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$from  →  $to',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            km == null ? '-' : '${km!.toStringAsFixed(2)} km',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}