import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/drug_catalog.dart';

/// دليل الأدوية الثابت (`assets/data/drug_catalog.json`) — يُحمَّل مرة واحدة
/// ويبقى في الذاكرة.
final drugCatalogProvider = FutureProvider<DrugCatalogIndex>((ref) async {
  final raw = await rootBundle.loadString('assets/data/drug_catalog.json');
  return DrugCatalogIndex.parse(raw);
});
