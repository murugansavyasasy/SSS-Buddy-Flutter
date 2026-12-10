import 'package:flutter/material.dart';
import 'package:sssbuddy/auth/model/Menuitem.dart';
import 'package:sssbuddy/core/feature_flags.dart';

List<MenuItem> getMenuItems({
  required String vimsUserType,
  required String schoolUserType,
}) {
  final List<MenuItem> menus = [];

  // School menus
  if (vimsUserType == "19") {
    menus.addAll([
      MenuItem(
        id: 1,
        title: "Create Demo",
        icon: Icons.create,
        color: Colors.orange,
      ),
      MenuItem(
        id: 2,
        title: "Demo List",
        icon: Icons.list,
        color: Colors.blue,
      ),
      MenuItem(
        id: 13,
        title: "Management Videos",
        icon: Icons.video_library,
        color: Colors.deepPurple,
      ),
    ]);
  } else {
    menus.addAll([
      MenuItem(
        id: 1,
        title: "Create Demo",
        icon: Icons.create,
        color: Colors.orange,
      ),
      MenuItem(
        id: 2,
        title: "Demo List",
        icon: Icons.list,
        color: Colors.blue,
      ),
      MenuItem(
        id: 21,
        title: "Follow-ups",
        icon: Icons.event_note_rounded,
        color: Colors.deepOrangeAccent,
      ),
      MenuItem(
        id: 22,
        title: "Collections & Leaderboard",
        icon: Icons.emoji_events_rounded,
        color: Colors.amber,
      ),
      MenuItem(
        id: 23,
        title: "Exhibitions",
        icon: Icons.storefront_rounded,
        color: Color(0xFF4F6693),
      ),
      MenuItem(
        id: 3,
        title: "School List",
        icon: Icons.school,
        color: Colors.green,
      ),
      MenuItem(
        id: 4,
        title: "Circular List",
        icon: Icons.announcement,
        color: Colors.purple,
      ),
      MenuItem(
        id: 5,
        title: "Status Report",
        icon: Icons.assignment_turned_in,
        color: Colors.purpleAccent,
      ),
      // MenuItem(
      //   id: 6,
      //   title: "Record Collection",
      //   icon: Icons.payment,
      //   color: Colors.pink,
      // ),
      // No API call on the dashboard: a role without PAYMENT_SUBMISSIONS sees a
      // "no access" state inside the screen (403).
      MenuItem(
        id: 25,
        title: "Payment Submissions",
        icon: Icons.receipt_long_rounded,
        color: Color(0xFF4F6693),
      ),
      // Company-wide; roles without access see "No access" inside (403).
      MenuItem(
        id: 27,
        title: "Revenue Tracker",
        icon: Icons.query_stats_rounded,
        color: Color(0xFF0891B2),
      ),
      MenuItem(
        id: 12,
        title: "Important Info",
        icon: Icons.info_outline,
        color: Colors.redAccent,
      ),
      MenuItem(
        id: 14,
        title: "Zero Activity",
        icon: Icons.do_not_disturb,
        color: Colors.blueGrey,
      ),
      MenuItem(
        id: 19,
        title: "Root Tracker",
        icon: Icons.route,
        color: Colors.lightBlue,
      ),
    ]);

    if (schoolUserType == "Admin" ||
        schoolUserType == "Support") {
      menus.add(
        MenuItem(
          id: 16,
          title: "Alerts",
          icon: Icons.notifications_active,
          color: Colors.red,
        ),
      );
    }
  }

  // Team Work hub for the team lead (Chanthru only; see core/feature_flags.dart).
  if (kTeamWorkEnabled && schoolUserType.trim().toLowerCase() == "admin") {
    menus.add(
      MenuItem(
        id: 26,
        title: "Team Work",
        icon: Icons.groups_rounded,
        color: const Color(0xFF7C3AED),
      ),
    );
  }

  if (schoolUserType.trim().toLowerCase() == "admin") {
    menus.add(
      MenuItem(
        id: 18,
        title: "Server Status",
        icon: Icons.dns,
        color: Colors.teal,
      ),
    );
  }

  if (!(vimsUserType == "19" ||
      schoolUserType == "MyTeam")) {
    menus.addAll([
      MenuItem(
        id: 10,
        title: "Customer Details",
        icon: Icons.business,
        color: Colors.cyan,
      ),
      // MenuItem(
      //   id: 15,
      //   title: "Renewal POs",
      //   icon: Icons.autorenew,
      //   color: Colors.teal,
      // ),
      MenuItem(
        id: 9,
        title: "Local Conveyence",
        icon: Icons.directions_car,
        color: Colors.indigo,
      ),
      MenuItem(
        id: 8,
        title: "Advance Tour Expense",
        icon: Icons.attach_money,
        color: Colors.deepOrange,
      ),
    ]);
  }

  // Common section
  if (vimsUserType != "19") {
    menus.addAll([
      MenuItem(
        id: 11,
        title: "School Documents",
        icon: Icons.folder_open,
        color: Colors.brown,
      ),
      MenuItem(
        id: 13,
        title: "Management Videos",
        icon: Icons.video_library,
        color: Colors.deepPurple,
      ),
    ]);
  }

  // Tickets (replaces Chat, id 20): every user type can raise app issues;
  // Admin / Support also change the status.
  menus.add(
    MenuItem(
      id: 24,
      title: "Tickets",
      icon: Icons.confirmation_number_outlined,
      color: Colors.green,
    ),
  );

  return menus;
}