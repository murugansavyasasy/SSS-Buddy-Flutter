import 'package:flutter/material.dart';
import 'package:sssbuddy/components/phone_call.dart';
import 'package:sssbuddy/components/app_states.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../Values/Colors/app_colors.dart';
import '../auth/model/ImportantInfoModel.dart';
import '../components/toolbar_layout.dart';
import '../components/master_detail.dart';
import '../utils/app_logger.dart';
import '../viewModel/important_info_viewmodel.dart';
import 'dashboard.dart';

import 'package:url_launcher/url_launcher.dart';

class AppStoreLink {
  final String appName;
  final String storeName;
  final String storeLabel;
  final String url;
  final bool isApple;

  AppStoreLink({
    required this.appName,
    required this.storeName,
    required this.storeLabel,
    required this.url,
    required this.isApple,
  });
}

/// What tapping a contact does.
enum _Action { call, email, link, none }

class ImportantInfoScreen extends ConsumerWidget {
  const ImportantInfoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final infoAsync = ref.watch(importantinfoviewprovider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.primary,
        body: Column(
          children: [
            ToolbarLayout(
              title: "Important Info",
              navigateTo: const Dashboard(),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: const BoxDecoration(
                  color: AppColors.pageBg,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(25),
                    topRight: Radius.circular(25),
                  ),
                ),
                child: infoAsync.when(
                  loading: () => const AppListSkeleton(),
                  error: (e, _) => AppErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(importantinfoviewprovider)),
                  data: (info) {
                    if (info == null) {
                      return const AppEmptyView(
                          title: 'No information yet',
                          message: 'Support contacts and app links will appear here.',
                          icon: Icons.info_outline_rounded);
                    }
                    return RefreshIndicator(
                      onRefresh: () async => ref.invalidate(importantinfoviewprovider),
                      child: _buildContent(context, info),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<AppStoreLink> _getAppLinks(Importantinfomodel info) {
    return [
      AppStoreLink(
        appName: "School Chimes",
        storeName: "Android",
        storeLabel: "Play Store",
        url: info.playStoreLinkSchoolChimes,
        isApple: false,
      ),
      AppStoreLink(
        appName: "School Chimes",
        storeName: "iOS",
        storeLabel: "App Store",
        url: "https://apps.apple.com/in/app/school-chimes-ss/id6758079127",
        isApple: true,
      ),
      AppStoreLink(
        appName: "Gradit",
        storeName: "Android",
        storeLabel: "Play Store",
        url: "https://play.google.com/store/apps/details?id=com.vsca.vsnapvoicecollege",
        isApple: false,
      ),
      AppStoreLink(
        appName: "Gradit",
        storeName: "iOS",
        storeLabel: "App Store",
        url: "https://apps.apple.com/ml/app/gradit/id1574188445",
        isApple: true,
      ),
      AppStoreLink(
        appName: "Let's Reach",
        storeName: "Android",
        storeLabel: "Play Store",
        url: "https://play.google.com/store/apps/details?id=vs.ca.letsreach",
        isApple: false,
      ),
      AppStoreLink(
        appName: "Let's Reach",
        storeName: "iOS",
        storeLabel: "App Store",
        url: "https://apps.apple.com/es/app/lets-reach/id6796220074",
        isApple: true,
      ),
    ].where((app) => app.url.isNotEmpty).toList();
  }

  Widget _buildContent(BuildContext context, Importantinfomodel info) {
    final appLinks = _getAppLinks(info);
    final side = pageSide(context);

    // App name → its store links, in list order.
    final apps = <String, List<AppStoreLink>>{};
    for (final app in appLinks) {
      apps.putIfAbsent(app.appName, () => []).add(app);
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Keep the last card above the Android navigation bar.
      // iPad: centred readable column, same layout as phone.
      padding: EdgeInsets.fromLTRB(
          side, 20, side, 32 + MediaQuery.paddingOf(context).bottom),
      children: [
        _SupportHero(
          phones: _split(info.helplineNumber),
          emails: _split(info.schoolSupportEmailId),
        ),

        const _SectionTitle(
          icon: Icons.storefront_rounded,
          title: "Sales",
          subtitle: "Enquiries and product material",
        ),
        _Card(children: [
          _ContactRow(
            icon: Icons.phone_rounded,
            color: const Color(0xFFC2410C),
            label: "Sales enquiry number",
            values: _split(info.salesEnquiryNumber),
            action: _Action.call,
          ),
          _ContactRow(
            icon: Icons.email_rounded,
            color: const Color(0xFFB45309),
            label: "Sales enquiry email",
            values: _split(info.salesEnquiryEmailId),
            action: _Action.email,
          ),
          if (info.productPresentation.trim().isNotEmpty)
            _ContactRow(
              icon: Icons.slideshow_rounded,
              color: const Color(0xFF6D28D9),
              label: "Product presentation",
              values: const ["View on Canva"],
              action: _Action.link,
              url: info.productPresentation,
            ),
        ]),

        if (apps.isNotEmpty) ...[
          const _SectionTitle(
            icon: Icons.download_rounded,
            title: "Download apps",
            subtitle: "Share these links with schools",
          ),
          _Card(children: [
            for (final entry in apps.entries)
              _AppRow(name: entry.key, links: entry.value),
          ]),
        ],

        if (info.callsWillBeReceivedFrom.trim().isNotEmpty) ...[
          const _SectionTitle(
            icon: Icons.info_outline_rounded,
            title: "Good to know",
          ),
          _NoteCard(
            title: "Calls will be received from",
            values: _split(info.callsWillBeReceivedFrom),
          ),
        ],
      ],
    );
  }
}

// ── helpers ────────────────────────────────────────────────────────────────

/// "a, b" → ["a", "b"]; blanks dropped.
List<String> _split(String raw) => raw
    .split(',')
    .map((v) => v.trim())
    .where((v) => v.isNotEmpty)
    .toList();

Future<void> _launch(String url) async {
  final cleanedUrl = url
      .trim()
      .replaceAll('\n', '')
      .replaceAll('\r', '')
      .replaceAll(' ', '');

  // Phone numbers: one dialer popup at a time.
  if (cleanedUrl.startsWith('tel:')) {
    await PhoneCall.dial(cleanedUrl.substring(4));
    return;
  }

  final uri = Uri.tryParse(cleanedUrl);
  if (uri == null) {
    AppLogger.warning("Invalid URI: $cleanedUrl");
    return;
  }

  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

void _run(_Action action, String value, {String? url}) {
  switch (action) {
    case _Action.call:
      _launch("tel:$value");
    case _Action.email:
      _launch("mailto:$value");
    case _Action.link:
      if (url != null) _launch(url);
    case _Action.none:
      break;
  }
}

void _copy(BuildContext context, String value) {
  Clipboard.setData(ClipboardData(text: value));
  HapticFeedback.selectionClick();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text("Copied $value"),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
}

/// Several numbers/emails: let the user pick which one; one: act directly.
Future<void> _pickAndRun(
    BuildContext context, _Action action, List<String> values) async {
  if (values.isEmpty) return;
  if (values.length == 1) return _run(action, values.first);
  final picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in values)
            ListTile(
              leading: Icon(
                action == _Action.call ? Icons.phone_rounded : Icons.email_rounded,
                color: AppColors.primary,
              ),
              title: Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.pop(ctx, v),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (picked != null) _run(action, picked);
}

// ── widgets ────────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final List<Widget> children;
  const _Card({required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(const Divider(
            height: 1, thickness: 1, indent: 68, color: Color(0xFFEEF1F6)));
      }
      rows.add(children[i]);
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E2B45).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: rows),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  const _SectionTitle({required this.icon, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.subtle),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Top card: the two things people open this screen for.
class _SupportHero extends StatelessWidget {
  final List<String> phones;
  final List<String> emails;
  const _SupportHero({required this.phones, required this.emails});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2C4463), Color(0xFF4F6693)],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.support_agent_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Customer support",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      "Call or email the support team",
                      style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _HeroTile(
                    icon: Icons.phone_rounded,
                    label: "Helpline",
                    values: phones,
                    action: _Action.call,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _HeroTile(
                    icon: Icons.email_rounded,
                    label: "Support email",
                    values: emails,
                    action: _Action.email,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<String> values;
  final _Action action;
  const _HeroTile({
    required this.icon,
    required this.label,
    required this.values,
    required this.action,
  });

  @override
  Widget build(BuildContext context) {
    final empty = values.isEmpty;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: empty ? null : () => _pickAndRun(context, action, values),
        onLongPress: empty ? null : () => _copy(context, values.join(', ')),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.subtle,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (empty)
                const Text("Not available",
                    style: TextStyle(fontSize: 13, color: AppColors.subtle))
              else
                for (final v in values)
                  Text(
                    v,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final List<String> values;
  final _Action action;
  final String? url;

  const _ContactRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.values,
    required this.action,
    this.url,
  });

  IconData get _actionIcon => switch (action) {
        _Action.call => Icons.call_rounded,
        _Action.email => Icons.send_rounded,
        _Action.link => Icons.open_in_new_rounded,
        _Action.none => Icons.chevron_right_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final empty = values.isEmpty;
    final copyable = action == _Action.call || action == _Action.email;
    return InkWell(
      onTap: empty
          ? null
          : action == _Action.link
              ? () => _run(action, '', url: url)
              : () => _pickAndRun(context, action, values),
      onLongPress:
          empty || !copyable ? null : () => _copy(context, values.join(', ')),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 12, color: AppColors.subtle),
                  ),
                  const SizedBox(height: 3),
                  if (empty)
                    const Text("Not available",
                        style: TextStyle(fontSize: 14, color: AppColors.subtle))
                  else
                    for (final v in values)
                      Text(
                        v,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: action == _Action.link
                              ? AppColors.accent
                              : AppColors.ink,
                        ),
                      ),
                ],
              ),
            ),
            if (!empty)
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: AppColors.tint,
                  shape: BoxShape.circle,
                ),
                child: Icon(_actionIcon, size: 17, color: AppColors.primary),
              ),
          ],
        ),
      ),
    );
  }
}

