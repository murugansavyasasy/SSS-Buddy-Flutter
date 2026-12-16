import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sssbuddy/view/root_mapview.dart';
import 'package:sssbuddy/view/status_report.dart';

import '../Values/Colors/app_colors.dart';
import '../components/toolbar_layout.dart';
import '../core/storage/secure_storage.dart';
import '../viewModel/today_visit_viewmodal.dart';
import '../components/form_width.dart';

class TodayVisitPage extends ConsumerStatefulWidget {
  const TodayVisitPage({super.key});

  @override
  ConsumerState<TodayVisitPage> createState() => _TodayVisitPageState();
}

class _TodayVisitPageState extends ConsumerState<TodayVisitPage>
    with WidgetsBindingObserver {
  bool isTripStarted = false;
  bool isStartingTrip = false;
  bool isLoadingTrip = true;
  Timer? _midnightTimer;
  final TextEditingController dateController = TextEditingController();
  final TextEditingController schoolController = TextEditingController();
  final TextEditingController areaController = TextEditingController();
  final TextEditingController districtController = TextEditingController();
  final TextEditingController personNameController = TextEditingController();
  final TextEditingController contactController = TextEditingController();
  final TextEditingController remarkController = TextEditingController();

  String? selectedPerson;
  String? selectedReason;

  final List<String> persons = [
    "Owner",
    "Chairman",
    "Principal",
    "Admin",
    "Others",
  ];
  final List<String> reasons = [
    "Couldn't meet",
    "Met, couldn't give demo",
    "Met and demo given",
    "To sign/set up POC",
    "To sign PO",
    "Training for existing POC/live school",
    "General visit",
    "Payment collection",
    "Others",
  ];

  static const Color primaryColor = Color(0xFF1A1F36);
  static const Color accentColor = Color(0xFF4F6FFF);
  static const Color successColor = Color(0xFF22C55E);
  static const Color dangerColor = Color(0xFFEF4444);
  static const Color cardColor = Colors.white;
  static const Color mutedText = Color(0xFF8A94A6);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    dateController.text = _formattedToday();
    _initTripState();
  }

  Future<void> _initTripState() async {
    final today = _formattedToday();

    try {
      // Server is the source of truth: today's trip with end_time null
      // means the trip is still running, so START must stay hidden.
      final openToday =
          await ref.read(todayVisitProvider.notifier).hasOpenTripToday();
      if (openToday) {
        await SecureStorage.saveTripData(true, today);
      } else {
        await SecureStorage.clearTripData();
      }
      isTripStarted = openToday;
    } catch (e) {
      print("hasOpenTripToday Error => $e");
      // API failed – fall back to the locally stored trip state.
      final storedStarted = await SecureStorage.getTripStarted();
      final storedDate = await SecureStorage.getTripStartDate();

      if (storedStarted && storedDate != null && storedDate == today) {
        isTripStarted = true;
      } else {
        await SecureStorage.clearTripData();
        isTripStarted = false;
      }
    }

    if (!mounted) return;
    setState(() {
      isLoadingTrip = false;
    });
    // App was restarted mid-trip: pick GPS tracking back up for Root Tracker.
    if (isTripStarted) {
      unawaited(
          ref.read(todayVisitProvider.notifier).resumeTrackingIfNeeded());
    }
    _scheduleMidnightRefresh();
  }

  /// When the date changes, re-check so START shows again for the new day.
  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(
      nextMidnight.difference(now) + const Duration(seconds: 1),
      () {
        if (!mounted) return;
        dateController.text = _formattedToday();
        _initTripState();
      },
    );
  }
  String _monthName(int month) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return months[month - 1];
  }

  String _formattedToday() {
    final now = DateTime.now();
    return "${now.day.toString().padLeft(2, '0')}-${_monthName(now.month)}-${now.year}";
  }

  Future<void> pickDate() async {
    if (!isTripStarted) return;
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2023),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: accentColor,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        dateController.text =
        "${picked.day.toString().padLeft(2, '0')}-${_monthName(picked.month)}-${picked.year}";
      });
    }
  }

  String? _validateFields() {
    if (schoolController.text.trim().isEmpty) return "School Name is required";
    if (areaController.text.trim().isEmpty) return "Area is required";
    if (districtController.text.trim().isEmpty) return "District is required";
    if (selectedPerson == null) return "Please select Person Met";
    if (selectedReason == null) return "Please select Reason for Visit";
    final contact = contactController.text.trim();
    if (contact.isNotEmpty && !RegExp(r'^\d{10}$').hasMatch(contact)) {
      return "Contact Number must be 10 digits";
    }
    return null;
  }

  Future<bool> _confirmEndDay() => _confirm(
        title: "End today's trip?",
        message: 'Location tracking will stop for today.',
        confirmLabel: 'End Trip',
        confirmColor: dangerColor,
      );

  /// Asked before the Record Visit API call.
  Future<bool> _confirmRecordVisit() {
    final school = schoolController.text.trim();
    final date = dateController.text.trim();
    return _confirm(
      title: 'Record this visit?',
      message: date.isEmpty
          ? 'Your visit to $school will be saved.'
          : 'Your visit to $school on $date will be saved.',
      confirmLabel: 'Record',
      confirmColor: accentColor,
    );
  }

  /// Cancel / confirm popup shared by End Day and Record Visit.
  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    required Color confirmColor,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        // iPad: don't stretch the dialog edge to edge (phones are narrower).
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: primaryColor),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: const TextStyle(fontSize: 16, color: mutedText),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryColor,
                          side: const BorderSide(color: Color(0xFFCDD3DF)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cancel',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: confirmColor,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(confirmLabel,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        ),
      ),
    );
    return ok == true;
  }

  bool _endingTrip = false;
  bool _recordingVisit = false;

  /// Message of the full-screen loader; null hides it.
  String? _loaderText;

  /// END DAY: no form validation, just confirm and stop the trip.
  Future<void> _handleEndDay() async {
    if (_endingTrip) return;
    if (!await _confirmEndDay() || !mounted) return;
    _endingTrip = true;
    setState(() => _loaderText = "Ending your trip…");
    final bool success;
    try {
      success = await ref.read(todayVisitProvider.notifier).manageTrip("stop");
    } finally {
      _endingTrip = false;
      if (mounted) setState(() => _loaderText = null);
    }
    if (!mounted) return;
    if (success) {
      await SecureStorage.clearTripData();
      setState(() => isTripStarted = false);
      _clearForm();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Trip ended successfully!"),
          backgroundColor: successColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Failed to end trip. Try again."),
          backgroundColor: dangerColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  void _clearForm() {
    schoolController.clear();
    areaController.clear();
    districtController.clear();
    personNameController.clear();
    contactController.clear();
    remarkController.clear();
    setState(() {
      selectedPerson = null;
      selectedReason = null;
      dateController.text = _formattedToday();
    });
  }

  // Samsung keyboards can leave a stale bottom inset when the app goes to the
  // background with a field focused; drop focus so the keyboard really closes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    dateController.dispose();
    schoolController.dispose();
    areaController.dispose();
    districtController.dispose();
    personNameController.dispose();
    contactController.dispose();
    remarkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
    Scaffold(
      backgroundColor: AppColors.primary,
      // Don't shrink the body for the keyboard: a stale inset (Samsung) left
      // half the screen empty. The form scrolls above the keyboard instead.
      resizeToAvoidBottomInset: false,
      body: Column(
        children: [
          ToolbarLayout(
            title: "Today Visit",
            navigateTo: const StatusReport(),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFFF5F7FA),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(25),
                  topRight: Radius.circular(25),
                ),
              ),
              child: Column(
                children: [
                  _buildStatusBanner(),

                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                          formSidePadding(context, 20),
                          0,
                          formSidePadding(context, 20),
                          20 + MediaQuery.viewInsetsOf(context).bottom),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSectionCard(
                            icon: Icons.event_note_rounded,
                            title: "Visit Details",
                            children: [
                              _buildDateField(),
                              _buildInputField(
                                controller: schoolController,
                                label: "School Name",
                                icon: Icons.school_outlined,
                                required: true,
                                hint: "Enter school name",
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildInputField(
                                      controller: areaController,
                                      label: "Area",
                                      icon: Icons.location_on_outlined,
                                      required: true,
                                      hint: "Enter area",
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _buildInputField(
                                      controller: districtController,
                                      label: "District",
                                      icon: Icons.map_outlined,
                                      required: true,
                                      hint: "Enter district",
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _buildSectionCard(
                            icon: Icons.person_outline_rounded,
                            title: "Contact Info",
                            children: [
                              _buildDropdown(
                                value: selectedPerson,
                                label: "Person Met",
                                icon: Icons.badge_outlined,
                                items: persons,
                                required: true,
                                onChanged: (val) =>
                                    setState(() => selectedPerson = val),
                              ),
                              _buildInputField(
                                controller: personNameController,
                                label: "Name of the Person",
                                icon: Icons.person_outlined,
                                hint: "Enter name",
                              ),
                              _buildInputField(
                                controller: contactController,
                                label: "Contact Number",
                                icon: Icons.phone_outlined,
                                keyboardType: TextInputType.phone,
                                hint: "Enter 10-digit mobile number",
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(10),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _buildSectionCard(
                            icon: Icons.notes_rounded,
                            title: "Visit Notes",
                            children: [
                              _buildDropdown(
                                value: selectedReason,
                                label: "Reason for Visit",
                                icon: Icons.help_outline_rounded,
                                items: reasons,
                                required: true,
                                onChanged: (val) =>
                                    setState(() => selectedReason = val),
                              ),
                              _buildInputField(
                                controller: remarkController,
                                label: "Any Other Specific Remarks?",
                                icon: Icons.chat_bubble_outline_rounded,
                                maxLines: 3,
                                hint: "Enter remarks",
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  _buildFixedBottomButtons(),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
        if (_loaderText != null) _TripLoader(text: _loaderText!),
      ],
    );
  }

  Widget _buildFixedBottomButtons() {
    return Container(
      // iPad: line the buttons up with the centred form column.
      padding: EdgeInsets.fromLTRB(
          formSidePadding(context, 20), 12, formSidePadding(context, 20), 0),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FA),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 24),
        child: Row(
          children: [
            Expanded(child: _buildRecordVisitButton()),
            const SizedBox(width: 12),
            Expanded(child: _buildEndDayButton()),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBanner() {
    if (isLoadingTrip) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      margin: EdgeInsets.fromLTRB(
          formSidePadding(context, 20), 20, formSidePadding(context, 20), 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isTripStarted
              ? [const Color(0xFF16A34A), const Color(0xFF22C55E)]
              : [const Color(0xFFDC2626), const Color(0xFFEF4444)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isTripStarted
                  ? Icons.directions_car_rounded
                  : Icons.car_crash_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isTripStarted ? "Trip In Progress" : "No Active Trip",
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                Text(
                  isTripStarted
                      ? "Tracking your route"
                      : "Start your trip now",
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          if (!isTripStarted)
            isStartingTrip
                ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                setState(() {
                  isStartingTrip = true;
                  _loaderText = "Starting your trip…";
                });
                final success = await ref
                    .read(todayVisitProvider.notifier)
                    .manageTrip("start");
                if (!mounted) return;
                setState(() {
                  isStartingTrip = false;
                  _loaderText = null;
                });
                if (success) {
                  final today = _formattedToday();
                  await SecureStorage.saveTripData(true, today);
                  setState(() => isTripStarted = true);
                } else {
                  setState(() => isTripStarted = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text(
                          "Couldn't start trip. Check location and try again."),
                      backgroundColor: dangerColor,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  );
                }
              },
              child: const Text(
                "START",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),

          if (isTripStarted)
            const Icon(
              Icons.check_circle,
              color: Colors.white,
            ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: accentColor, size: 16),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF0F1F5)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildDateField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: pickDate,
        child: AbsorbPointer(
          child: _buildInputField(
            controller: dateController,
            label: "Visit Date",
            icon: Icons.calendar_today_outlined,
            required: true,
            readOnly: true,
            suffixIcon: Icons.edit_calendar_rounded,
          ),
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    bool required = false,
    bool readOnly = false,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
    IconData? suffixIcon,
  }) {
    final isEnabled = isTripStarted;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isEnabled ? primaryColor : mutedText,
                  letterSpacing: 0.2,
                ),
              ),
              if (required)
                const Text(
                  " *",
                  style: TextStyle(color: dangerColor, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            enabled: isEnabled,
            readOnly: readOnly,
            maxLines: maxLines,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            style: TextStyle(
              fontSize: 14,
              color: isEnabled ? primaryColor : mutedText,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: 13,
                color: mutedText.withOpacity(0.7),
              ),
              prefixIcon: Icon(
                icon,
                size: 18,
                color: isEnabled ? accentColor : mutedText,
              ),
              suffixIcon: suffixIcon != null
                  ? Icon(
                suffixIcon,
                size: 18,
                color: isEnabled ? accentColor : mutedText,
              )
                  : null,
              filled: true,
              fillColor: isEnabled ? Colors.white : const Color(0xFFF8F9FF),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE8EAF0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE8EAF0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: accentColor, width: 1.5),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFEEF0F5)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown({
    required String? value,
    required String label,
    required IconData icon,
    required List<String> items,
    required Function(String?) onChanged,
    bool required = false,
  }) {
    final isEnabled = isTripStarted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isEnabled ? primaryColor : mutedText,
                  letterSpacing: 0.2,
                ),
              ),
              if (required)
                const Text(
                  " *",
                  style: TextStyle(color: dangerColor, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            value: value,
            isExpanded: true,
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: isEnabled ? accentColor : mutedText,
            ),
            style: TextStyle(
              fontSize: 14,
              color: isEnabled ? primaryColor : mutedText,
              fontWeight: FontWeight.w500,
            ),
            dropdownColor: Colors.white,
            decoration: InputDecoration(
              prefixIcon: Icon(
                icon,
                size: 18,
                color: isEnabled ? accentColor : mutedText,
              ),
              filled: true,
              fillColor: isEnabled ? Colors.white : const Color(0xFFF8F9FF),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE8EAF0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE8EAF0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: accentColor, width: 1.5),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFEEF0F5)),
              ),
            ),
            items: items
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: isEnabled ? onChanged : null,
            hint: Text(
              "Select $label",
              style: const TextStyle(color: mutedText, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordVisitButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        icon: const Icon(Icons.add_location_alt_outlined, size: 20),
        label: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            "RECORD A VISIT",
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: isTripStarted ? accentColor : mutedText,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
        onPressed: isTripStarted
            ? () async {
          final error = _validateFields();
          if (error != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(error)),
                  ],
                ),
                backgroundColor: dangerColor,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );
            return;
          }
          // Confirm before calling the API; ignore taps while saving.
          if (_recordingVisit) return;
          if (!await _confirmRecordVisit() || !mounted) return;
          _recordingVisit = true;
          setState(() => _loaderText = "Recording your visit…");
          try {
            final success = await ref
                .read(todayVisitProvider.notifier)
                .submitVisitRecord(
              schoolName: schoolController.text.trim(),
              area: areaController.text.trim(),
              district: districtController.text.trim(),
              personName: personNameController.text.trim(),
              contactNumber: contactController.text.trim(),
              remarks: remarkController.text.trim(),
              reasonOfVisit: selectedReason ?? "",
              personMet: selectedPerson ?? "",
              dateOfVisit: dateController.text,
            );
            if (!mounted) return;
            if (success) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text("Visit recorded successfully ✅"),
                  backgroundColor: successColor,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              );
              _clearForm();
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text("Failed to record visit ❌"),
                  backgroundColor: dangerColor,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              );
            }
          } catch (e) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(e.toString())),
            );
          } finally {
            _recordingVisit = false;
            if (mounted) setState(() => _loaderText = null);
          }
        }
            : null,
      ),
    );
  }

  Widget _buildEndDayButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        icon: const Icon(Icons.stop_circle_outlined, size: 20),
        label: const Text(
          "END DAY",
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: isTripStarted ? dangerColor : mutedText,
          padding: const EdgeInsets.symmetric(vertical: 16),
          side: BorderSide(
            color: isTripStarted ? dangerColor : mutedText,
            width: 1.5,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: isTripStarted ? () => _handleEndDay() : null,
      ),
    );
  }
}

/// Full-screen loader for Start / Record Visit / End Day: dims the page,
/// blocks taps, and shows a card with a spinner and [text].
class _TripLoader extends StatelessWidget {
  final String text;
  const _TripLoader({required this.text});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        builder: (context, t, child) => Opacity(opacity: t, child: child),
        child: Stack(
          children: [
            const ModalBarrier(dismissible: false, color: Color(0x66000000)),
            Center(
              child: Material(
                color: Colors.white,
                elevation: 8,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 60,
                        height: 60,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                strokeWidth: 4,
                                color: AppColors.primary,
                                backgroundColor: Color(0xFFE6EAF2),
                              ),
                            ),
                            Icon(Icons.directions_car_rounded,
                                color: AppColors.primary, size: 26),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        text,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        "Please wait…",
                        style: TextStyle(fontSize: 13, color: AppColors.subtle),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}