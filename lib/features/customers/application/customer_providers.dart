import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../domain/customer_models.dart';

/// إشارة تغيير حساب العملاء — تُطلق بعد أي كتابة (فاتورة/سداد/تسوية).
class CustomerRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final customerRevisionProvider =
    NotifierProvider<CustomerRevisionNotifier, int>(
      CustomerRevisionNotifier.new,
    );

/// بحث شاشة العملاء + فلتر المديونين.
class CustomersQuery {
  const CustomersQuery({
    this.search = '',
    this.onlyDebtors = false,
    this.includeInactive = false,
  });

  final String search;
  final bool onlyDebtors;
  final bool includeInactive;

  CustomersQuery copyWith({
    String? search,
    bool? onlyDebtors,
    bool? includeInactive,
  }) => CustomersQuery(
    search: search ?? this.search,
    onlyDebtors: onlyDebtors ?? this.onlyDebtors,
    includeInactive: includeInactive ?? this.includeInactive,
  );
}

class CustomersQueryNotifier extends Notifier<CustomersQuery> {
  @override
  CustomersQuery build() => const CustomersQuery();

  void setSearch(String v) => state = state.copyWith(search: v.trim());
  void toggleDebtors() =>
      state = state.copyWith(onlyDebtors: !state.onlyDebtors);
  void toggleInactive() =>
      state = state.copyWith(includeInactive: !state.includeInactive);
}

final customersQueryProvider =
    NotifierProvider<CustomersQueryNotifier, CustomersQuery>(
      CustomersQueryNotifier.new,
    );

/// قائمة العملاء مع الأرصدة.
final customersListProvider = FutureProvider<List<Customer>>((ref) async {
  ref.watch(customerRevisionProvider);
  final q = ref.watch(customersQueryProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .getCustomers(
        search: q.search,
        onlyDebtors: q.onlyDebtors,
        includeInactive: q.includeInactive,
      );
  return rows.map(Customer.fromRow).toList(growable: false);
});

/// كل العملاء النشطين — لمنتقي العميل في الكاشير (بلا فلتر البحث).
final activeCustomersProvider = FutureProvider<List<Customer>>((ref) async {
  ref.watch(customerRevisionProvider);
  final rows = await ref
      .watch(databaseHelperProvider)
      .getCustomers(limit: 1000);
  return rows.map(Customer.fromRow).toList(growable: false);
});

/// حركات حساب عميل واحد.
final customerLedgerEntriesProvider = FutureProvider.autoDispose
    .family<List<CustomerLedgerEntry>, int>((ref, customerId) async {
      ref.watch(customerRevisionProvider);
      final rows = await ref
          .watch(databaseHelperProvider)
          .getCustomerLedgerEntries(customerId);
      return rows.map(CustomerLedgerEntry.fromRow).toList(growable: false);
    });

/// إجماليات حساب عميل واحد.
final customerLedgerTotalsProvider = FutureProvider.autoDispose
    .family<CustomerLedger, int>((ref, customerId) async {
      ref.watch(customerRevisionProvider);
      final map = await ref
          .watch(databaseHelperProvider)
          .getCustomerLedger(customerId);
      return CustomerLedger.fromMap(map);
    });
