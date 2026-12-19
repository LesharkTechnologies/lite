import 'package:material_ui/material_ui.dart';

/// Centers Mall content cleanly on wide/desktop screens while letting small
/// phones and tablets use the full available viewport width.
class MallResponsiveFrame extends StatelessWidget {
  const MallResponsiveFrame({
    super.key,
    required this.child,
    this.maxWidth = 1240,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
