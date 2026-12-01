import 'package:flutter/material.dart';

/// iPad / tablet (any orientation or multitasking width).
bool isTablet(BuildContext context) => MediaQuery.sizeOf(context).shortestSide >= 600;

/// Left / right page padding: roomier on iPad than on phones.
double sidePadding(BuildContext context) => isTablet(context) ? 24 : 16;

/// Left / right padding for a page body that should read as one centred
/// column on iPad: never less than [sidePadding], and on wide screens the
/// extra width goes to equal margins so content is at most [maxWidth] wide.
/// Phones get the plain 16.
double pageSide(BuildContext context, {double maxWidth = 720}) {
  final width = MediaQuery.sizeOf(context).width;
  final min = sidePadding(context);
  if (!isTablet(context)) return min;
  final centred = (width - maxWidth) / 2;
  return centred > min ? centred : min;
}

/// Same as [pageSide] but for a widget box narrower than the screen (e.g. a
/// pane of a split view): pass the box width from a LayoutBuilder.
double pageSideFor(BuildContext context, double boxWidth, {double maxWidth = 720}) {
  final min = sidePadding(context);
  final centred = (boxWidth - maxWidth) / 2;
  return centred > min ? centred : min;
}

/// Centres [child] and caps its width on iPad (forms, fixed headers, bottom
/// bars). Use [pageSide] instead for ListView/SingleChildScrollView padding so
/// the scroll area and scrollbar stay full width.
class PageWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const PageWidth({super.key, required this.child, this.maxWidth = 720});

  @override
  Widget build(BuildContext context) {
    if (!isTablet(context)) return child;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// iPad only: list on the left, the selected item on the right.
/// Phones (and an iPad in a narrow Slide Over / multitasking window) keep the
/// single-column push navigation. Same rule as the Exhibitions split view.
bool isMasterDetail(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.shortestSide >= 600 && size.width >= 760;
}

/// Two panes side by side: a fixed-width [master] list and the [detail] pane
/// filling the rest, split by a hairline.
class MasterDetailLayout extends StatelessWidget {
  final Widget master;
  final Widget detail;
  final double masterWidth;
  final Color dividerColor;

  const MasterDetailLayout({
    super.key,
    required this.master,
    required this.detail,
    this.masterWidth = 400,
    this.dividerColor = const Color(0xFFE5E7EB),
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: masterWidth, child: master),
        VerticalDivider(width: 1, thickness: 1, color: dividerColor),
        Expanded(child: detail),
      ],
    );
  }
}

/// Right-hand pane before anything is picked.
class MasterDetailPlaceholder extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;

  const MasterDetailPlaceholder({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: Color(0xFFF1F4FA),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: const Color(0xFF8A94A8)),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1F2937),
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: Color(0xFF6B7280)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
