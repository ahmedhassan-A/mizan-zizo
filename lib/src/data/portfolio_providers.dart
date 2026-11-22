import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:decimal/decimal.dart';

import 'auth_state.dart';
import 'portfolio_db.dart';

/// قاعدة المحفظة المحلية؛ تُستبدل بمزامنة سوبا بيز بعد قرار المالك.
final portfolioDbProvider = FutureProvider<PortfolioDb>(
    (ref) => PortfolioDb.open(ownerId: ref.watch(currentOwnerProvider)));

/// حيازات المحفظة الحية من القاعدة المحلية.
class BagsController extends AsyncNotifier<List<Bag>> {
  @override
  Future<List<Bag>> build() async {
    final db = await ref.watch(portfolioDbProvider.future);
    return db.loadAll();
  }

  Future<void> _refresh() async {
    final db = await ref.read(portfolioDbProvider.future);
    state = AsyncData(db.loadAll());
  }

  Future<void> upsert(Bag bag) async {
    final db = await ref.read(portfolioDbProvider.future);
    db.upsert(bag);
    await _refresh();
  }

  /// حذف ناعم: يحذف فورًا ويعيد نفس القطعة عند «تراجع» (7.4 تفاعلات).
  Future<Bag?> remove(String id) async {
    final db = await ref.read(portfolioDbProvider.future);
    final old = db.loadAll().where((b) => b.id == id).firstOrNull;
    if (old == null) return null;
    db.remove(id);
    await _refresh();
    return old;
  }

  Future<void> restore(Bag bag) => upsert(bag);
}

final bagsProvider = AsyncNotifierProvider<BagsController, List<Bag>>(BagsController.new);

/// أهداف الادخار (19.3).
class GoalsController extends AsyncNotifier<List<Goal>> {
  @override
  Future<List<Goal>> build() async {
    final db = await ref.watch(portfolioDbProvider.future);
    return db.loadGoals();
  }

  Future<void> _refresh() async {
    final db = await ref.read(portfolioDbProvider.future);
    state = AsyncData(db.loadGoals());
  }

  Future<void> upsert(Goal goal) async {
    final db = await ref.read(portfolioDbProvider.future);
    db.upsertGoal(goal);
    await _refresh();
  }

  Future<Goal?> remove(String id) async {
    final db = await ref.read(portfolioDbProvider.future);
    final old = db.loadGoals().where((g) => g.id == id).firstOrNull;
    if (old == null) return null;
    db.removeGoal(id);
    await _refresh();
    return old;
  }

  Future<void> restore(Goal goal) => upsert(goal);
}

final goalsProvider = AsyncNotifierProvider<GoalsController, List<Goal>>(GoalsController.new);

/// عمليات البيع المسجلة (19.7).
class SalesController extends AsyncNotifier<List<Sale>> {
  @override
  Future<List<Sale>> build() async {
    final db = await ref.watch(portfolioDbProvider.future);
    return db.loadSales();
  }

  /// تسجيل بيع ذري: العملية + تحديث/حذف القطعة في معاملة واحدة،
  /// ثم تحديث القائمتين معًا.
  Future<void> applySale(Sale sale, {Decimal? remainingGrams}) async {
    final db = await ref.read(portfolioDbProvider.future);
    db.applySale(sale, remainingGrams: remainingGrams);
    state = AsyncData(db.loadSales());
    ref.invalidate(bagsProvider);
  }
}

final salesProvider = AsyncNotifierProvider<SalesController, List<Sale>>(SalesController.new);
