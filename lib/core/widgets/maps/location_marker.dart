import 'package:material_ui/material_ui.dart';

class LocationMarker extends StatelessWidget {
  const LocationMarker({
    super.key,
    required this.color,
    this.icon = Icons.location_on_rounded,
    this.size = 42,
  });

  final Color color;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Saved location marker',
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: size * .58),
    ),
  );
}
