class AppEndpoint {
  static const versioncheckendpoint = "api/mobile/VersionCheckForApp";
  static const validateloginendpoint = "api/mobile/login";
  static const forgetPassword = "api/mobile/forgot-password";
  static const demolistendpoint = "GetDemosByLoginId";
  static const schoollistendpoint = "DemoMySchoolList";
  static const createdemoendpoint = "DemoCreateOrEditDemo";
  static const changepasswordendpoint = "api/mobile/change-password";
  static const getusagecount = "GetUsageReport";
  static const managementinfo = "GetManagementNumbers";
  static const circularreport = "GetVoiceCircularReport";
  static const managementvideos = "api/mobile/GetVideos";
  static const localconveyence = "/api/mobile/ViewExpenses";
  static const customerslist = "api/mobile/customers";
  static const customerinfo = "api/AppDetails/GetIndvidualCustomerInfo";
  static const schooldocuments = "api/mobile/GetSchoolDocuments";
  static const getimportantinfo = "GetImportantInfo";
  static const getAdvanceTourExpenses = "api/mobile/GetAdvanceTourExpenses";
  static const getSchoolName = "api/GetDetails/DemoGetCustomerList";
  static const getFinancialyear = "/api/mobile/financial-years";
  static const getPaymentMode = "/api/mobile/payment-modes";
  static const getInvoiceValue = "api/GetDetails/DemoGetInvoiceByCustomerID";

  static String getPoNumberByCustomer(String customerId) =>
      "api/mobile/customers/$customerId/purchase-orders";
  static String getReniwedPos(String financialYearId,
      String months,
      bool expiredNotRenewed) =>"api/mobile/renewal-po?financialYearId=$financialYearId,months=$months,expiredNotRenewed=$expiredNotRenewed";
  static const getindiualpoforapp = "api/AppDetails/GetIndvidualSchoolPoInfoForApp";
  static const demoCreateOrEdit = "DemoCreateOrEditDemo";
  static const getlocalconviencedetail = "api/GetDetails/GetLocalExpenseSummary";
  static const gettourexpensedetal = "api/GetDetails/GetTourExpenseSummary";
  static const getsalespersondetails = "api/AppDetails/GetSalesPersonDD";
  static const getreportingmembers = "api/mobile/GetReportingMembersByHierarchy";
  static String getOverallDetails(String memberId) =>
      "api/mobile/GetOverallTripDetails?UserId=$memberId";
  static const getpresignedurl = "get-s3-presigned-url";
  static const postInitiateCall = "InitiateDemoCallByDemoID";
  static const manageTrip = "/api/mobile/ManageTripDetails";
  static const updateDailyVisit = "/api/mobile/UpdateDailyVisitWithLocation";
  // Root Tracker — GPS breadcrumbs of a running trip (backend to implement)
  // HIDDEN: not called while kUploadTripLocations (today_visit_viewmodal.dart)
  // is false, because the backend API isn't live yet.
  static const saveTripLocations = "/api/mobile/SaveTripLocations";
  static String getTripLocations(String userId, String date) =>
      "api/mobile/GetTripLocations?UserId=$userId&Date=$date";
  static const addTourexpence = "/api/mobile/ManageTourExpense";
  // static const uploadfiles = "api/AppDetails/UploadExpenseFiles";
  static const uploadfiles = "api/mobile/UploadExpenseFiles";
  static const createpayment = "api/mobile/payments";
  static const getalertdata = "alert_messages";
  static const demoedit = "GetDemoDetailsByDemoId";
  static const GetFeedbackRequirements = "api/AppDetails/GetFeedbackRequirements";
  static const SchoolUsageReport = "SchoolUsageReport";
  static const addLocalExpense = "api/mobile/ManageLocalExpense";
  static const resetPassword = "api/mobile/reset-password";
  static const dialoutServerList = "api/insights/dialout-server/list-server";
  static const dialoutServerUpdateFlag = "api/insights/dialout-server/update-server-flag";
  static const graditServerList = "api/insights/gradit/list-server";
  static const graditServerUpdateFlag = "api/insights/gradit/update-server-flag";

  // Home card: this month's billing + collection totals
  static const collectionsCurrentMonth = "api/mobile/collections/current-month";
  // Collections screen + leaderboard: money collected per month of a financial year
  static const collectionsMonthwise = "api/mobile/collections/monthwise";
  // Revenue Tracker: company-wide billing / collection / pending per month
  static const revenueTracker = "api/mobile/revenue-tracker";

  // Payment submissions (payment proof against a pending proforma)
  static const paymentSubmissions = "api/mobile/payment-submissions";
  static const paymentSubmissionCustomers = "api/mobile/payment-submissions/customers";
  static String paymentSubmissionProformas(int customerId) =>
      "api/mobile/payment-submissions/customers/$customerId/proformas";
  static const paymentSubmissionExtract = "api/mobile/payment-submissions/extract";
  static String paymentSubmissionById(int id) => "api/mobile/payment-submissions/$id";
  static String paymentSubmissionWithdraw(int id) => "api/mobile/payment-submissions/$id/withdraw";

  // Exhibitions (trade-show voice demos + leads)
  static const exhibitions = "api/mobile/exhibitions";
  static String exhibitionById(String id) => "api/mobile/exhibitions/$id";
  /// Active SCORE users to pick the travelling team from (leaders only).
  static const exhibitionAttendeeOptions = "api/mobile/exhibitions/attendee-options";
  static String exhibitionDemos(String id) => "api/mobile/exhibitions/$id/demos";
  static String exhibitionLeads(String id) => "api/mobile/exhibitions/$id/leads";
  static String exhibitionVoiceTemplates(String id) =>
      "api/mobile/exhibitions/$id/voice-templates";
  static String exhibitionVoiceTemplateById(String templateId) =>
      "api/mobile/exhibitions/voice-templates/$templateId";
  static String exhibitionDemoById(String demoId) => "api/mobile/exhibitions/demos/$demoId";
  static String exhibitionLeadById(String leadId) => "api/mobile/exhibitions/leads/$leadId";
  /// Capture lead. Called with the EXHIBITION id (leads belong to the
  /// exhibition, not a demo) although the path says demos.
  static String exhibitionDemoInterest(String exhibitionId) =>
      "api/mobile/exhibitions/$exhibitionId/leads";

  // Ticket Raising (see docs/TICKET_API.md)
  static const tickets = "api/mobile/tickets";
  static String ticketById(String id) => "api/mobile/tickets/$id";
  static String ticketStatus(String id) => "api/mobile/tickets/$id/status";
  static String ticketAssign(String id) => "api/mobile/tickets/$id/assign";
  static const ticketAssignees = "api/mobile/tickets/assignees";
  static const ticketDeviceToken = "api/mobile/tickets/device-token";

  // Team Work (see docs/TEAMWORK_API.md)
  static const teamProjects = "api/mobile/team/projects";
  static String teamProjectById(String id) => "api/mobile/team/projects/$id";
  static const teamTasks = "api/mobile/team/tasks";
  static String teamTaskById(String id) => "api/mobile/team/tasks/$id";
  static String teamTaskStatus(String id) => "api/mobile/team/tasks/$id/status";
  static String teamTaskAssign(String id) => "api/mobile/team/tasks/$id/assign";
  static String teamTaskNotes(String id) => "api/mobile/team/tasks/$id/notes";
  static const teamMembers = "api/mobile/team/members";
  static const teamAnnouncements = "api/mobile/team/announcements";
}
