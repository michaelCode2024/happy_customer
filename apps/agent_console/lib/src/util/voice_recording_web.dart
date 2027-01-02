import 'dart:async';
import 'dart:js_interop';

import 'package:tongyu_agent_console/src/util/voice_recording.dart';
import 'package:web/web.dart' as web;

@JS('navigator.mediaDevices')
external web.MediaDevices? get _mediaDevices;

@JS('MediaRecorder')
external JSAny? get _browserMediaRecorder;

class VoiceRecorder {
  web.MediaStream? _stream;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = [];
  DateTime? _started;
  int _generation = 0;
  Future<void> start() async {
    final generation = ++_generation;
    final media = _mediaDevices;
    if (media == null || _browserMediaRecorder == null) {
      throw StateError('此浏览器不支持录音，请使用Chrome或Edge，并通过HTTPS或localhost访问');
    }
    var expired = false;
    final pending =
        media.getUserMedia(web.MediaStreamConstraints(audio: true.toJS)).toDart;
    pending.then((stream) {
      if (expired || generation != _generation) {
        for (final track in stream.getTracks().toDart) {
          track.stop();
        }
      }
    }, onError: (Object _) {});
    try {
      final stream =
          await pending.timeout(const Duration(seconds: 20), onTimeout: () {
        expired = true;
        throw StateError('麦克风授权超时，请允许站点使用麦克风后重试');
      });
      if (generation != _generation) throw StateError('录音已取消');
      _stream = stream;
      final mime = [
        'audio/webm;codecs=opus',
        'audio/mp4',
        'audio/ogg;codecs=opus'
      ].firstWhere((type) => web.MediaRecorder.isTypeSupported(type),
          orElse: () => '');
      final recorder = mime.isEmpty
          ? web.MediaRecorder(stream)
          : web.MediaRecorder(stream, web.MediaRecorderOptions(mimeType: mime));
      _recorder = recorder;
      _chunks.clear();
      recorder.addEventListener(
          'dataavailable',
          ((web.Event event) {
            final blob = (event as web.BlobEvent).data;
            if (blob.size > 0 && generation == _generation) {
              _chunks.add(blob);
            }
          }).toJS);
      recorder.start(250);
      _started = DateTime.now();
    } catch (e) {
      if (generation == _generation) cancel();
      if (e is StateError) rethrow;
      throw StateError('无法录音：请检查麦克风连接，并允许浏览器使用麦克风');
    }
  }

  Future<RecordedVoice> stop() async {
    final recorder = _recorder;
    if (recorder == null) throw StateError('没有正在录制的语音');
    final stopped = Completer<void>();
    recorder.addEventListener(
        'stop',
        ((web.Event _) {
          if (!stopped.isCompleted) stopped.complete();
        }).toJS);
    recorder.addEventListener(
        'error',
        ((web.Event _) {
          if (!stopped.isCompleted) {
            stopped.completeError(StateError('录音设备发生错误'));
          }
        }).toJS);
    final duration = DateTime.now().difference(_started!);
    try {
      recorder.stop();
      await stopped.future.timeout(const Duration(seconds: 5));
      final mime = recorder.mimeType.isEmpty ? 'audio/webm' : recorder.mimeType;
      final blob = web.Blob(_chunks.toJS, web.BlobPropertyBag(type: mime));
      if (duration.inMilliseconds < 500 || blob.size == 0) {
        throw StateError('录音时间太短，请重试');
      }
      final buffer =
          await blob.arrayBuffer().toDart.timeout(const Duration(seconds: 5));
      return RecordedVoice(buffer.toDart.asUint8List(), mime, duration);
    } finally {
      cancel();
    }
  }

  void cancel() {
    _generation++;
    final recorder = _recorder;
    if (recorder != null && recorder.state != 'inactive') recorder.stop();
    for (final track
        in _stream?.getTracks().toDart ?? <web.MediaStreamTrack>[]) {
      track.stop();
    }
    _stream = null;
    _recorder = null;
    _started = null;
    _chunks.clear();
  }
}
