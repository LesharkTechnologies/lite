import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/location/live_location_service.dart';
import '../../../theme/app_tokens.dart';
import '../../media/media_repository.dart';
import '../../profile/providers.dart';
import '../data/mall_models.dart';
import '../providers.dart';
import 'mall_story_rings_rail.dart';

/// Bottom sheet allowing registered sellers to edit their shop details,
/// upload a new shop logo (`MediaKind.mallLogo` via Cloudflare v4), and update
/// their physical address & GPS map coordinates.
class MallEditShopSheet extends ConsumerStatefulWidget {
  const MallEditShopSheet({super.key, required this.shop});

  final MallShopSummary shop;

  static Future<MallShopSummary?> show(
    BuildContext context,
    MallShopSummary shop,
  ) {
    return showModalBottomSheet<MallShopSummary>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => MallEditShopSheet(shop: shop),
    );
  }

  @override
  ConsumerState<MallEditShopSheet> createState() => _MallEditShopSheetState();
}

class _MallEditShopSheetState extends ConsumerState<MallEditShopSheet> {
  late final _nameCtrl = TextEditingController(text: widget.shop.name);
  late final _descCtrl = TextEditingController(text: widget.shop.description);
  late final _phoneCtrl = TextEditingController(text: widget.shop.publicPhone);
  late final _addressCtrl = TextEditingController(text: widget.shop.addressText);
  double? _lat;
  double? _lng;
  XFile? _newLogoFile;
  Uint8List? _newLogoBytes;
  bool _locating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _lat = widget.shop.latitude;
    _lng = widget.shop.longitude;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (file != null && mounted) {
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _newLogoFile = file;
        _newLogoBytes = bytes;
      });
    }
  }

  Future<void> _pinGps() async {
    setState(() => _locating = true);
    try {
      final fix = await LiveLocationService.captureCurrentLocation();
      if (!mounted) return;
      setState(() {
        _lat = fix.latitude;
        _lng = fix.longitude;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'GPS updated (${fix.latitude.toStringAsFixed(5)}, ${fix.longitude.toStringAsFixed(5)})',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read GPS: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shop name must be at least 2 characters.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      String? logoUrl;
      if (_newLogoFile != null) {
        logoUrl = await ref
            .read(mediaRepositoryProvider)
            .upload(_newLogoFile!, MediaKind.mallLogo);
      }
      final ownerAvatar =
          ref.read(currentProfileProvider).asData?.value.avatarUrl.trim() ??
          widget.shop.ownerAvatarUrl;
      final updated = await ref.read(mallRepositoryProvider).updateShop(
            shopId: widget.shop.id,
            name: name,
            description: _descCtrl.text.trim(),
            publicPhone: _phoneCtrl.text.trim(),
            addressText: _addressCtrl.text.trim(),
            latitude: _lat,
            longitude: _lng,
            logoUrl: logoUrl,
            ownerAvatarUrl: ownerAvatar,
          );
      ref.invalidate(mallMyShopsProvider);
      ref.invalidate(mallDiscoveryProvider);
      if (widget.shop.slug.isNotEmpty) {
        ref.invalidate(mallShopStorefrontProvider(widget.shop.slug));
      }
      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update shop: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: _saving ? null : _pickLogo,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _newLogoBytes != null
                          ? CircleAvatar(
                              radius: 26,
                              backgroundImage: MemoryImage(_newLogoBytes!),
                            )
                          : MallShopProfileAvatar(
                              shopName: _nameCtrl.text.isNotEmpty
                                  ? _nameCtrl.text
                                  : widget.shop.name,
                              shopAvatarUrl: widget.shop.logoUrl,
                              ownerAvatarUrl: widget.shop.ownerAvatarUrl,
                              radius: 26,
                            ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          child: Icon(
                            Icons.camera_alt_rounded,
                            size: 12,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Edit Shop Profile & Picture',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      Text(
                        'Update shop profile picture, details, address & map pin',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickLogo,
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: Text(
                _newLogoFile == null
                    ? 'Change Shop Profile Picture / Logo'
                    : 'Selected picture: ${_newLogoFile!.name}',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Shop Name *'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Shop Description'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Public Phone'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _addressCtrl,
              decoration: const InputDecoration(
                labelText: 'Physical Address / Building',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: _locating || _saving ? null : _pinGps,
              icon: const Icon(Icons.my_location, size: 18),
              label: Text(
                _locating
                    ? 'Pinning GPS…'
                    : (_lat != null && _lng != null
                          ? 'Pinned (${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)})'
                          : 'Pin Shop GPS Location'),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }
}
