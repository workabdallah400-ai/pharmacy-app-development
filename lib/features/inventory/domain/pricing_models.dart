/// صف في شاشة «التسعير السريع» — كل المبالغ بالقرش.
class PricingRow {
  const PricingRow({
    required this.id,
    required this.name,
    required this.sellPricePiasters,
    required this.costPiasters,
    required this.stockQuantity,
    required this.reorderLevel,
    this.perUnit = 1,
    this.unitName = 'علبة',
    this.subUnitName,
    this.subUnitPricePiasters,
    this.barcode,
    this.categoryName,
    this.isActive = true,
  });

  factory PricingRow.fromRow(Map<String, Object?> r) {
    int asInt(String key) => (r[key] as num?)?.toInt() ?? 0;
    final barcode = (r['barcode'] as String?)?.trim();
    final unitName = (r['unit_name'] as String?) ?? 'علبة';
    final isBox = unitName == 'علبة';
    final rawPer = asInt('sub_units_per_unit');
    final perUnit = rawPer > 1 ? rawPer : (isBox ? 2 : 1);

    return PricingRow(
      id: asInt('id'),
      name: (r['name'] as String?) ?? '',
      barcode: (barcode == null || barcode.isEmpty) ? null : barcode,
      categoryName: r['category_name'] as String?,
      unitName: unitName,
      subUnitName: r['sub_unit_name'] as String?,
      perUnit: perUnit,
      subUnitPricePiasters: (r['sub_unit_price_piasters'] as num?)?.toInt(),
      sellPricePiasters: asInt('sell_price_piasters'),
      costPiasters: asInt('last_cost'),
      stockQuantity: asInt('sellable_quantity'),
      reorderLevel: asInt('reorder_level'),
      isActive: asInt('is_active') == 1,
    );
  }

  final int id;
  final String name;
  final String? barcode;
  final String? categoryName;
  final String unitName;
  final String? subUnitName;
  final int perUnit;
  final int? subUnitPricePiasters;
  final int sellPricePiasters;

  /// تكلفة آخر تشغيلة مستلمة — 0 يعني لا يوجد سعر شراء مسجل.
  final int costPiasters;
  final int stockQuantity;
  final int reorderLevel;
  final bool isActive;

  bool get isBox => unitName == 'علبة';
  bool get canSellSubUnit => isBox || perUnit > 1;

  int stripPriceFor(int boxPricePiasters, [int? customPerUnit]) {
    final per = customPerUnit ?? perUnit;
    if (subUnitPricePiasters != null && subUnitPricePiasters! > 0) {
      return subUnitPricePiasters!;
    }
    return per <= 1 ? boxPricePiasters : (boxPricePiasters / per).round();
  }

  bool get hasPrice => sellPricePiasters > 0;
  bool get hasCost => costPiasters > 0;
  bool get hasBarcode => barcode != null;

  /// هامش الربح الأساسي (basis points) = (سعر − تكلفة) ÷ تكلفة.
  int? get marginBp =>
      marginBasisPoints(cost: costPiasters, price: sellPricePiasters);
}

/// هامش الربح بنقاط الأساس (10000 = 100%). `null` إذا لا تكلفة أو لا سعر.
int? marginBasisPoints({required int cost, required int price}) {
  if (cost <= 0 || price <= 0) return null;
  return ((price - cost) * 10000 / cost).round();
}

/// السعر المقابل لهامش [markupBp] على تكلفة [cost] (تقريب لأقرب قرش).
int priceForMarkup({required int cost, required int markupBp}) {
  if (cost <= 0) return 0;
  if (markupBp <= -10000) return 0;
  return (cost * (10000 + markupBp) / 10000).round();
}

/// ملخص حالة التسعير لشاشة المخزون.
class PricingSummary {
  const PricingSummary({
    required this.total,
    required this.withoutPrice,
    required this.withoutBarcode,
    required this.withoutCost,
    required this.withoutStock,
  });

  factory PricingSummary.fromRows(Iterable<PricingRow> rows) {
    var total = 0;
    var noPrice = 0;
    var noBarcode = 0;
    var noCost = 0;
    var noStock = 0;
    for (final r in rows) {
      total++;
      if (!r.hasPrice) noPrice++;
      if (!r.hasBarcode) noBarcode++;
      if (!r.hasCost) noCost++;
      if (r.stockQuantity <= 0) noStock++;
    }
    return PricingSummary(
      total: total,
      withoutPrice: noPrice,
      withoutBarcode: noBarcode,
      withoutCost: noCost,
      withoutStock: noStock,
    );
  }

  final int total;
  final int withoutPrice;
  final int withoutBarcode;
  final int withoutCost;
  final int withoutStock;

  bool get isEmpty => total == 0;
}

/// أعلى سعر مسموح به لحقل السعر (99,999.99 ج.م) — حماية من الأخطاء المطبعية.
const int maxSellPricePiasters = 9999999;

/// تقريب السعر لأقرب 25 قرشًا (0.25 ج.م) كما هو معتاد في الصيدليات.
int roundToQuarterPound(int piasters) {
  const step = 25;
  return (piasters / step).round() * step;
}

/// أقرب سعر «جذاب» لا يقل عن [piasters]: 12.30 ← 12.50، 12.60 ← 12.75.
int ceilToQuarterPound(int piasters) {
  const step = 25;
  return (piasters / step).ceil() * step;
}
