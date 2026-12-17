import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/api_config.dart';
import '../theme/app_tokens.dart';

/// Formats the shareable universal/deep link URL for a job.
String formatJobShareUrl(String jobId) {
  final cleanId = jobId.trim().replaceAll('#', '');
  return '${ApiConfig.publicBaseUrl}/jobs/$cleanId';
}

/// Shares or copies a direct job link to clipboard.
void shareJobLink(BuildContext context, String jobId, {String? serviceType}) {
  final scheme = Theme.of(context).colorScheme;
  final url = formatJobShareUrl(jobId);
  final textToShare = serviceType != null && serviceType.isNotEmpty
      ? 'Check out this job on Ispilo: $serviceType (Job ID: #$jobId)\n$url'
      : 'Check out this job on Ispilo (Job ID: #$jobId):\n$url';

  Clipboard.setData(ClipboardData(text: textToShare));
  HapticFeedback.lightImpact();

  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(Icons.share_rounded, color: scheme.onInverseSurface, size: 18),
          const SizedBox(width: AppSpacing.sm),
          const Expanded(
            child: Text(
              'Job link copied! Ready to share via WhatsApp or SMS.',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ),
  );
}

/// A compact, tappable badge displaying `Job ID: #123` with a copy icon.
/// Tapping copies the ID to the clipboard and shows feedback.
class CopyableJobIdBadge extends StatelessWidget {
  const CopyableJobIdBadge({
    super.key,
    required this.jobId,
    this.fontSize = 11,
    this.compact = false,
    this.showPrefix = true,
  });

  final String jobId;
  final double fontSize;
  final bool compact;
  final bool showPrefix;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cleanId = jobId.trim().replaceAll('#', '');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Clipboard.setData(ClipboardData(text: cleanId));
          HapticFeedback.selectionClick();
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  Icon(
                    Icons.copy_rounded,
                    color: scheme.onInverseSurface,
                    size: 16,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text('Job ID #$cleanId copied to clipboard'),
                ],
              ),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
        },
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 8,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                showPrefix ? 'Job ID: #$cleanId' : '#$cleanId',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: fontSize,
                  fontWeight: FontWeight.bold,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.copy_rounded,
                size: fontSize + 1,
                color: scheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
