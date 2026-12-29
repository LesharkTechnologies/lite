import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/location/live_location_service.dart';
import '../../core/security/input_validators.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../media/media_repository.dart';
import '../profile/data/profile_repository.dart';
import '../profile/providers.dart';
import 'data/mall_models.dart';
import 'mall_seller_ops_screen.dart';
import 'mall_shop_storefront_screen.dart';
import 'providers.dart';
import 'widgets/mall_edit_shop_sheet.dart';
import 'widgets/mall_responsive_frame.dart';
import 'widgets/mall_story_rings_rail.dart';

/// Seller Studio:
/// - **My Shop & Renewal**: manage your stall, inspect shop licence status,
///   renew/activate your shop licence to display products, and post products
///   (up to 6 images + 1 video).
/// - **Register Shop**: full shop registration area (name, description, type,
///   contact phone, category, county/town location).
class MallSellerStudioScreen extends ConsumerStatefulWidget {
  const MallSellerStudioScreen({super.key, this.initialTab = 0});

  /// `0` = My Shop Portal (for registered sellers), `1` = Register Shop.
  final int initialTab;

  @override
  ConsumerState<MallSellerStudioScreen> createState() =>
      _MallSellerStudioScreenState();
}

class _MallSellerStudioScreenState extends ConsumerState<MallSellerStudioScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Shop registration form controllers
  final _shopNameCtrl = TextEditingController();
  final _shopDescCtrl = TextEditingController();
  final _shopPhoneCtrl = TextEditingController();
  final _shopAddressCtrl = TextEditingController();
  double? _shopLat;
  double? _shopLng;
  bool _locatingShop = false;
  String _shopType = 'retail';
  String? _selectedCategoryId;
  String? _selectedLocationId;

  // Inside-shop selection & licence renewal state
  final _mpesaPhoneCtrl = TextEditingController();
  String? _selectedShopId;
  String? _selectedPlanId;
  String _paymentProvider = 'mpesa';
  bool _renewing = false;
  bool _showRetryPayment = false;
  String? _lastPaymentMessage;

  // Product posting / uploading form controllers
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _sizeCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _compareAtCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _warrantyCtrl = TextEditingController();
  final List<XFile> _pickedImages = [];
  XFile? _pickedVideo;
  XFile? _shopLogoFile;
  String? _productParentCategoryId;
  String? _productSubCategoryId;
  String _deliveryMode = 'pickup_or_delivery';
  String _condition = 'new';
  bool _submitting = false;
  String? _uploadStatus;

  // Sponsorship via Palpluss M-Pesa form controllers
  final _sponsorHeadlineCtrl = TextEditingController();
  final _sponsorTargetUrlCtrl = TextEditingController();
  String _sponsorSlot = 'home_hero';
  String _sponsorTargetType = 'shop';
  String? _sponsorListingId;
  String? _sponsorPlanId;
  MallSponsorshipCreateResult? _lastSponsorResult;
  String? _lastSponsorShopId;
  bool _sponsoring = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      initialIndex: widget.initialTab.clamp(0, 1),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _shopNameCtrl.dispose();
    _shopDescCtrl.dispose();
    _shopPhoneCtrl.dispose();
    _shopAddressCtrl.dispose();
    _mpesaPhoneCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _brandCtrl.dispose();
    _sizeCtrl.dispose();
    _priceCtrl.dispose();
    _compareAtCtrl.dispose();
    _qtyCtrl.dispose();
    _warrantyCtrl.dispose();
    _sponsorHeadlineCtrl.dispose();
    _sponsorTargetUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureShopGps() async {
    setState(() => _locatingShop = true);
    try {
      final fix = await LiveLocationService.captureCurrentLocation();
      if (!mounted) return;
      setState(() {
        _shopLat = fix.latitude;
        _shopLng = fix.longitude;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Shop GPS pinned (${fix.latitude.toStringAsFixed(5)}, ${fix.longitude.toStringAsFixed(5)})',
          ),
        ),
      );
    } on LiveLocationFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not read GPS: $e')));
      }
    } finally {
      if (mounted) setState(() => _locatingShop = false);
    }
  }

  Future<void> _registerShop() async {
    final name = _shopNameCtrl.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a shop name of at least 2 characters.'),
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      var logoUrl = '';
      if (_shopLogoFile != null) {
        logoUrl = await ref
            .read(mediaRepositoryProvider)
            .upload(_shopLogoFile!, MediaKind.mallLogo);
      }
      final profile =
          ref.read(currentProfileProvider).asData?.value ??
          await ref
              .read(currentProfileProvider.future)
              .then<CurrentProfile?>((v) => v, onError: (_) => null);
      final ownerAvatarUrl = profile?.avatarUrl.trim() ?? '';
      final created = await ref
          .read(mallRepositoryProvider)
          .createShop(
            name: name,
            description: _shopDescCtrl.text.trim(),
            shopType: _shopType,
            publicPhone: _shopPhoneCtrl.text.trim(),
            logoUrl: logoUrl,
            ownerAvatarUrl: ownerAvatarUrl,
            primaryCategoryId: _selectedCategoryId,
            primaryLocationId: _selectedLocationId,
            latitude: _shopLat,
            longitude: _shopLng,
            addressText: _shopAddressCtrl.text.trim(),
          );
      _shopNameCtrl.clear();
      _shopDescCtrl.clear();
      _shopPhoneCtrl.clear();
      _shopAddressCtrl.clear();
      _shopLogoFile = null;
      _shopLat = null;
      _shopLng = null;
      ref.invalidate(mallMyShopsProvider);
      ref.invalidate(mallMyAccountProvider);
      if (mounted) {
        setState(() => _selectedShopId = created.id);
        _tabCtrl.animateTo(0);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Shop "${created.name}" registered! Renew/activate a licence to display products.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to register shop: $e')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _renewShopLicence(String shopId, List<MallPlan> plans) async {
    final planId =
        _selectedPlanId ?? (plans.isNotEmpty ? plans.first.id : null);
    if (planId == null || planId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a stall licence plan first.')),
      );
      return;
    }
    if (_paymentProvider == 'mpesa' && _mpesaPhoneCtrl.text.trim().length < 9) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter your M-Pesa phone number (e.g. 0712345678) to receive the prompt.',
          ),
        ),
      );
      return;
    }
    setState(() => _renewing = true);
    try {
      final res = await ref
          .read(mallRepositoryProvider)
          .subscribeShop(
            shopId: shopId,
            planId: planId,
            provider: _paymentProvider,
            phone: _mpesaPhoneCtrl.text.trim(),
          );
      ref.invalidate(mallMyShopsProvider);
      ref.invalidate(mallShopPlanStatusProvider(shopId));
      final promptMsg = (res['prompt_message'] ?? '').toString().trim();
      final pi = res['payment_intent'];
      final refCode = pi is Map ? (pi['id'] ?? '').toString() : '';
      if (mounted) {
        setState(() {
          _showRetryPayment = true;
          _lastPaymentMessage = promptMsg.isNotEmpty
              ? promptMsg
              : (refCode.isNotEmpty
                    ? 'Payment prompt sent (${_paymentProvider.toUpperCase()}). Ref: ${refCode.substring(0, refCode.length > 8 ? 8 : refCode.length)}. Didn’t get the popup?'
                    : 'Payment initiated. Complete M-Pesa prompt or tap Retry if it didn’t arrive.');
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_lastPaymentMessage!)));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _showRetryPayment = true;
          _lastPaymentMessage = 'Payment could not be completed. Verify your phone number and tap Retry Payment.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to renew shop licence: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _renewing = false);
    }
  }

  Future<void> _pickProductImages() async {
    final remaining = 6 - _pickedImages.length;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 6 images per product reached.')),
      );
      return;
    }
    final picker = ImagePicker();
    final files = await picker.pickMultiImage(imageQuality: 85);
    if (files.isEmpty || !mounted) return;
    setState(() {
      _pickedImages.addAll(files.take(remaining));
    });
  }

  Future<void> _pickProductVideo() async {
    final picker = ImagePicker();
    final video = await picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (video == null || !mounted) return;
    setState(() => _pickedVideo = video);
  }

  Future<void> _sponsorShopViaPalpluss(
    MallShopSummary shop,
    List<MallListingSummary> listings,
    MallSponsorshipPlan? plan,
  ) async {
    final headline = _sponsorHeadlineCtrl.text.trim();
    final phone = _mpesaPhoneCtrl.text.trim();
    final targetType = _sponsorTargetType;
    final targetId = targetType == 'listing' ? _sponsorListingId : shop.id;
    if (plan == null || !plan.active) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Choose an active sponsorship plan. Plans and prices are set by ISPilo Mall admin.',
          ),
        ),
      );
      return;
    }
    if (headline.length < 4 ||
        headline.length > 100 ||
        targetId == null ||
        (targetType == 'listing' &&
            !listings.any((item) => item.id == targetId))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Choose a product or shop and enter a 4–100 character headline.',
          ),
        ),
      );
      return;
    }
    final normalizedPhone = AppValidators.normalizeKenyanPhone(phone);
    if (normalizedPhone == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a valid Kenyan M-Pesa phone number (e.g. 0712345678 or +254712345678).',
          ),
        ),
      );
      return;
    }
    final targetUrl = _sponsorTargetUrlCtrl.text.trim();
    if (targetUrl.isNotEmpty) {
      final parsed = Uri.tryParse(targetUrl);
      if (parsed == null ||
          parsed.scheme.toLowerCase() != 'https' ||
          parsed.host.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Destination URL must be a valid https:// link (for example https://your-offer-link.co.ke).',
            ),
          ),
        );
        return;
      }
    }
    setState(() => _sponsoring = true);
    try {
      final result = await ref
          .read(mallRepositoryProvider)
          .createSponsorship(
            shopId: shop.id,
            targetType: targetType,
            targetId: targetId,
            slot: _sponsorSlot,
            headline: headline,
            targetUrl: targetUrl,
            bidMinor: plan.priceMinor,
            durationDays: plan.durationDays,
            planId: plan.id,
            provider: 'mpesa',
            phone: normalizedPhone,
          );
      if (!mounted) return;
      setState(() {
        _lastSponsorResult = result;
        _lastSponsorShopId = shop.id;
      });
      if (result.paymentError.isEmpty) {
        _sponsorHeadlineCtrl.clear();
        _sponsorTargetUrlCtrl.clear();
      }
      final message = result.paymentError.isNotEmpty
          ? result.paymentError
          : result.promptMessage.isNotEmpty
          ? result.promptMessage
          : 'Payment request recorded for ${plan.formattedPrice}.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: result.paymentError.isNotEmpty
              ? Theme.of(context).colorScheme.error
              : null,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to sponsor: $e')));
      }
    } finally {
      if (mounted) setState(() => _sponsoring = false);
    }
  }

  Future<void> _retrySponsorPayment(
    MallShopSummary shop,
    MallSponsorshipCreateResult previous,
  ) async {
    final phone = _mpesaPhoneCtrl.text.trim();
    final normalizedPhone = AppValidators.normalizeKenyanPhone(phone);
    if (normalizedPhone == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a valid Kenyan M-Pesa phone number before retrying payment.',
          ),
        ),
      );
      return;
    }
    setState(() => _sponsoring = true);
    try {
      final result = await ref
          .read(mallRepositoryProvider)
          .retrySponsorshipPayment(
            shopId: shop.id,
            sponsorshipId: previous.sponsorship.id,
            phone: normalizedPhone,
            provider: 'mpesa',
            idempotencyKey:
                'spon-retry-${previous.sponsorship.id}-${DateTime.now().millisecondsSinceEpoch}',
          );
      if (!mounted) return;
      setState(() {
        _lastSponsorResult = result;
        _lastSponsorShopId = shop.id;
      });
      final message = result.paymentError.isNotEmpty
          ? result.paymentError
          : result.promptMessage.isNotEmpty
          ? result.promptMessage
          : 'Payment prompt retry sent.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: result.paymentError.isNotEmpty
              ? Theme.of(context).colorScheme.error
              : null,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not retry payment: $e')));
      }
    } finally {
      if (mounted) setState(() => _sponsoring = false);
    }
  }

  Future<void> _postProduct(String shopId) async {
    final priceKes = double.tryParse(_priceCtrl.text.trim());
    final compareAtKes = double.tryParse(_compareAtCtrl.text.trim());
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 1;
    if (_titleCtrl.text.trim().length < 3 || priceKes == null || priceKes < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a product title (3+ chars) and valid KES price.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _submitting = true;
      _uploadStatus = (_pickedImages.isNotEmpty || _pickedVideo != null)
          ? 'Uploading media…'
          : 'Publishing product…';
    });
    try {
      final mediaRepo = ref.read(mediaRepositoryProvider);
      final uploadedMedia = <MallListingMedia>[];
      var pos = 0;

      for (var i = 0; i < _pickedImages.length; i++) {
        if (mounted) {
          setState(
            () => _uploadStatus =
                'Uploading photo ${i + 1}/${_pickedImages.length}…',
          );
        }
        final url = await mediaRepo.upload(
          _pickedImages[i],
          MediaKind.mallImage,
        );
        uploadedMedia.add(
          MallListingMedia(mediaUrl: url, mediaKind: 'image', position: pos++),
        );
      }

      if (_pickedVideo != null) {
        if (mounted) {
          setState(() => _uploadStatus = 'Uploading product video…');
        }
        final videoUrl = await mediaRepo.upload(
          _pickedVideo!,
          MediaKind.mallVideo,
        );
        uploadedMedia.add(
          MallListingMedia(
            mediaUrl: videoUrl,
            mediaKind: 'video',
            position: pos++,
          ),
        );
      }

      if (mounted) {
        setState(() => _uploadStatus = 'Publishing product…');
      }

      await ref
          .read(mallRepositoryProvider)
          .createListing(
            shopId: shopId,
            categoryId: _productSubCategoryId ?? _productParentCategoryId,
            title: _titleCtrl.text.trim(),
            description: _descCtrl.text.trim(),
            brandName: _brandCtrl.text.trim(),
            productSize: _sizeCtrl.text.trim(),
            quantity: qty < 1 ? 1 : qty,
            priceMinor: (priceKes * 100).round(),
            compareAtPriceMinor: compareAtKes != null && compareAtKes > priceKes
                ? (compareAtKes * 100).round()
                : null,
            condition: _condition,
            deliveryMode: _deliveryMode,
            warrantyText: _warrantyCtrl.text.trim(),
            media: uploadedMedia,
          );
      _titleCtrl.clear();
      _descCtrl.clear();
      _brandCtrl.clear();
      _sizeCtrl.clear();
      _priceCtrl.clear();
      _compareAtCtrl.clear();
      _qtyCtrl.text = '1';
      _warrantyCtrl.clear();
      if (mounted) {
        setState(() {
          _pickedImages.clear();
          _pickedVideo = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Product published to your stall!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to publish product: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _uploadStatus = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(mallPlansProvider);
    final myShops = ref.watch(mallMyShopsProvider);
    final discovery = ref.watch(mallDiscoveryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mall Seller Studio'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(
              icon: Icon(Icons.storefront_outlined),
              text: 'My Shop & Renewal',
            ),
            Tab(icon: Icon(Icons.add_business_outlined), text: 'Register Shop'),
          ],
        ),
      ),
      body: MallResponsiveFrame(
        maxWidth: 1020,
        child: TabBarView(
          controller: _tabCtrl,
          children: [
            _buildMyShopTab(context, myShops, plans),
            _buildRegistrationTab(context, discovery, plans),
          ],
        ),
      ),
    );
  }

  Widget _buildMyShopTab(
    BuildContext context,
    AsyncValue<List<MallShopSummary>> myShops,
    AsyncValue<List<MallPlan>> plansAsync,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        myShops.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const SoftSurface(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Text(
              'Sign in to ISPilo to manage your shop, renew your licence, and post products.',
            ),
          ),
          data: (shops) {
            if (shops.isEmpty) {
              return SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No Shop Registered Yet',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Register your shop first, then activate or renew a shop licence to display your products in ISPilo Mall.',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.icon(
                      onPressed: () => _tabCtrl.animateTo(1),
                      icon: const Icon(Icons.add_business_outlined),
                      label: const Text('Go to Shop Registration'),
                    ),
                  ],
                ),
              );
            }

            final activeShop = shops.firstWhere(
              (s) => s.id == _selectedShopId,
              orElse: () => shops.first,
            );
            final planStatusAsync = ref.watch(
              mallShopPlanStatusProvider(activeShop.id),
            );
            final availablePlans =
                plansAsync.asData?.value ?? const <MallPlan>[];
            final shopListingsAsync = activeShop.slug.isEmpty
                ? const AsyncData<List<MallListingSummary>>([])
                : ref.watch(
                    mallShopProductsByShelfProvider((
                      shopSlug: activeShop.slug,
                      shelfId: null,
                    )),
                  );
            final sponsorPlansAsync = ref.watch(mallSponsorshipPlansProvider);
            final sponsorPlans =
                (sponsorPlansAsync.asData?.value ??
                        const <MallSponsorshipPlan>[])
                    .where((plan) => plan.active)
                    .toList(growable: false);
            MallSponsorshipPlan? selectedSponsorPlan;
            for (final plan in sponsorPlans) {
              if (plan.id == _sponsorPlanId) {
                selectedSponsorPlan = plan;
                break;
              }
            }
            if (selectedSponsorPlan == null && sponsorPlans.isNotEmpty) {
              selectedSponsorPlan = sponsorPlans.first;
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (shops.length > 1) ...[
                  DropdownButtonFormField<String>(
                    initialValue: activeShop.id,
                    decoration: const InputDecoration(
                      labelText: 'Active Shop / Stall',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final s in shops)
                        DropdownMenuItem(
                          value: s.id,
                          child: Text('${s.name} (${s.shopNumber})'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedShopId = v);
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],

                // Inside Shop: Shop License & Renewal Section
                Text('Shop License & Renewal', style: textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          MallShopProfileAvatar(
                            shopName: activeShop.name,
                            shopAvatarUrl: activeShop.logoUrl,
                            ownerAvatarUrl: activeShop.ownerAvatarUrl.isNotEmpty
                                ? activeShop.ownerAvatarUrl
                                : (ref
                                          .watch(currentProfileProvider)
                                          .asData
                                          ?.value
                                          .avatarUrl ??
                                      ''),
                            radius: 22,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeShop.name,
                                  style: textTheme.titleMedium,
                                ),
                                if (activeShop.shopNumber.isNotEmpty)
                                  Text(
                                    'Shop #${activeShop.shopNumber} · ${activeShop.shopType.toUpperCase()}',
                                    style: textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final updated = await MallEditShopSheet.show(
                                context,
                                activeShop,
                              );
                              if (updated != null && mounted) {
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Shop details & profile picture updated!',
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Edit Shop'),
                          ),
                          if (activeShop.slug.isNotEmpty)
                            TextButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => MallShopStorefrontScreen(
                                      shopSlug: activeShop.slug,
                                      shopName: activeShop.name,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 16,
                              ),
                              label: const Text('View Shop'),
                            ),
                          IconButton(
                            tooltip: 'Refresh license status',
                            icon: const Icon(Icons.refresh),
                            onPressed: () {
                              ref.invalidate(mallMyShopsProvider);
                              ref.invalidate(
                                mallShopPlanStatusProvider(activeShop.id),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      planStatusAsync.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (_, _) => Text(
                          'License state: ${activeShop.subscriptionState.toUpperCase()}',
                          style: textTheme.bodySmall,
                        ),
                        data: (status) => _LicenceStatusBanner(status: status),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final op in const [
                            (0, Icons.inventory_2_outlined, 'Manage Products'),
                            (1, Icons.chat_outlined, 'Inbox & Quotes'),
                            (
                              2,
                              Icons.view_carousel_outlined,
                              'Shelves & Stories',
                            ),
                            (3, Icons.analytics_outlined, 'Analytics & Staff'),
                          ])
                            ActionChip(
                              avatar: Icon(op.$2, size: 16),
                              label: Text(op.$3),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => MallSellerOpsScreen(
                                      shop: activeShop,
                                      initialTab: op.$1,
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (availablePlans.isEmpty)
                        Text(
                          'No admin-defined shop license plans available yet.',
                          style: textTheme.bodySmall,
                        )
                      else ...[
                        DropdownButtonFormField<String>(
                          initialValue:
                              _selectedPlanId != null &&
                                  availablePlans.any(
                                    (p) => p.id == _selectedPlanId,
                                  )
                              ? _selectedPlanId
                              : availablePlans.first.id,
                          decoration: const InputDecoration(
                            labelText: 'Choose Shop License Plan',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final p in availablePlans)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                  '${p.displayName} — ${p.formattedPrice}',
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _selectedPlanId = v),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        DropdownButtonFormField<String>(
                          initialValue: _paymentProvider,
                          decoration: const InputDecoration(
                            labelText: 'Payment Method',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'mpesa',
                              child: Text('M-Pesa STK Push (Palpluss)'),
                            ),
                            DropdownMenuItem(
                              value: 'card',
                              child: Text('Card'),
                            ),
                            DropdownMenuItem(
                              value: 'wallet',
                              child: Text('ISPilo Wallet'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _paymentProvider = v);
                            }
                          },
                        ),
                        if (_paymentProvider == 'mpesa') ...[
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: _mpesaPhoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'M-Pesa Phone Number (for STK Prompt)',
                              hintText: 'e.g. 0712345678 or 254712345678',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        if (_showRetryPayment &&
                            _lastPaymentMessage != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            margin: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .secondaryContainer
                                  .withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _lastPaymentMessage!,
                                    style: textTheme.bodySmall,
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: _renewing
                                      ? null
                                      : () => _renewShopLicence(
                                          activeShop.id,
                                          availablePlans,
                                        ),
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Retry Payment'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _renewing
                                ? null
                                : () => _renewShopLicence(
                                    activeShop.id,
                                    availablePlans,
                                  ),
                            icon: _renewing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.verified_user_outlined),
                            label: Text(
                              _paymentProvider == 'mpesa'
                                  ? 'Send M-Pesa Prompt & Renew License'
                                  : 'Renew / Activate Shop License',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Post a Product (Up to 6 Images + 1 Video)',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (planStatusAsync.asData?.value.canDisplayAllProducts ==
                    false)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text(
                        'Unpaid License (Free Tier): only your 3 most recent products are visible publicly. Renew your KES 500/month Shop License above to display all products.',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Product Title *',
                          hintText: 'e.g. MikroTik L009UiGS-RM Router',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Builder(
                        builder: (_) {
                          final allCats =
                              ref
                                  .watch(mallDiscoveryProvider)
                                  .asData
                                  ?.value
                                  .categories ??
                              const <MallCategory>[];
                          final roots = allCats
                              .where((c) => c.isRoot)
                              .toList(growable: false);
                          final subs = _productParentCategoryId == null
                              ? const <MallCategory>[]
                              : allCats
                                    .where(
                                      (c) =>
                                          c.parentId ==
                                          _productParentCategoryId,
                                    )
                                    .toList(growable: false);
                          if (roots.isEmpty) return const SizedBox.shrink();
                          return Column(
                            children: [
                              DropdownButtonFormField<String>(
                                initialValue: _productParentCategoryId,
                                decoration: const InputDecoration(
                                  labelText:
                                      'Category (Fibre, Wireless, Cabling...)',
                                ),
                                items: [
                                  for (final c in roots)
                                    DropdownMenuItem(
                                      value: c.id,
                                      child: Text(c.name),
                                    ),
                                ],
                                onChanged: (v) => setState(() {
                                  _productParentCategoryId = v;
                                  _productSubCategoryId = null;
                                }),
                              ),
                              if (subs.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.sm),
                                DropdownButtonFormField<String>(
                                  initialValue: _productSubCategoryId,
                                  decoration: const InputDecoration(
                                    labelText: 'Sub-branch',
                                  ),
                                  items: [
                                    for (final sub in subs)
                                      DropdownMenuItem(
                                        value: sub.id,
                                        child: Text(sub.name),
                                      ),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _productSubCategoryId = v),
                                ),
                              ],
                              const SizedBox(height: AppSpacing.sm),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _brandCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Brand',
                                hintText: 'e.g. MikroTik, Tenda',
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: TextField(
                              controller: _sizeCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Size / Model',
                                hintText: 'e.g. 8-Port, 100m',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _descCtrl,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Full Product Description',
                          hintText:
                              'Specs, what is in the box, compatibility...',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _priceCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Selling Price (KES) *',
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: TextField(
                              controller: _compareAtCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Old Price (for -% badge)',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _qtyCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Pieces Left in Stock',
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: TextField(
                              controller: _warrantyCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Warranty',
                                hintText: 'e.g. 12 months',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Uploading Side: up to 6 Product Images + 1 Product Video
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: _pickProductImages,
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 18,
                            ),
                            label: Text('Photos (${_pickedImages.length}/6)'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          OutlinedButton.icon(
                            onPressed: _pickProductVideo,
                            icon: const Icon(Icons.videocam_outlined, size: 18),
                            label: Text(
                              _pickedVideo == null
                                  ? 'Video (0/1)'
                                  : 'Video (1/1)',
                            ),
                          ),
                        ],
                      ),
                      if (_pickedImages.isNotEmpty || _pickedVideo != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (var i = 0; i < _pickedImages.length; i++)
                              InputChip(
                                label: Text(
                                  _pickedImages[i].name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onDeleted: () =>
                                    setState(() => _pickedImages.removeAt(i)),
                              ),
                            if (_pickedVideo != null)
                              InputChip(
                                avatar: const Icon(Icons.videocam, size: 16),
                                label: Text(_pickedVideo!.name),
                                onDeleted: () =>
                                    setState(() => _pickedVideo = null),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String>(
                        initialValue: _deliveryMode,
                        decoration: const InputDecoration(
                          labelText: 'Mode of Delivery',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'pickup_or_delivery',
                            child: Text('Pickup or Delivery'),
                          ),
                          DropdownMenuItem(
                            value: 'pickup',
                            child: Text('Shop Pickup Only'),
                          ),
                          DropdownMenuItem(
                            value: 'seller_delivery',
                            child: Text('Seller Delivery'),
                          ),
                          DropdownMenuItem(
                            value: 'courier',
                            child: Text('Nationwide Courier'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _deliveryMode = v);
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String>(
                        initialValue: _condition,
                        decoration: const InputDecoration(
                          labelText: 'Condition',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'new',
                            child: Text('Brand New'),
                          ),
                          DropdownMenuItem(
                            value: 'opened_box',
                            child: Text('Open Box'),
                          ),
                          DropdownMenuItem(
                            value: 'refurbished',
                            child: Text('Refurbished'),
                          ),
                          DropdownMenuItem(
                            value: 'used',
                            child: Text('Second Hand / Used'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _condition = v);
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _submitting
                              ? null
                              : () => _postProduct(activeShop.id),
                          child: Text(_uploadStatus ?? 'Publish Product'),
                        ),
                      ),
                    ],
                  ),
                ),

                // Sponsor a shop or an individual product.
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Promote your shop or product',
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Choose what to promote, where it appears, and an admin-priced plan. A Palpluss M-Pesa prompt will be sent to the number you enter.',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: 'shop',
                            icon: Icon(Icons.storefront_outlined),
                            label: Text('Shop'),
                          ),
                          ButtonSegment(
                            value: 'listing',
                            icon: Icon(Icons.inventory_2_outlined),
                            label: Text('Product'),
                          ),
                        ],
                        selected: {_sponsorTargetType},
                        onSelectionChanged: (selection) => setState(() {
                          _sponsorTargetType = selection.first;
                          _sponsorListingId = null;
                        }),
                      ),
                      if (_sponsorTargetType == 'listing') ...[
                        const SizedBox(height: AppSpacing.sm),
                        shopListingsAsync.when(
                          loading: () => const LinearProgressIndicator(),
                          error: (_, _) => Text(
                            'Could not load your products. Refresh the shop and try again.',
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                          data: (listings) => listings.isEmpty
                              ? Text(
                                  'Publish a product before you promote it.',
                                  style: textTheme.bodySmall,
                                )
                              : DropdownButtonFormField<String>(
                                  initialValue:
                                      listings.any(
                                        (item) => item.id == _sponsorListingId,
                                      )
                                      ? _sponsorListingId
                                      : listings.first.id,
                                  decoration: const InputDecoration(
                                    labelText: 'Product to promote',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: [
                                    for (final item in listings)
                                      DropdownMenuItem(
                                        value: item.id,
                                        child: Text(
                                          item.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (value) =>
                                      setState(() => _sponsorListingId = value),
                                ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _sponsorHeadlineCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Ad Headline *',
                          hintText: 'e.g. Flash Sale: Tenda & MikroTik Routers from KES 2,500',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _sponsorTargetUrlCtrl,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'Destination URL (optional, https://)',
                          hintText: 'https://your-offer-link.co.ke',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String>(
                        initialValue: _sponsorSlot,
                        decoration: const InputDecoration(
                          labelText: 'Placement',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'home_hero',
                            child: Text('Mall Flash Deals'),
                          ),
                          DropdownMenuItem(
                            value: 'category_top',
                            child: Text('Category Top'),
                          ),
                          DropdownMenuItem(
                            value: 'flash_deals',
                            child: Text('Home Flash Deals'),
                          ),
                          DropdownMenuItem(
                            value: 'social_feed',
                            child: Text('Social Posts Feed'),
                          ),
                          DropdownMenuItem(
                            value: 'stack_feed',
                            child: Text('ISPilo Stack Feed'),
                          ),
                          DropdownMenuItem(
                            value: 'search_boost',
                            child: Text('Search Boost'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _sponsorSlot = v);
                          }
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      sponsorPlansAsync.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (_, _) => Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Could not load sponsorship plans. Pull to refresh or try again.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: scheme.error,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  ref.invalidate(mallSponsorshipPlansProvider),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                        data: (_) => sponsorPlans.isEmpty
                            ? Text(
                                'No active sponsorship plans are configured yet. Contact ISPilo Mall admin.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: scheme.error,
                                ),
                              )
                            : DropdownButtonFormField<String>(
                                initialValue: selectedSponsorPlan?.id,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Sponsorship plan & price',
                                  helperText: '1, 2 or 3 week plans priced by ISPilo Mall admin.',
                                  border: OutlineInputBorder(),
                                ),
                                items: [
                                  for (final plan in sponsorPlans)
                                    DropdownMenuItem(
                                      value: plan.id,
                                      child: Text(
                                        '${plan.displayName} · ${plan.formattedPrice} · ${plan.durationLabel}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (value) =>
                                    setState(() => _sponsorPlanId = value),
                              ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _mpesaPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'M-Pesa phone for payment prompt',
                          hintText: 'e.g. 0712345678 or 254712345678',
                          helperText:
                              'Palpluss sends the STK prompt to this number.',
                          prefixIcon: Icon(Icons.phone_android_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _sponsoring
                              ? null
                              : () => _sponsorShopViaPalpluss(
                                  activeShop,
                                  shopListingsAsync.asData?.value ?? const [],
                                  selectedSponsorPlan,
                                ),
                          icon: const Icon(Icons.campaign_outlined),
                          label: Text(
                            _sponsoring
                                ? 'Sending Palpluss prompt…'
                                : selectedSponsorPlan != null
                                ? 'Pay ${selectedSponsorPlan.formattedPrice} via Palpluss'
                                : 'Send Palpluss payment prompt',
                          ),
                        ),
                      ),
                      if (_lastSponsorResult != null &&
                          _lastSponsorShopId == activeShop.id) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color:
                                (_lastSponsorResult!.paymentError.isNotEmpty
                                        ? scheme.errorContainer
                                        : scheme.secondaryContainer)
                                    .withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _lastSponsorResult!.sponsorship.state ==
                                        'active'
                                    ? 'Sponsorship active'
                                    : 'Payment status: ${_lastSponsorResult!.paymentState.isEmpty ? _lastSponsorResult!.sponsorship.state : _lastSponsorResult!.paymentState}',
                                style: textTheme.titleSmall,
                              ),
                              if (_lastSponsorResult!
                                  .promptMessage
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  _lastSponsorResult!.promptMessage,
                                  style: textTheme.bodySmall,
                                ),
                              ],
                              if (_lastSponsorResult!
                                  .paymentError
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  _lastSponsorResult!.paymentError,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: scheme.error,
                                  ),
                                ),
                              ],
                              if (_lastSponsorResult!
                                  .payerPhone
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                SelectableText(
                                  'Palpluss payment phone: ${_lastSponsorResult!.payerPhone}',
                                  style: textTheme.labelSmall,
                                ),
                              ],
                              if (_lastSponsorResult!
                                  .providerReference
                                  .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                SelectableText(
                                  'Reference: ${_lastSponsorResult!.providerReference}',
                                  style: textTheme.labelSmall,
                                ),
                              ],
                              if (_lastSponsorResult!.sponsorship.state !=
                                  'active') ...[
                                const SizedBox(height: AppSpacing.sm),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: _sponsoring
                                          ? null
                                          : () => _retrySponsorPayment(
                                              activeShop,
                                              _lastSponsorResult!,
                                            ),
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Retry payment prompt'),
                                    ),
                                    TextButton(
                                      onPressed: _sponsoring
                                          ? null
                                          : () => setState(
                                              () => _lastSponsorResult = null,
                                            ),
                                      child: const Text('Dismiss'),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildRegistrationTab(
    BuildContext context,
    AsyncValue<MallDiscoverySnapshot> discoveryAsync,
    AsyncValue<List<MallPlan>> plansAsync,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final categories =
        discoveryAsync.asData?.value.categories ?? const <MallCategory>[];
    final locations =
        discoveryAsync.asData?.value.locations ?? const <MallLocation>[];

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text('Shop Registration', style: textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Every new shop starts with a 14-day free trial from registration date. After the trial, renew for KES 500/month via M-Pesa to keep displaying products on ISPilo Mall shelves.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              TextField(
                controller: _shopNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Shop / Stall Name *',
                  hintText: 'e.g. Machakos Fiber Depot',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _shopDescCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Shop Description',
                  hintText:
                      'What networking gear, routers, or services do you sell?',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _shopType,
                decoration: const InputDecoration(labelText: 'Shop Type'),
                items: const [
                  DropdownMenuItem(
                    value: 'retail',
                    child: Text('Retail Stall'),
                  ),
                  DropdownMenuItem(
                    value: 'wholesale',
                    child: Text('Wholesale Distributor'),
                  ),
                  DropdownMenuItem(
                    value: 'service',
                    child: Text('Service & Installation'),
                  ),
                  DropdownMenuItem(
                    value: 'hybrid',
                    child: Text('Hybrid (Retail + Wholesale)'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _shopType = v);
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _shopPhoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Business Phone (optional)',
                  hintText: 'e.g. +254712345678',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _shopAddressCtrl,
                decoration: const InputDecoration(
                  labelText: 'Physical Shop Address / Building',
                  hintText: 'e.g. Luthuli Ave, Tech Plaza 2nd Floor Shop B4',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton.icon(
                    onPressed: _submitting
                        ? null
                        : () async {
                            final picked = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 85,
                            );
                            if (picked != null && mounted) {
                              setState(() => _shopLogoFile = picked);
                            }
                          },
                    icon: const Icon(Icons.storefront_outlined, size: 18),
                    label: Text(
                      _shopLogoFile == null
                          ? 'Pick Shop Logo / Profile Pic (optional)'
                          : 'Logo: ${_shopLogoFile!.name}',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'If left blank, your account profile picture or company logo is used.',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _locatingShop ? null : _captureShopGps,
                      icon: const Icon(Icons.my_location, size: 18),
                      label: Text(
                        _locatingShop
                            ? 'Pinning GPS…'
                            : (_shopLat != null && _shopLng != null
                                  ? 'Pinned (${_shopLat!.toStringAsFixed(4)}, ${_shopLng!.toStringAsFixed(4)})'
                                  : 'Pin Shop GPS Location on Map'),
                      ),
                    ),
                  ),
                ],
              ),
              if (categories.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategoryId,
                  decoration: const InputDecoration(
                    labelText: 'Primary Category',
                  ),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _selectedCategoryId = v),
                ),
              ],
              if (locations.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _selectedLocationId,
                  decoration: const InputDecoration(
                    labelText: 'County / Town Location',
                  ),
                  items: [
                    for (final loc in locations)
                      DropdownMenuItem(
                        value: loc.id,
                        child: Text(
                          loc.townName.isNotEmpty
                              ? '${loc.countyName} · ${loc.townName}'
                              : loc.countyName,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedLocationId = v),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _registerShop,
                  icon: const Icon(Icons.add_business),
                  label: const Text('Register Shop'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Available Shop Licence Plans (Admin Priced)',
          style: textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        plansAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const Text('Could not load stall plans right now.'),
          data: (items) => items.isEmpty
              ? const SoftSurface(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Text('No active stall plans configured yet.'),
                )
              : Column(
                  children: [
                    for (final plan in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: SoftSurface(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    plan.displayName,
                                    style: textTheme.titleSmall,
                                  ),
                                  Text(
                                    plan.formattedPrice,
                                    style: textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const Chip(
                                label: Text('6 img · 1 vid / product'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _LicenceStatusBanner extends StatelessWidget {
  const _LicenceStatusBanner({required this.status});

  final MallShopPlanStatus status;

  String _fmtDate(DateTime? dt) {
    if (dt == null) return '—';
    final l = dt.toLocal();
    final m = l.month.toString().padLeft(2, '0');
    final d = l.day.toString().padLeft(2, '0');
    return '${l.year}-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final (label, subtitle, bg, fg) = status.flagged
        ? (
            'FLAGGED',
            status.flagReason.isNotEmpty
                ? 'Products hidden: ${status.flagReason}'
                : 'Shop is flagged — products are hidden.',
            scheme.errorContainer,
            scheme.onErrorContainer,
          )
        : status.planValid
        ? (
            status.isTrial ? '14-DAY FREE TRIAL ACTIVE' : 'LICENSE ACTIVE',
            '${status.daysUntilExpiry} day(s) left — all products are displaying publicly on ISPilo Mall shelves.',
            scheme.primaryContainer,
            scheme.onPrimaryContainer,
          )
        : status.inGracePeriod
        ? (
            'GRACE PERIOD',
            '${status.daysUntilExpiry} grace day(s) left — renew for KES 500/month to keep all products displayed.',
            scheme.tertiaryContainer,
            scheme.onTertiaryContainer,
          )
        : (
            status.expired
                ? 'LICENSE EXPIRED (FREE TIER)'
                : 'UNPAID LICENSE (FREE TIER)',
            'Only 3 products are visible publicly. Renew your KES 500/month Shop License via M-Pesa to display all products.',
            scheme.errorContainer,
            scheme.onErrorContainer,
          );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: fg)),
          const SizedBox(height: 8),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: 4,
            children: [
              Text(
                'License Fee: ${status.formattedLicenseFee}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Renewed: ${_fmtDate(status.startsAt)}',
                style: theme.textTheme.labelMedium?.copyWith(color: fg),
              ),
              Text(
                'Expires: ${_fmtDate(status.endsAt)}',
                style: theme.textTheme.labelMedium?.copyWith(color: fg),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
