import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'browser_frame_stub.dart'
    if (dart.library.js_interop) 'browser_frame_web.dart';
import 'design.dart';
import 'frame_encoder.dart';
import 'response_deadline.dart';
import 'screens.dart' show demoMode;

String faceRecordingPrompt(int elapsedMs) {
  if (elapsedMs < 1500) return 'Face forward. Keep your face relaxed.';
  if (elapsedMs < 3000) return 'Hold a smile with your mouth mostly closed.';
  if (elapsedMs < 4000) return 'Relax your face again.';
  if (elapsedMs < 5500) return 'Open your mouth and hold it.';
  return 'Close your mouth. Relax your face.';
}

class CaptureScreen extends StatefulWidget {
  final VaultApi api;
  final Map<String, dynamic> session;
  final bool enrollment;
  const CaptureScreen({
    super.key,
    required this.api,
    required this.session,
    required this.enrollment,
  });
  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  CameraController? camera;
  WebSocketChannel? socket;
  StreamSubscription? subscription;
  Timer? frameTimer, captureTimer;
  late final ResponseDeadline frameDeadline, commandDeadline;
  Future<void>? cameraShutdown;
  late Map<String, dynamic> challenge;
  Map<String, dynamic> tracking = {};
  bool ready = false,
      sending = false,
      awaiting = false,
      capturing = false,
      deciding = false,
      live = false,
      stopped = false;
  int frameId = 0, lastSent = 0, countdown = 0, completed = 0, received = 0;
  final Stopwatch fpsWatch = Stopwatch()..start();
  final Stopwatch captureWatch = Stopwatch();
  double progress = 0, roundTrip = 0;
  String? error;
  String? streamNotice;
  bool transientTrackingError = false;
  String? lastScore;
  String get sid => widget.session['session_id'];
  String get secret => widget.session['session_token'];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    challenge = Map<String, dynamic>.from(widget.session['challenge']);
    live = challenge['liveness'] == null;
    frameDeadline = _deadline('face tracking');
    commandDeadline = _deadline('the capture command');
    _initialize();
  }

  ResponseDeadline _deadline(String operation) => ResponseDeadline(
    onSlow: () {
      if (mounted && !stopped) {
        setState(
          () => streamNotice = 'Waiting for $operation… Keep the app open.',
        );
      }
    },
    onExpired: () => _fail(
      'Your computer did not reply to $operation within 12 seconds. '
      'Go back and start a fresh take. Check the PC terminal if it happens again.',
    ),
  );

  Future<void> _initialize() async {
    try {
      validateFaceChallenge(challenge);
      // A server enrollment/auth session exists only after the account consent gate.
      final cameras = await availableCameras();
      if (!mounted || stopped) return;
      if (cameras.isEmpty) {
        throw VaultException(
          'No camera found. Connect a camera or use your Android phone.',
        );
      }
      final selected = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      camera = controller;
      await controller.initialize();
      if (!mounted || stopped) {
        await _stopCamera();
        return;
      }
      if (!kIsWeb) {
        await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      }
      socket = await widget.api.stream(sid, secret);
      if (!mounted || stopped) {
        await socket?.sink.close();
        return;
      }
      commandDeadline.start();
      subscription = socket!.stream.listen(
        _message,
        onError: (Object e) => _fail(friendlyError(e)),
        onDone: () {
          if (!stopped) {
            final code = socket?.closeCode;
            _fail(
              code == 1008
                  ? 'This capture session expired or was reset on the PC. Go back and start a fresh take.'
                  : 'The camera stream closed${code == null ? '' : ' (code $code)'}. Go back and start a fresh take.',
            );
          }
        },
      );
      if (kIsWeb) {
        frameTimer = Timer.periodic(
          const Duration(milliseconds: 67),
          (_) => _webFrame(),
        );
      } else {
        await controller.startImageStream(_nativeFrame);
      }
      if (!mounted || stopped) return;
      setState(() {});
    } on CameraException catch (e) {
      _fail(
        e.code.contains('Access')
            ? 'Camera access is needed for this challenge. Enable it in your device settings, then return.'
            : 'Could not start the camera: ${e.description}',
      );
    } catch (e) {
      _fail(friendlyError(e));
    }
  }

  bool get canSend =>
      mounted &&
      ready &&
      !stopped &&
      !sending &&
      !awaiting &&
      !deciding &&
      DateTime.now().millisecondsSinceEpoch - lastSent >= 66;
  Future<void> _nativeFrame(CameraImage image) async {
    if (!canSend) return;
    sending = true;
    try {
      final jpeg = await compute(encodeFrame, {
        'width': image.width,
        'height': image.height,
        'planes': image.planes.map((p) => Uint8List.fromList(p.bytes)).toList(),
        'strides': image.planes.map((p) => p.bytesPerRow).toList(),
        'pixels': image.planes.map((p) => p.bytesPerPixel ?? 1).toList(),
        'rotation': defaultTargetPlatform == TargetPlatform.android
            ? camera!.description.sensorOrientation
            : 0,
      });
      _send(jpeg);
    } catch (_) {
      _fail(
        'This camera frame format is not supported. Try another camera device.',
      );
    } finally {
      sending = false;
    }
  }

  Future<void> _webFrame() async {
    if (!canSend || camera?.value.isInitialized != true) return;
    sending = true;
    try {
      final mirrored = previewMirrored;
      final file = await camera!.takePicture();
      _send(await encodeBrowserFrame(file.path, mirrored: mirrored));
    } catch (_) {
      _fail(
        'Browser camera capture failed. Check camera permission and use HTTPS or localhost.',
      );
    } finally {
      sending = false;
    }
  }

  bool get previewMirrored {
    final lens = camera?.description.lensDirection;
    return lens == CameraLensDirection.front ||
        (kIsWeb && lens == CameraLensDirection.external);
  }

  void _send(Uint8List jpeg) {
    if (!mounted || stopped || socket == null) return;
    lastSent = DateTime.now().millisecondsSinceEpoch;
    final bytes = framePacket(frameId++, lastSent, jpeg);
    awaiting = true;
    frameDeadline.start();
    socket!.sink.add(bytes);
  }

  void _message(dynamic raw) {
    if (!mounted || stopped) return;
    try {
      _handleMessage(raw);
    } catch (_) {
      _fail(
        'The PC sent an invalid tracking response. Update the server and start a fresh take.',
      );
    }
  }

  void _handleMessage(dynamic raw) {
    final message = jsonDecode(raw as String) as Map<String, dynamic>;
    switch (message['type']) {
      case 'ready':
        commandDeadline.cancel();
        setState(() => ready = true);
        break;
      case 'tracking':
        frameDeadline.cancel();
        streamNotice = null;
        if (transientTrackingError) error = null;
        transientTrackingError = false;
        awaiting = false;
        received++;
        roundTrip =
            (DateTime.now().millisecondsSinceEpoch -
                    (message['timestamp_ms'] as num))
                .toDouble();
        tracking = message;
        live =
            message['liveness_passed'] == true || challenge['liveness'] == null;
        setState(() {});
        break;
      case 'capturing':
        commandDeadline.cancel();
        streamNotice = null;
        capturing = true;
        deciding = false;
        captureWatch
          ..reset()
          ..start();
        captureTimer?.cancel();
        captureTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
          if (!mounted || !capturing) return;
          final duration = (challenge['duration_ms'] as num).toDouble();
          setState(
            () => progress = (captureWatch.elapsedMilliseconds / duration)
                .clamp(0, 1),
          );
          if (captureWatch.elapsedMilliseconds >= duration) {
            _finish();
          }
        });
        setState(() {});
        break;
      case 'captured':
        commandDeadline.cancel();
        streamNotice = null;
        capturing = false;
        deciding = false;
        completed = message['completed'];
        captureTimer?.cancel();
        if (message['ready_to_commit'] == true) {
          _decide();
        } else {
          setState(() {
            progress = 0;
          });
          HapticFeedback.lightImpact();
        }
        break;
      case 'quality_error':
        commandDeadline.cancel();
        streamNotice = null;
        transientTrackingError = false;
        captureTimer?.cancel();
        captureWatch.stop();
        setState(() {
          capturing = false;
          deciding = false;
          countdown = 0;
          error = message['message'];
          progress = 0;
        });
        break;
      case 'error':
        frameDeadline.cancel();
        commandDeadline.cancel();
        streamNotice = null;
        transientTrackingError =
            message['retryable'] == true ||
            message['message'] == 'Vision service unavailable';
        awaiting = false;
        setState(() {
          error = message['message'] == 'Vision service unavailable'
              ? 'Face tracking on the PC is temporarily unavailable. Retrying the next frame…'
              : message['message'];
          deciding = false;
        });
        break;
      case 'dropped':
        frameDeadline.cancel();
        awaiting = false;
        break;
    }
  }

  Future<void> _countdown() async {
    if (!ready || capturing || deciding || countdown > 0 || !live) return;
    setState(() {
      error = null;
      progress = 0;
    });
    for (var i = 3; i > 0; i--) {
      if (!mounted || stopped) return;
      setState(() => countdown = i);
      HapticFeedback.selectionClick();
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!mounted || stopped) return;
    setState(() {
      countdown = 0;
      deciding = true;
    });
    commandDeadline.start();
    socket!.sink.add(jsonEncode({'type': 'begin'}));
  }

  void _finish() {
    if (!capturing) return;
    captureTimer?.cancel();
    captureWatch.stop();
    capturing = false;
    deciding = true;
    commandDeadline.start();
    socket?.sink.add(jsonEncode({'type': 'finish'}));
    if (mounted) setState(() {});
  }

  Future<void> _decide() async {
    setState(() {
      deciding = true;
      error = null;
    });
    try {
      if (widget.enrollment) {
        await widget.api.request(
          'POST',
          '/api/v1/enroll/face/commit',
          data: {'session_id': sid},
        );
        stopped = true;
        await _stopCamera();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Face and expressions recorded. Your vault is ready.',
            ),
          ),
        );
        Navigator.of(context).pop(true);
      } else {
        final result = await widget.api.request(
          'POST',
          '/api/v1/auth/$sid/next',
          sessionToken: secret,
        );
        final score = (result['result']['score'] as num) * 100;
        lastScore =
            '${score.toStringAsFixed(1)}% · ${result['result']['engine']}';
        if (result['status'] == 'unlocked') {
          widget.api.accessToken = result['access_token'];
          stopped = true;
          await _stopCamera();
          if (mounted) Navigator.of(context).pop(true);
        } else if (result['status'] == 'failed') {
          stopped = true;
          await _stopCamera();
          if (mounted) {
            setState(() {
              error =
                  (result['locked_until'] as num) >
                      DateTime.now().millisecondsSinceEpoch / 1000
                  ? 'Three unsuccessful attempts. Your vault is locked for five minutes.'
                  : 'Your face or expression sequence did not match. Both are required. Go back and try again.';
              deciding = false;
            });
          }
        } else {
          _fail(
            'This server returned an unsupported workflow. Update the PC server to version 0.2.0 or later.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = friendlyError(e);
          deciding = false;
          // A quality rejection clears the capture on the PC. A transport or
          // scoring outage keeps it there so the user can retry that check.
          if (e is VaultException && e.statusCode == 422) {
            completed = 0;
            progress = 0;
          }
        });
      }
    }
  }

  void _fail(String message) {
    if (!mounted || stopped) return;
    stopped = true;
    _stopCamera();
    setState(() {
      error = message;
      ready = false;
      capturing = false;
      deciding = false;
    });
  }

  Future<void> _stopCamera() => cameraShutdown ??= _releaseCamera();

  Future<void> _releaseCamera() async {
    frameTimer?.cancel();
    captureTimer?.cancel();
    frameDeadline.cancel();
    commandDeadline.cancel();
    final controller = camera;
    camera = null;
    if (controller?.value.isStreamingImages == true) {
      try {
        await controller!.stopImageStream();
      } catch (_) {}
    }
    // A camera-plugin disposal error must not prevent socket cleanup or become
    // an unhandled asynchronous exception while leaving the capture screen.
    try {
      await controller?.dispose();
    } catch (_) {}
    // Start both operations: stream cancellation can wait for its transport.
    // It must not prevent us from initiating that transport's close.
    final closing = () async {
      try {
        await socket?.sink.close();
      } catch (_) {}
    }();
    try {
      await subscription?.cancel();
    } catch (_) {}
    await closing;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _fail('Capture paused for your privacy. Go back to start again.');
    }
  }

  @override
  void dispose() {
    stopped = true;
    WidgetsBinding.instance.removeObserver(this);
    _stopCamera();
    super.dispose();
  }

  String get instruction {
    if (!live) {
      return {
            'blink_twice': 'Blink twice, then open your eyes.',
            'turn_left': 'Face forward, then turn your head left.',
            'turn_right': 'Face forward, then turn your head right.',
          }[challenge['liveness']] ??
          'Follow the liveness challenge.';
    }
    if (capturing) return faceRecordingPrompt(captureWatch.elapsedMilliseconds);
    return 'Follow the prompts: relax, smile, relax, open your mouth, relax.';
  }

  @override
  Widget build(BuildContext context) {
    final landmarks = (tracking['landmarks'] as List? ?? []);
    final quality = tracking['quality'] == true;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 24, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Cancel capture',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Text('×', style: TextStyle(fontSize: 32)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Eyebrow(
                          widget.enrollment
                              ? 'Record your face'
                              : 'Check face and expressions',
                        ),
                      ),
                      if (demoMode) const Eyebrow('Live', color: lime),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'A familiar face.',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          instruction,
                          style: const TextStyle(
                            fontSize: 13,
                            color: muted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          child: AspectRatio(
                            aspectRatio: kIsWeb ? 4 / 3 : 3 / 4,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Container(color: surface),
                                if (camera?.value.isInitialized == true)
                                  CameraPreview(camera!),
                                CustomPaint(
                                  painter: TrackingPainter(
                                    points: landmarks,
                                    quality: quality,
                                    demo: demoMode,
                                    mirror: previewMirrored,
                                  ),
                                ),
                                Positioned(
                                  top: 16,
                                  left: 16,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ink.withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Eyebrow(
                                      capturing
                                          ? '● Recording'
                                          : !live
                                          ? 'Liveness check'
                                          : '● Live preview',
                                      color: capturing ? lime : paper,
                                    ),
                                  ),
                                ),
                                if (countdown > 0)
                                  Center(
                                    child: Text(
                                      '$countdown',
                                      style: const TextStyle(
                                        fontSize: 100,
                                        fontWeight: FontWeight.w500,
                                        color: lime,
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  bottom: 16,
                                  left: 16,
                                  right: 16,
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: ink.withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: quality ? lime : muted,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            streamNotice ??
                                                tracking['message'] ??
                                                'Waiting for camera tracking…',
                                            style: const TextStyle(
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                        if (tracking['gesture'] != null)
                                          Text(
                                            tracking['gesture'],
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: lime,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (capturing) ...[
                          Text(
                            faceRecordingPrompt(
                              captureWatch.elapsedMilliseconds,
                            ),
                            key: const ValueKey('face-recording-prompt'),
                            style: const TextStyle(
                              color: lime,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            color: lime,
                            backgroundColor: line,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Eyebrow(
                              widget.enrollment
                                  ? 'One face recording'
                                  : 'Both checks required',
                            ),
                            Eyebrow(
                              '${(challenge['duration_ms'] / 1000).toStringAsFixed(1)} seconds',
                            ),
                          ],
                        ),
                        if (demoMode)
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Text(
                              '${roundTrip.toStringAsFixed(0)} ms round trip  ·  ${(received / (fpsWatch.elapsedMilliseconds / 1000)).toStringAsFixed(1)} FPS\n${tracking['samples'] ?? 0} samples  ·  ${landmarks.length} landmarks${lastScore != null ? '\nPrevious score: $lastScore' : ''}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: lime,
                                height: 1.7,
                              ),
                            ),
                          ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Text(
                              error!,
                              style: const TextStyle(
                                color: Color(0xFFF7BA96),
                                fontSize: 13,
                              ),
                            ),
                          ),
                        const SizedBox(height: 24),
                        if (stopped)
                          VaultButton(
                            'Back to my vault',
                            onPressed: () => Navigator.of(context).pop(),
                          )
                        else
                          VaultButton(
                            deciding
                                ? 'Checking face and expressions…'
                                : capturing
                                ? 'Capturing…'
                                : countdown > 0
                                ? 'Get ready…'
                                : !live
                                ? 'Complete the liveness check'
                                : widget.enrollment
                                ? 'Record my face'
                                : 'Verify and open',
                            onPressed:
                                ready &&
                                    live &&
                                    !capturing &&
                                    completed == 0 &&
                                    countdown == 0 &&
                                    quality
                                ? _countdown
                                : null,
                            busy: deciding,
                          ),
                        if (error != null &&
                            !stopped &&
                            completed >=
                                (widget.enrollment
                                    ? challenge['repetitions']
                                    : 1))
                          TextButton(
                            onPressed: deciding ? null : _decide,
                            child: const Text('Retry scoring'),
                          ),
                        const SizedBox(height: 12),
                        const Center(
                          child: Text(
                            'Images disappear. Your encrypted face template remains.',
                            style: TextStyle(color: muted, fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TrackingPainter extends CustomPainter {
  final List points;
  final bool quality, demo, mirror;
  TrackingPainter({
    required this.points,
    required this.quality,
    required this.demo,
    required this.mirror,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = quality ? lime : muted
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.46),
        width: size.width * 0.67,
        height: size.height * 0.65,
      ),
      paint,
    );
    if (demo) {
      for (final p in points) {
        final point = Offset(
          (mirror ? 1 - (p[0] as num) : (p[0] as num)) * size.width,
          (p[1] as num) * size.height,
        );
        canvas.drawCircle(
          point,
          0.9,
          Paint()..color = lime.withValues(alpha: quality ? 0.8 : 0.3),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant TrackingPainter old) => true;
}
