import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'portfolio_db.dart';

/// قاعدة المحفظة المحلية؛ تُستبدل بمزامنة سوبا بيز بعد قرار المالك.
final portfolioDbProvider = FutureProvider<PortfolioDb>((ref) => PortfolioDb.open());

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
