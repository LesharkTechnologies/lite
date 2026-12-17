// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

void _upsertMeta({
  required String attrName,
  required String attrValue,
  required String content,
}) {
  final head = html.document.head;
  if (head == null) return;
  final existing = head.querySelector('meta[$attrName="$attrValue"]');
  if (existing is html.MetaElement) {
    existing.content = content;
    return;
  }
  final meta = html.MetaElement()
    ..setAttribute(attrName, attrValue)
    ..content = content;
  head.append(meta);
}

void setPageSeoMeta({required String title, String? description}) {
  html.document.title = title;
  _upsertMeta(attrName: 'property', attrValue: 'og:title', content: title);
  _upsertMeta(attrName: 'name', attrValue: 'twitter:title', content: title);

  final desc = description?.trim() ?? '';
  if (desc.isNotEmpty) {
    _upsertMeta(attrName: 'name', attrValue: 'description', content: desc);
    _upsertMeta(
      attrName: 'property',
      attrValue: 'og:description',
      content: desc,
    );
    _upsertMeta(
      attrName: 'name',
      attrValue: 'twitter:description',
      content: desc,
    );
  }
}
