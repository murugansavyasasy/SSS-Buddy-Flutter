import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sssbuddy/view/RecordVoice/widgets/create_button_widget.dart';
import 'package:sssbuddy/view/RecordVoice/widgets/playback_card_widget.dart';
import 'package:sssbuddy/view/RecordVoice/widgets/upload_overlay_widget.dart';
import 'package:sssbuddy/viewModel/demolist_view_model.dart';
import '../../Values/Colors/app_colors.dart';
import '../../auth/model/Demolist.dart';
import '../../auth/model/UploadState.dart';
import '../../components/CustomRecordingButton.dart';
import '../../components/demo_video_whatsapp.dart';
import '../../components/CustomRecordingWaveWidget.dart';
import '../../components/master_detail.dart';
import '../../components/toolbar_layout.dart';
import '../../core/audio/voice_audio.dart';
import '../../viewModel/record_voice_viewmodel.dart';
import '../dashboard.dart';

class RecordVoiceScreen extends ConsumerStatefulWidget {
  final Demolist item;

  /// iPad: shown as a centred popup card over the previous screen instead of
  /// a full page (see the recordvoice route).
  final bool asDialog;
  const RecordVoiceScreen({
    super.key,
    required this.item,
    this.asDialog = false,
  });

  @override
  ConsumerState<RecordVoiceScreen> createState() => _RecordVoiceScreenState();
}

class _RecordVoiceScreenState extends ConsumerState<RecordVoiceScreen> with WidgetsBindingObserver  {
  bool isRecording = false;
  bool _isPlaying = false;
  bool _isBusy = false;
  Timer? _recordingTimer;
  int _elapsedSeconds = 0;
  static const int maxRecordingSeconds = 181;
  late final AudioRecorder _audioRecorder;
  String? _audioPath;
  DateTime? _recordingStart;

  final AudioPlayer _audioPlayer = AudioPlayer();

  /// Popup mode keeps its own messenger so snackbars (and RETRY) show inside
  /// the popup instead of behind its barrier.
  final _dialogMessengerKey = GlobalKey<ScaffoldMessengerState>();
  ScaffoldMessengerState? get _messenger => widget.asDialog
      ? _dialogMessengerKey.currentState
      : ScaffoldMessenger.maybeOf(context);
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  int get _recordedDurationSeconds {
    if (_recordingStart == null) return 0;
    return DateTime.now().difference(_recordingStart!).inSeconds;
  }

