import 'package:flutter/material.dart';
import 'package:sssbuddy/View/splash.dart';
import 'package:sssbuddy/View/login.dart';
import 'package:sssbuddy/auth/model/Demolist.dart';
import 'package:sssbuddy/utils/routes/routes_name.dart';
import 'package:sssbuddy/view/advance_tour_expense.dart';
import 'package:sssbuddy/view/change_password.dart';
import 'package:sssbuddy/view/Circular/circular_listview.dart';
import 'package:sssbuddy/view/create_demo.dart';
import 'package:sssbuddy/view/dashboard.dart';
import 'package:sssbuddy/view/demolist_edit_view.dart';
import 'package:sssbuddy/view/local_conveyence.dart';
import 'package:sssbuddy/view/management_videos.dart';
import 'package:sssbuddy/view/record_collection.dart';
import 'package:sssbuddy/view/RecordVoice/record_voice.dart';
import 'package:sssbuddy/view/school_documents.dart';
import 'package:sssbuddy/view/school_listview.dart';
import 'package:sssbuddy/view/UsageCount/usage_count.dart';
import 'package:sssbuddy/view/status_report.dart';
import 'package:sssbuddy/view/tour_settlement.dart';

import '../../view/Alert/alert.dart';
import '../../view/Renewal_POs.dart';
import '../../view/chat/chat_list_view.dart';
import '../../view/chat/chat_room_view.dart';
import '../../view/chat/new_chat_view.dart';
import '../../auth/model/FollowUpModel.dart';
import '../../view/followup/followup_form_view.dart';
import '../../view/followup/followup_list_view.dart';
import '../../view/collections/collections_view.dart';
import '../../view/revenue_tracker/revenue_tracker_view.dart';
import '../../view/exhibition/exhibition_list_view.dart';
import '../../view/customer_list_view.dart';
import '../../view/demo_list.dart';
import '../../view/feedback.dart';
import '../../view/important_info.dart';
import '../../view/otp_screen.dart';
import '../../view/reset_password_screen.dart';
import '../../view/payment_submission/payment_submissions_view.dart';
import '../../view/root_tracker.dart';
import '../../view/server_status.dart';
import '../../view/zero_activity.dart';
import '../../view/ticket/ticket_detail_view.dart';
import '../../view/ticket/ticket_form_view.dart';
import '../../view/ticket/ticket_list_view.dart';
import '../../view/teamwork/announcement_list_view.dart';
import '../../view/teamwork/dev_dashboard_view.dart';
import '../../view/teamwork/dev_leaderboard_view.dart';
import '../../view/teamwork/project_detail_view.dart';
import '../../view/teamwork/project_form_view.dart';
import '../../view/teamwork/project_list_view.dart';
import '../../view/teamwork/task_detail_view.dart';
import '../../view/teamwork/task_form_view.dart';
import '../../view/teamwork/task_list_view.dart';

class Routes {
  /// True on iPad-sized screens (shortest side ≥ 600 pt).
  static bool _isTablet() {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    return MediaQueryData.fromView(view).size.shortestSide >= 600;
  }

