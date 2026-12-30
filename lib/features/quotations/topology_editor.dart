import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../theme/app_tokens.dart';
import 'data/quotation_repository.dart';

class QuotationTopologyEditor extends StatefulWidget {
  const QuotationTopologyEditor({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final QuotationTopology value;
  final ValueChanged<QuotationTopology> onChanged;
  final bool enabled;

  @override
  State<QuotationTopologyEditor> createState() =>
      _QuotationTopologyEditorState();
}

class _QuotationTopologyEditorState extends State<QuotationTopologyEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.value.title.isEmpty
        ? 'Proposed Network Layout'
        : widget.value.title,
  );
  late final List<QuotationTopologyNode> _nodes = [...widget.value.nodes];
  late final List<QuotationTopologyLink> _links = [...widget.value.links];
  final ValueNotifier<int> _dragTick = ValueNotifier<int>(0);
  String? _linkFrom;
  String _linkType = 'wireless';

  static const _deviceTypes = <String, (String, IconData)>{
    'internet': ('Internet', Icons.cloud_outlined),
    'router': ('Router', Icons.router_outlined),
    'switch': ('Network switch', Icons.hub_outlined),
    'access_point': ('Access point', Icons.wifi_rounded),
    'radio': ('Wireless radio', Icons.settings_input_antenna_rounded),
    'server': ('Server', Icons.dns_outlined),
    'building': ('Building', Icons.apartment_rounded),
    'client': ('Client / users', Icons.people_outline_rounded),
    'other': ('Other device', Icons.devices_other_outlined),
  };

  @override
  void dispose() {
    _dragTick.dispose();
    _title.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(
      QuotationTopology(
        title: _title.text.trim(),
        nodes: List.unmodifiable(_nodes),
        links: List.unmodifiable(_links),
      ),
    );
  }

