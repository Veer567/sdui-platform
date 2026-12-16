/// Plain `{{item.field}}` lookup resolver for `list` `itemTemplate` (C-5, C-9).
/// No expressions or logic are evaluated.
final RegExp _bindingRe = RegExp(r'\{\{item\.([a-zA-Z0-9_]+)\}\}');

String resolveItemBindings(String template, Map<String, dynamic>? item) {
  if (item == null || !template.contains('{{')) {
    return template;
  }
  return template.replaceAllMapped(_bindingRe, (match) {
    final field = match.group(1);
    if (field == null || !item.containsKey(field)) return '';
    final val = item[field];
    return val == null ? '' : val.toString();
  });
}
