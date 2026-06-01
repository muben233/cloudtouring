import 'dart:io';
import 'package:record/record.dart';

class SpeechService {
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;

  bool get isRecording => _recording;

  Future<bool> init() async {
    final hasPermission = await _recorder.hasPermission();
    return hasPermission;
  }

  Future<void> startRecording() async {
    if (_recording) return;

    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      throw Exception("没有麦克风权限，请在 Windows 隐私设置中允许应用访问麦克风");
    }

    const config = RecordConfig(
      encoder: AudioEncoder.wav,
      numChannels: 1,
      sampleRate: 16000,
      bitRate: 256000,
    );

    final dir = Directory.systemTemp;
    final path = '${dir.path}/speech_${DateTime.now().millisecondsSinceEpoch}.wav';
    await _recorder.start(config, path: path);
    _recording = true;

  }

  Future<String?> stopRecording() async {
    if (!_recording) return null;
    final path = await _recorder.stop();
    _recording = false;

    return path;
  }

  Future<void> dispose() async {
    if (_recording) {
      await _recorder.stop();
      _recording = false;
    }
    _recorder.dispose();
  }
}
