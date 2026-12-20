import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const Color _voicePurple = Color(0xFF9B5CFF);

class VoiceMessageContent extends StatefulWidget {
  const VoiceMessageContent({super.key, required this.path});
  final String path;

  @override
  State<VoiceMessageContent> createState() => _VoiceMessageContentState();
}

class _VoiceMessageContentState extends State<VoiceMessageContent> {
  final AudioPlayer _player = AudioPlayer();
  late Future<String> _url;

  @override
  void initState() {
    super.initState();
    _url = Supabase.instance.client.storage
        .from('direct-chat-images')
        .createSignedUrl(widget.path, 60 * 60);
  }

  @override
  void didUpdateWidget(covariant VoiceMessageContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      // Flutter may reuse this State for the next voice message in a list.
      // Refresh the signed URL so the new bubble never plays the previous file.
      unawaited(_player.stop());
      _url = Supabase.instance.client.storage
          .from('direct-chat-images')
          .createSignedUrl(widget.path, 60 * 60);
    }
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _url,
      builder: (context, urlSnapshot) {
        if (urlSnapshot.hasError) {
          return const Text('Голосовое сообщение недоступно',
              style: TextStyle(color: Colors.white70));
        }
        if (!urlSnapshot.hasData) {
          return const SizedBox(
            width: 190,
            height: 42,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        return StreamBuilder<PlayerState>(
          stream: _player.onPlayerStateChanged,
          initialData: _player.state,
          builder: (context, playerSnapshot) {
            final playing = playerSnapshot.data == PlayerState.playing;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    if (playing) {
                      await _player.pause();
                    } else if (playerSnapshot.data == PlayerState.paused) {
                      // Resume the current track from its paused position.
                      await _player.resume();
                    } else {
                      // Start from the beginning only for a stopped/completed track.
                      await _player.play(UrlSource(urlSnapshot.data!));
                    }
                  },
                  icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: _voicePurple, size: 30),
                ),
                const SizedBox(width: 4),
                const Text('Голосовое сообщение',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ],
            );
          },
        );
      },
    );
  }
}
