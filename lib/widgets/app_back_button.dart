import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Back remains useful when a page was opened directly from a deep link.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.fallback = '/'});
  final String fallback;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Back',
    icon: const Icon(Icons.arrow_back_rounded),
    onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
  );
}
