import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

String? _androidAttr(XmlElement element, String localName) {
  for (final attr in element.attributes) {
    if (attr.name.local == localName) return attr.value;
  }
  return null;
}

void main() {
  test(
      'release AndroidManifest declares INTERNET, notifications, and app label',
      () {
    final file = File('android/app/src/main/AndroidManifest.xml');
    expect(file.existsSync(), isTrue);

    final doc = XmlDocument.parse(file.readAsStringSync());
    final manifest = doc.rootElement;
    expect(manifest.name.local, 'manifest');

    final permissions = manifest.childElements
        .where((e) => e.name.local == 'uses-permission')
        .map((e) => _androidAttr(e, 'name'))
        .whereType<String>()
        .toSet();

    expect(permissions, contains('android.permission.INTERNET'));
    expect(permissions, contains('android.permission.POST_NOTIFICATIONS'));

    final application = manifest.childElements
        .where((e) => e.name.local == 'application')
        .single;
    final label = _androidAttr(application, 'label');
    expect(label, isNotNull);
    expect(label!.trim(), isNotEmpty);
  });
}
