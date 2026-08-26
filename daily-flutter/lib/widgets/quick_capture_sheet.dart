import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_store.dart';
import '../theme/app_theme.dart';

/// Schnellerfassung über den Mikrofon-Button.
/// Skelett-Stand: Text-Eingabe. Voice-to-Text folgt später separat für
/// Android/iOS (auf Linux Desktop gibt es keine verlässliche STT-Lösung).
Future<void> showQuickCaptureSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bgElev,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _QuickCaptureContent(),
  );
}

class _QuickCaptureContent extends StatefulWidget {
  const _QuickCaptureContent();

  @override
  State<_QuickCaptureContent> createState() => _QuickCaptureContentState();
}

class _QuickCaptureContentState extends State<_QuickCaptureContent> {
  final _controller = TextEditingController();
  CaptureType _type = CaptureType.note;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    context.read<AppStore>().quickAdd(_controller.text, _type);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Schnellerfassung', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 3,
            minLines: 1,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Was hast du auf dem Herzen?',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<CaptureType>(
            segments: CaptureType.values
                .map((t) => ButtonSegment(value: t, label: Text(t.label)))
                .toList(),
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _controller.text.trim().isEmpty ? null : _save,
              child: const Text('Sichern'),
            ),
          ),
        ],
      ),
    );
  }
}
