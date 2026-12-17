import 'seo_meta_stub.dart' if (dart.library.html) 'seo_meta_web.dart' as impl;

/// Updates the active web document `<title>` and meta description/OpenGraph
/// tags for search-engine visibility and share previews (no-op on mobile).
void setPageSeoMeta({required String title, String? description}) =>
    impl.setPageSeoMeta(title: title, description: description);