  Future<void> _addDevice() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Text(
                'Add a network object',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final entry in _deviceTypes.entries)
              ListTile(
                leading: Icon(entry.value.$2),
                title: Text(entry.value.$1),
                onTap: () => Navigator.pop(context, entry.key),
              ),
          ],
        ),
      ),
    );
    if (type == null || !mounted) return;
    final label = await _askLabel(_deviceTypes[type]!.$1);
    if (label == null || label.trim().isEmpty || !mounted) return;
    final offset = (_nodes.length % 5) * 0.08;
    setState(() {
      _nodes.add(
        QuotationTopologyNode(
          id: const Uuid().v4(),
          type: type,
          label: label.trim(),
          x: (0.12 + offset).clamp(0.0, 0.82),
          y: (0.12 + offset).clamp(0.0, 0.82),
        ),
      );
    });
    _emit();
  }

  Future<String?> _askLabel(String initial) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Object name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Name shown in the PDF'),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _rename(QuotationTopologyNode node) async {
    final label = await _askLabel(node.label);
    if (label == null || label.trim().isEmpty || !mounted) return;
    final index = _nodes.indexWhere((item) => item.id == node.id);
    if (index < 0) return;
    setState(() => _nodes[index] = node.copyWith(label: label.trim()));
    _emit();
  }

  void _remove(String id) {
    setState(() {
      _nodes.removeWhere((node) => node.id == id);
      _links.removeWhere((link) => link.from == id || link.to == id);
      if (_linkFrom == id) _linkFrom = null;
    });
    _emit();
  }

  void _handleNodeTap(QuotationTopologyNode node) {
    if (!widget.enabled || _linkFrom == null) return;
    if (_linkFrom == node.id) {
      setState(() => _linkFrom = null);
      return;
    }
    final duplicate = _links.any(
      (link) =>
          (link.from == _linkFrom && link.to == node.id ||
              link.from == node.id && link.to == _linkFrom) &&
          link.type == _linkType,
    );
    if (!duplicate) {
      _links.add(
        QuotationTopologyLink(from: _linkFrom!, to: node.id, type: _linkType),
      );
    }
    setState(() => _linkFrom = null);
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _title,
            enabled: widget.enabled,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Diagram title',
              prefixIcon: Icon(Icons.account_tree_outlined),
            ),
            onChanged: (_) => _emit(),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: widget.enabled ? _addDevice : null,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add object'),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'wireless',
                    label: Text('Wireless'),
                    icon: Icon(Icons.wifi_rounded),
                  ),
                  ButtonSegment(
                    value: 'ethernet',
                    label: Text('Ethernet'),
                    icon: Icon(Icons.cable_rounded),
                  ),
                ],
                selected: {_linkType},
                onSelectionChanged: widget.enabled
                    ? (value) => setState(() => _linkType = value.first)
                    : null,
              ),
              OutlinedButton.icon(
                onPressed: !widget.enabled || _nodes.length < 2
                    ? null
                    : () => setState(() {
                        _linkFrom = _linkFrom == null ? _nodes.first.id : null;
                      }),
                icon: const Icon(Icons.link_rounded),
                label: Text(_linkFrom == null ? 'Link objects' : 'Cancel link'),
              ),
              if (_links.isNotEmpty)
                TextButton.icon(
                  onPressed: widget.enabled
                      ? () {
                          setState(() {
                            _links.clear();
                            _linkFrom = null;
                          });
                          _emit();
                        }
                      : null,
                  icon: const Icon(Icons.link_off_rounded),
                  label: const Text('Clear links'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _linkFrom == null
                ? 'Add objects, then drag them into position. Use Link objects and tap the first and second objects.'
                : 'Tap the first object, then tap the object it connects to.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: _linkFrom == null
                  ? scheme.onSurfaceVariant
                  : scheme.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              const height = 420.0;
              const nodeWidth = 104.0;
              const nodeHeight = 62.0;
              final usableWidth = (constraints.maxWidth - nodeWidth).clamp(
                1.0,
                double.infinity,
              );
              const usableHeight = height - nodeHeight;
              return Container(
                height: height,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: RepaintBoundary(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TopologyLinksPainter(
                            nodes: _nodes,
                            links: _links,
                            nodeSize: const Size(nodeWidth, nodeHeight),
                            wirelessColor: scheme.primary,
                            ethernetColor: scheme.secondary,
                            repaint: _dragTick,
                          ),
                        ),
                      ),
                      for (final node in _nodes)
                        ValueListenableBuilder<int>(
                          valueListenable: _dragTick,
                          builder: (context, _, child) {
                            final idx = _nodes.indexWhere(
                              (item) => item.id == node.id,
                            );
                            final current = idx >= 0 ? _nodes[idx] : node;
                            return Positioned(
                              left: current.x * usableWidth,
                              top: current.y * usableHeight,
                              width: nodeWidth,
                              height: nodeHeight,
                              child: child!,
                            );
                          },
                          child: RepaintBoundary(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              dragStartBehavior: DragStartBehavior.down,
                              onPanUpdate: !widget.enabled
                                  ? null
                                  : (details) {
                                      final index = _nodes.indexWhere(
                                        (item) => item.id == node.id,
                                      );
                                      if (index < 0) return;
                                      final current = _nodes[index];
                                      _nodes[index] = current.copyWith(
                                        x:
                                            (current.x +
                                                    details.delta.dx /
                                                        usableWidth)
                                                .clamp(0.0, 1.0),
                                        y:
                                            (current.y +
                                                    details.delta.dy /
                                                        usableHeight)
                                                .clamp(0.0, 1.0),
                                      );
                                      _dragTick.value++;
                                    },
                              onPanEnd: !widget.enabled ? null : (_) => _emit(),
                              onPanCancel: !widget.enabled ? null : _emit,
                              onTap: () {
                                if (_linkFrom == null) {
                                  setState(() => _linkFrom = node.id);
                                } else {
                                  _handleNodeTap(node);
                                }
                              },
                              onDoubleTap: widget.enabled
                                  ? () => _rename(node)
                                  : null,
                              child: _TopologyNodeCard(
                                node: node,
                                icon:
                                    _deviceTypes[node.type]?.$2 ??
                                    Icons.devices_other_outlined,
                                selected: _linkFrom == node.id,
                                enabled: widget.enabled,
                                onRename: () => _rename(node),
                                onRemove: () => _remove(node.id),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TopologyNodeCard extends StatelessWidget {
  const _TopologyNodeCard({
    required this.node,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onRename,
    required this.onRemove,
  });

  final QuotationTopologyNode node;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onRename;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surface,
      elevation: selected ? 3 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 7),
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              node.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (enabled)
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              iconSize: 16,
              onSelected: (value) {
                if (value == 'rename') onRename();
                if (value == 'remove') onRemove();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'remove', child: Text('Remove')),
              ],
            ),
        ],
      ),
    );
  }
}

class _TopologyLinksPainter extends CustomPainter {
  const _TopologyLinksPainter({
    required this.nodes,
    required this.links,
    required this.nodeSize,
    required this.wirelessColor,
    required this.ethernetColor,
    super.repaint,
  });

  final List<QuotationTopologyNode> nodes;
  final List<QuotationTopologyLink> links;
  final Size nodeSize;
  final Color wirelessColor;
  final Color ethernetColor;

  @override
  void paint(Canvas canvas, Size size) {
    final usableWidth = size.width - nodeSize.width;
    final usableHeight = size.height - nodeSize.height;
    final centers = <String, Offset>{
      for (final node in nodes)
        node.id: Offset(
          node.x * usableWidth + nodeSize.width / 2,
          node.y * usableHeight + nodeSize.height / 2,
        ),
    };
    for (final link in links) {
      final from = centers[link.from];
      final to = centers[link.to];
      if (from == null || to == null) continue;
      final paint = Paint()
        ..color = link.type == 'ethernet' ? ethernetColor : wirelessColor
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      if (link.type == 'ethernet') {
        canvas.drawLine(from, to, paint);
      } else {
        _drawDashedLine(canvas, from, to, paint);
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Offset from, Offset to, Paint paint) {
    final vector = to - from;
    final distance = vector.distance;
    if (distance <= 0) return;
    final direction = vector / distance;
    var travelled = 0.0;
    while (travelled < distance) {
      final start = from + direction * travelled;
      final end = from + direction * (travelled + 7).clamp(0, distance);
      canvas.drawLine(start, end, paint);
      travelled += 12;
    }
  }

  @override
  bool shouldRepaint(covariant _TopologyLinksPainter oldDelegate) =>
      oldDelegate.nodes != nodes || oldDelegate.links != links;
}