  static Route<dynamic> generateRoutes(RouteSettings settings) {
    switch (settings.name) {
      case RoutesName.splashscreen:
        return MaterialPageRoute(builder: (context) => Splash());

      case RoutesName.dashboard:
        return MaterialPageRoute(builder: (context) => Dashboard());

      case RoutesName.login:
        return MaterialPageRoute(builder: (context) => LoginScreen());

      case RoutesName.createdemo:
        return MaterialPageRoute(builder: (context) => CreateDemo());

      case RoutesName.recordvoice:
        final item = settings.arguments as Demolist;
        // iPad: centred popup over the current screen; phones: full page.
        if (_isTablet()) {
          return PageRouteBuilder(
            settings: settings,
            opaque: false,
            barrierColor: Colors.black54,
            barrierDismissible: false,
            pageBuilder: (_, _, _) =>
                RecordVoiceScreen(item: item, asDialog: true),
            transitionsBuilder: (_, animation, _, child) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: 0.96, end: 1.0).animate(
                  CurvedAnimation(parent: animation, curve: Curves.easeOut),
                ),
                child: child,
              ),
            ),
          );
        }
        return MaterialPageRoute(builder: (context) => RecordVoiceScreen(item: item));

      case RoutesName.demoedit:
        final item = settings.arguments as Demolist;
        return MaterialPageRoute(builder: (context) => DemolistEditView(item: item));


      case RoutesName.demolistview:
        return MaterialPageRoute(builder: (context) => DemoListView());

      case RoutesName.schoollistview:
        return MaterialPageRoute(builder: (context) => SchoolListview());

      case RoutesName.changepassword:
        return MaterialPageRoute(builder: (context) => ChangePassword());

      case RoutesName.circularlist:
        return MaterialPageRoute(builder: (context) => CircularListview());

      case RoutesName.managementvideos:
        return MaterialPageRoute(
          builder: (context) => const ManagementVideos(userId: '0'),
        );

      case RoutesName.customerListView:
        return MaterialPageRoute(builder: (context) => CustomerListView());

      case RoutesName.schooldocuments:
        return MaterialPageRoute(builder: (context) => SchoolDocuments());

      case RoutesName.importantinfo:
        return MaterialPageRoute(builder: (context) => ImportantInfoScreen());

      case RoutesName.advancetourexpense:
        return MaterialPageRoute(builder: (context) => AdvanceTourExpense());

      case RoutesName.localconveyence:
        return MaterialPageRoute(builder: (context) => LocalConveyence());

      case RoutesName.recordcollection:
        return MaterialPageRoute(builder: (context) => RecordCollection());

      case RoutesName.statusreport:
        return MaterialPageRoute(builder: (context) => StatusReport());

      case RoutesName.toursettlement:
        return MaterialPageRoute(builder: (context) => TourSettlement());

      case RoutesName.zero_activity:
        return MaterialPageRoute(builder: (context) => ZeroActivityScreen());

      case RoutesName.chat:
        return MaterialPageRoute(builder: (context) => const ChatListView());


      case RoutesName.devDashboard:
        return MaterialPageRoute(settings: settings, builder: (context) => const DevDashboardView());

      case RoutesName.tasks:
        return MaterialPageRoute(builder: (context) => TaskListView(filter: settings.arguments as String?));

      case RoutesName.taskForm:
        return MaterialPageRoute<bool>(builder: (context) => TaskFormView(projectId: settings.arguments as String?));

      case RoutesName.taskDetail:
        return MaterialPageRoute(builder: (context) => TaskDetailView(taskId: '${settings.arguments ?? ''}'));

      case RoutesName.projects:
        return MaterialPageRoute(builder: (context) => const ProjectListView());

      case RoutesName.projectForm:
        return MaterialPageRoute<bool>(builder: (context) => ProjectFormView(projectId: settings.arguments as String?));

      case RoutesName.projectDetail:
        return MaterialPageRoute(builder: (context) => ProjectDetailView(projectId: '${settings.arguments ?? ''}'));

      case RoutesName.announcements:
        return MaterialPageRoute(builder: (context) => const AnnouncementListView());

      case RoutesName.devLeaderboard:
        return MaterialPageRoute(builder: (context) => const DevLeaderboardView());

      case RoutesName.tickets:
        return MaterialPageRoute(builder: (context) => const TicketListView());

      case RoutesName.ticketform:
        return MaterialPageRoute<bool>(builder: (context) => const TicketFormView());

      case RoutesName.ticketdetail:
        return MaterialPageRoute(
          builder: (context) => TicketDetailView(ticketId: '${settings.arguments ?? ''}'),
        );

      case RoutesName.exhibitions:
        return MaterialPageRoute(builder: (context) => const ExhibitionListView());

      case RoutesName.collections:
        // Optional CollectionsArgs: which tab, and/or one account manager.
        final a = settings.arguments;
        return MaterialPageRoute(
          builder: (context) => CollectionsView(
            args: a is CollectionsArgs ? a : CollectionsArgs(accountManagerId: a is int ? a : null),
          ),
        );

      case RoutesName.revenueTracker:
        return MaterialPageRoute(builder: (context) => const RevenueTrackerView());

      case RoutesName.paymentSubmissions:
        return MaterialPageRoute(builder: (context) => const PaymentSubmissionsView());

      case RoutesName.followups:
        return MaterialPageRoute(builder: (context) => const FollowUpListView());

      case RoutesName.followupform:
        return MaterialPageRoute(
          builder: (context) => FollowUpFormView(
            args: settings.arguments as FollowUpFormArgs? ?? const FollowUpFormArgs(),
          ),
        );

      case RoutesName.newchat:
        return MaterialPageRoute(builder: (context) => const NewChatView());

      case RoutesName.chatroom:
        return MaterialPageRoute(
          builder: (context) => ChatRoomView(chatId: settings.arguments as String),
        );

      case RoutesName.feedback:
        return MaterialPageRoute(builder: (context) => FeedbackScreen());

      case RoutesName.alert:
        return MaterialPageRoute(builder: (context) => AlertScreen());
      case RoutesName.otp:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        final empId = args["empId"] as String? ?? "";
        final message = args["message"] as String? ?? "";
        return MaterialPageRoute(
          builder: (context) => OtpScreen(empId: empId, message: message),
        );
    // in your onGenerateRoute switch
      case RoutesName.resetpassword:
        final args = settings.arguments as Map<String, dynamic>? ?? {};
        final empId = args["empId"] as String? ?? "";
        final otp = args["otp"] as String? ?? "";

        return MaterialPageRoute(
          builder: (context) => ResetPasswordScreen(empId: empId, otp: otp),
        );
      case RoutesName.renewalPOs:
        return MaterialPageRoute(builder: (context) => const RenewalPOsPage());
      case RoutesName.serverstatus:
        return MaterialPageRoute(builder: (context) => const ServerStatusScreen());
      case RoutesName.roottracker:
        return MaterialPageRoute(builder: (context) => const RootTrackerScreen());
      default:
        return MaterialPageRoute(
          builder: (_) =>
              Scaffold(body: Center(child: Text("No routes found"))),
        );
    }
  }
}
