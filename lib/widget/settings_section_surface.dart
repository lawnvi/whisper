import 'package:flutter/material.dart';
import 'package:whisper/theme/whisper_ui.dart';
import 'package:whisper/widget/glass_dialog.dart';

/// A group of rows on a settings page that is not redesigned yet: the phone's
/// window flow service.
class SettingsSectionSurface extends StatelessWidget {
  const SettingsSectionSurface({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return WhisperGlassSurface(
      borderRadius: BorderRadius.circular(WhisperRadius.m),
      showTopHighlight: false,
      showShadow: false,
      neutral: true,
      // These cards cover a solid page, so backdrop sampling adds no detail
      // and repaints every visible group throughout the iOS slide transition.
      blurBackground: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