  double get _progress {
    if (_duration.inMilliseconds == 0) return 0;
    return (_position.inMilliseconds / _duration.inMilliseconds).clamp(
      0.0,
      1.0,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audioRecorder = AudioRecorder();

    _audioPlayer.durationStream.listen((d) {
      if (d != null && mounted) setState(() => _duration = d);
    });
    _audioPlayer.positionStream.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _audioPlayer.playerStateStream.listen((state) {
      if (!mounted) return;

      setState(() {
        _isPlaying = state.playing;
      });

      if (state.processingState == ProcessingState.completed) {
        _audioPlayer.stop();
        _audioPlayer.seek(Duration.zero);
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _handleBackgroundState();
    }
  }

  Future<void> _handleBackgroundState() async {
    if (_audioPlayer.playing) {
      await _audioPlayer.pause();

      if (mounted) {
        setState(() {
          _isPlaying = false;
        });
      }
    }

    if (isRecording) {
      await _stopRecording();

      if (mounted) {
        setState(() {
          isRecording = false;
        });
      }
    }
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _recordingTimer?.cancel();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    try {
      final id = List.generate(
        10,
        (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[Random().nextInt(36)],
      ).join();

      setState(() {
        _audioPath = null;
        _isPlaying = false;
        _duration = Duration.zero;
        _position = Duration.zero;
        _recordingStart = null;
        _elapsedSeconds = 0;
      });

      _recordingStart = DateTime.now();

      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
        if (!mounted) return;

        setState(() => _elapsedSeconds++);

        if (_elapsedSeconds >= maxRecordingSeconds) {
          timer.cancel();

          await _stopRecording();

          setState(() {
            isRecording = false;
          });

          _showSnackBar(
            "Maximum recording limit (3 minutes) reached",
            isError: false,
          );
        }
      });

      // path_provider is not available on Web; the web recorder ignores the path.
      final path = kIsWeb
          ? '$id.m4a'
          : '${(await getApplicationDocumentsDirectory()).path}/$id.m4a';

      await _audioRecorder.start(voiceRecordConfig, path: path);
    } catch (e) {
      debugPrint("Recording error: $e");
    }
  }

  Future<void> _loadDuration(String path) async {
    try {
      final d = kIsWeb
          ? await _audioPlayer.setUrl(path)
          : await _audioPlayer.setFilePath(path);
      // Browser recordings often carry no duration; use the recorded time.
      if (kIsWeb && (d == null || d == Duration.zero) && mounted) {
        setState(() => _duration = Duration(seconds: _elapsedSeconds));
      }
    } catch (e) {
      debugPrint("Duration load error: $e");
    }
  }

  Future<void> _stopRecording() async {
    _recordingTimer?.cancel();
    _recordingTimer = null;

    final path = await _audioRecorder.stop();
    if (path != null) {
      setState(() => _audioPath = path);
      await _loadDuration(path);
    }
  }

  Future<void> _record() async {
    if (_isBusy) return;
    _isBusy = true;

    HapticFeedback.mediumImpact();

    final result = await Permission.microphone.request();
    print("Permission result: $result");

    if (result.isGranted) {
      if (!isRecording) {
        setState(() => isRecording = true);
        await _startRecording();
      } else {
        await _stopRecording();
        setState(() => isRecording = false);
      }
    } else if (result.isPermanentlyDenied) {
      showMicPermissionDialog(context);
    } else {
      _showSnackBar("Microphone permission denied", isError: true);
    }

    _isBusy = false;
  }

  void showMicPermissionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Microphone Access Required"),
        content: const Text(
          "Please allow microphone access in Settings to record audio.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await openAppSettings();
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  Future<void> _togglePlay() async {
    if (_audioPath == null) return;

    if (_isPlaying) {
      await _audioPlayer.pause();
      setState(() => _isPlaying = false);
    } else {
      try {

        if (_audioPlayer.audioSource == null) {
          kIsWeb
              ? await _audioPlayer.setUrl(_audioPath!)
              : await _audioPlayer.setFilePath(_audioPath!);
        }

        await prepareVoicePlayback();
        // play() completes only when playback ends, so don't wait for it.
        unawaited(_audioPlayer.play());
        setState(() => _isPlaying = true);
      } catch (e) {
        debugPrint("Playback error: $e");
      }
    }
  }

  Future<void> _onCreatePressed() async {
    if (_audioPath == null) return;
    await ref
        .read(recordVoiceViewModelProvider.notifier)
        .createAndUpload(
          audioPath: _audioPath!,
          demoId: widget.item.demoId.toString(),
          durationSeconds: _recordedDurationSeconds,
        );
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    _messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade600 : Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showRetrySnackBar({required String message, UploadStep? failedStep}) {
    if (!mounted) return;

    final stepLabel = switch (failedStep) {
      UploadStep.gettingPresignedUrl => "Step 1 (Preparing) failed",
      UploadStep.uploadingToS3 => "Step 2 (Uploading) failed",
      UploadStep.initiatingCall => "Step 3 (Initiating call) failed",
      _ => "Upload failed",
    };

    _messenger?.showSnackBar(
      SnackBar(
        content: Text("$stepLabel — $message"),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        action: SnackBarAction(
          label: "RETRY",
          textColor: Colors.white,
          onPressed: () {
            ref.read(recordVoiceViewModelProvider.notifier).retry();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<UploadState>>(recordVoiceViewModelProvider, (
      _,
      next,
    ) {
      final state = next.value;
      if (state == null) return;

      if (state.step == UploadStep.failed) {
        _showRetrySnackBar(
          message: state.errorMessage ?? "Something went wrong.",
          failedStep: state.failedStep,
        );
      }
    });

    final uploadState = ref.watch(recordVoiceViewModelProvider).value;
    final isUploading =
        uploadState != null &&
        [
          UploadStep.gettingPresignedUrl,
          UploadStep.uploadingToS3,
          UploadStep.initiatingCall,
          UploadStep.success,
        ].contains(uploadState.step);

    final overlay = isUploading
        ? UploadOverlayWidget(
            step: uploadState.step,
            onSuccessOkay: uploadState.step == UploadStep.success
                ? () {
                    ref.invalidate(demoviewProvider);
                    Navigator.pop(context);
                  }
                : null,
            onWhatsApp: uploadState.step == UploadStep.success &&
                    canSendDemoVideoTo(widget.item.principalNumber.toString())
                ? () => sendSchoolDemoVideoOnWhatsApp(
                      context,
                      number: widget.item.principalNumber.toString(),
                      schoolName: widget.item.schoolName,
                    )
                : null,
          )
        : null;

    if (widget.asDialog) {
      return PopScope(
        canPop: !isUploading,
        child: _buildDialog(isUploading, overlay),
      );
    }

    return WillPopScope(
      onWillPop: () async => !isUploading,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: AppColors.primary,
          body: Stack(
            children: [
              Column(
                children: [
                  const ToolbarLayout(
                    title: "Record Voice",
                    navigateTo: Dashboard(),
                  ),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(
                        horizontal: isTablet(context)
                            ? pageSide(context, maxWidth: 560)
                            : 20,
                        vertical: 20,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(25),
                        ),
                      ),
                      child: Column(
                        children: [
                          const SizedBox(height: 40),
                          ..._recorderContent(isUploading),
                          const Spacer(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (overlay != null) overlay,
            ],
          ),
        ),
      ),
    );
  }

  /// Recorder, timer, playback and Create button — shared by page and popup.
  List<Widget> _recorderContent(bool isUploading) => [
        if (isRecording) ...[
          const CustomRecordingWaveWidget(),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  "${_formatDuration(_elapsedSeconds)} / 03:00",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 20),

        CustomRecordingButton(
          isRecording: isRecording,
          onPressed: isUploading ? () {} : _record,
        ),
        const SizedBox(height: 20),

        if (_audioPath != null) ...[
          PlaybackCardWidget(
            isPlaying: _isPlaying,
            progress: _progress,
            position: _position,
            totalDuration: _duration,
            onTogglePlay: _togglePlay,
          ),
          const SizedBox(height: 40),
          CreateButtonWidget(
            isLoading: isUploading,
            onPressed: _onCreatePressed,
          ),
        ],

      ];

  /// iPad popup: white card (max 480 wide) centred over a dimmed barrier.
  Widget _buildDialog(bool isUploading, Widget? overlay) {
    return ScaffoldMessenger(
      key: _dialogMessengerKey,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.antiAlias,
                  elevation: 12,
                  child: Stack(
                    children: [
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 12, 12, 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    "Record Voice",
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF1C2340),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: "Close",
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: isUploading
                                      ? null
                                      : () => Navigator.maybePop(context),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(height: 16),
                                  ..._recorderContent(isUploading),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (overlay != null) Positioned.fill(child: overlay),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _formatDuration(int seconds) {
  final m = (seconds ~/ 60).toString().padLeft(2, '0');
  final s = (seconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}