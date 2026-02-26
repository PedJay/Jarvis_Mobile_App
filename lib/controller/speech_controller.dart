// ignore_for_file: prefer_final_fields, prefer_const_constructors, avoid_print, duplicate_ignore

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

class SpeechController extends ChangeNotifier {
  SpeechToText _speechToText = SpeechToText();
  bool _speechEnabled = false;
  String _lastWords = '';

  // Getter Methods

  bool get speechEnabled => _speechEnabled;
  String get lastWords => _lastWords;
  bool get isListening => _speechToText.isListening;

  SpeechController() {
    _initSpeech();
  }

  Future _initSpeech() async {
    try {
      _speechEnabled = await _speechToText.initialize(
        onStatus: (status) {
          print("Speech status: $status");
          if (status == 'done' || status == 'notListening') {
            stopListening();
            notifyListeners();
          }
        },
      );
    } catch (e) {
      // ignore: avoid_print
      print("Error in intialization $e");
    }

    notifyListeners();
  }

  // Start Method
  Future<void> startListening() async {
    _lastWords = "";
    await _speechToText.listen(
      onResult: (result) {
        _lastWords = result.recognizedWords;
        notifyListeners();

        if (result.finalResult) {
          handleCommand(_lastWords);
          notifyListeners();
        }
      },
    );
    // Wait a moment for isListening to become true
    await Future.delayed(Duration(milliseconds: 100));
    notifyListeners();
  }

  // Speak a message using TTS
  final FlutterTts _tts = FlutterTts();

  Future<void> _speak(String text) async {
    try {
      await _tts.setSpeechRate(0.45);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.speak(text);
    } catch (e) {
      print('TTS error: $e');
    }
  }

