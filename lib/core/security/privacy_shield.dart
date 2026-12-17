import 'package:material_ui/material_ui.dart';

import '../../widgets/brand_mark.dart';

/// Covers the app when it is inactive, so the OS app-switcher snapshot does not
/// show account data. This is especially important on iOS, where screenshots
/// cannot be blocked globally.
class PrivacyShield extends StatefulWidget {
  const PrivacyShield({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<PrivacyShield> createState() => _PrivacyShieldState();
}

class _PrivacyShieldState extends State<PrivacyShield>
    with WidgetsBindingObserver {
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final shouldHide = widget.enabled && state != AppLifecycleState.resumed;
    if (shouldHide != _hidden && mounted) {
      setState(() => _hidden = shouldHide);
    }
  }

  @override
  void didUpdateWidget(covariant PrivacyShield oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _hidden) {
      _hidden = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (widget.enabled && _hidden)
          ColoredBox(
            color: scheme.surface,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(size: 56),
                  const SizedBox(height: 16),
                  Text(
                    'Ispilo',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: scheme.onSurface),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Your account is hidden',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