class _AppRow extends StatelessWidget {
  final String name;
  final List<AppStoreLink> links;
  const _AppRow({required this.name, required this.links});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              name.isEmpty ? "?" : name[0].toUpperCase(),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          for (var i = 0; i < links.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _StoreChip(link: links[i]),
          ],
        ],
      ),
    );
  }
}

class _StoreChip extends StatelessWidget {
  final AppStoreLink link;
  const _StoreChip({required this.link});

  @override
  Widget build(BuildContext context) {
    final color = link.isApple ? const Color(0xFF1F2937) : const Color(0xFF15803D);
    return Tooltip(
      message: "${link.appName} on ${link.storeLabel}",
      child: Material(
        color: color.withValues(alpha: 0.08),
        shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: 0.18))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => _launch(link.url),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  link.isApple ? Icons.apple_rounded : Icons.android_rounded,
                  size: 16,
                  color: color,
                ),
                // Narrow phones: icon only, so the app name isn't cut off.
                if (MediaQuery.sizeOf(context).width >= 400) ...[
                  const SizedBox(width: 4),
                  Text(
                    link.storeName,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  final String title;
  final List<String> values;
  const _NoteCard({required this.title, required this.values});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8EB),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF6E3BC)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.call_received_rounded,
              size: 20, color: Color(0xFFB45309)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF92400E),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final v in values)
                      GestureDetector(
                        onLongPress: () => _copy(context, v),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF6E3BC)),
                          ),
                          child: Text(
                            v,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