  // High-level command handler
  Future<void> handleCommand(String command) async {
    if (command.trim().isEmpty) return;
    final text = command.toLowerCase();
    print('Handling command: $text');

    try {
      if (text.contains('search') && text.contains('google')) {
        // generic google search: "search google for flutter widgets"
        final q = _extractQuery(text, ['search', 'for', 'google']);
        final query = q.isNotEmpty ? q : text.replaceAll('search', '').trim();
        await _speak('Searching Google for $query');
        await _launchUrl(
            'https://www.google.com/search?q=${Uri.encodeComponent(query)}');
        return;
      }

      if (text.contains('search for') ||
          (text.contains('search') && !text.contains('google'))) {
        final q = _extractQuery(text, ['search for', 'search']);
        await _speak('Searching Google for $q');
        await _launchUrl(
            'https://www.google.com/search?q=${Uri.encodeComponent(q)}');
        return;
      }

      if ((text.contains('play') && text.contains('youtube')) ||
          text.contains('play video')) {
        final q = _extractQuery(
            text, ['play', 'on youtube', 'youtube', 'play video']);
        final query = q.isNotEmpty ? q : text.replaceAll('play', '').trim();
        await _speak('Playing $query on YouTube');
        await _launchUrl(
            'https://www.youtube.com/results?search_query=${Uri.encodeComponent(query)}');
        return;
      }

      if (text.contains('spotify') ||
          (text.contains('play') && text.contains('song'))) {
        final q =
            _extractQuery(text, ['play', 'on spotify', 'spotify', 'play song']);
        final query = q.isNotEmpty ? q : text.replaceAll('play', '').trim();
        await _speak('Playing $query on Spotify');
        await _launchUrl(
            'https://open.spotify.com/search/${Uri.encodeComponent(query)}');
        return;
      }

      if (text.contains('call')) {
        // try WhatsApp call or normal call
        final number = _extractPhoneNumber(text);
        if (text.contains('whatsapp')) {
          if (number.isEmpty) {
            await _speak('Please tell me the phone number to call on WhatsApp');
            return;
          }
          await _speak('Calling $number on WhatsApp');
          // open wa.me to start chat; direct call may not be supported via URL on all platforms
          await _launchUrl('https://wa.me/$number');
          return;
        } else {
          if (number.isEmpty) {
            await _speak('Please tell me the phone number to call');
            return;
          }
          await _speak('Calling $number');
          await _launchUrl('tel:$number');
          return;
        }
      }

      if (text.contains('send') && text.contains('whatsapp')) {
        final number = _extractPhoneNumber(text);
        final body =
            _extractQuery(text, ['send', 'whatsapp', 'message', 'text']);
        if (number.isEmpty) {
          await _speak(
              'Please tell me the phone number to message on WhatsApp');
          return;
        }
        final encoded = Uri.encodeComponent(body.isEmpty ? 'Hello' : body);
        await _speak('Sending message on WhatsApp to $number');
        await _launchUrl('https://wa.me/$number?text=$encoded');
        return;
      }

      if (text.contains('send') &&
          (text.contains('sms') ||
              text.contains('text message') ||
              text.contains('message'))) {
        final number = _extractPhoneNumber(text);
        final body = _extractQuery(text, ['send', 'sms', 'text', 'message']);
        if (number.isEmpty) {
          await _speak('Please tell me the phone number to send an SMS');
          return;
        }
        final encoded = Uri.encodeComponent(body.isEmpty ? 'Hello' : body);
        await _speak('Sending SMS to $number');
        await _launchUrl('sms:$number?body=$encoded');
        return;
      }

      if (text.contains('video call')) {
        final number = _extractPhoneNumber(text);
        if (number.isNotEmpty) {
          await _speak(
              'Starting a video call with $number using WhatsApp chat');
          await _launchUrl('https://wa.me/$number');
          return;
        }
        // fallback: open Google Meet
        await _speak('Opening Google Meet for a video call');
        await _launchUrl('https://meet.google.com/');
        return;
      }

      if (text.contains('where') ||
          text.contains('location') ||
          text.contains('current location') ||
          text.contains('where am i')) {
        await _speak('Getting your current location');
        final pos = await _getCurrentLocation();
        if (pos != null) {
          final lat = pos.latitude;
          final lon = pos.longitude;
          await _speak(
              'You are at latitude ${lat.toStringAsFixed(4)} and longitude ${lon.toStringAsFixed(4)}');
          await _launchUrl(
              'https://www.google.com/maps/search/?api=1&query=$lat,$lon');
        } else {
          await _speak('Unable to get your location');
        }
        return;
      }

      // fallback: open a google search
      await _speak('I am not sure. Searching the web for ${command.trim()}');
      await _launchUrl(
          'https://www.google.com/search?q=${Uri.encodeComponent(command)}');
    } catch (e) {
      print('Error handling command: $e');
      await _speak('Sorry, I encountered an error performing that action');
    }
  }

  String _extractQuery(String text, List<String> removeTokens) {
    var q = text;
    for (final t in removeTokens) {
      q = q.replaceAll(t, '');
    }
    return q.trim();
  }

  String _extractPhoneNumber(String text) {
    final reg = RegExp(r"\+?\d[\d\s\-]{5,}\d");
    final m = reg.firstMatch(text);
    if (m == null) return '';
    final digits = m.group(0) ?? '';
    final sanitized = digits.replaceAll(RegExp(r'[^0-9+]'), '');
    // whatsapp wa.me expects numbers in international format without +
    return sanitized.startsWith('+') ? sanitized.substring(1) : sanitized;
  }

  Future<void> _launchUrl(String urlString) async {
    try {
      final uri = Uri.parse(urlString);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        print('Could not launch $urlString');
      }
    } catch (e) {
      print('launch error: $e');
    }
  }

  Future<Position?> _getCurrentLocation() async {
    try {
      final status = await Permission.location.request();
      if (!status.isGranted) return null;
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      return pos;
    } catch (e) {
      print('Location error: $e');
      return null;
    }
  }

  // Stop Method
  void stopListening() async {
    await _speechToText.stop();
    notifyListeners();
  }
}
