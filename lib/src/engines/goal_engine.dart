import 'package:decimal/decimal.dart';

import '../core/money/money.dart';

/// هدف الادخار بالوزن — الفصل 19.3.
/// لا تاريخ مستهدف ولا عائد متوقع ولا نصيحة شراء — بالتصميم (مثال 15).
class GoalProgress {
  const GoalProgress({
    required this.targetGrams,
    required this.currentGrams,
    required this.remainingGrams,
    required this.progressPct,
    required this.completed,
  });

  final Decimal targetGrams;
  final Decimal currentGrams;
  final Decimal remainingGrams;
  final Decimal progressPct;
  final bool completed;
}

class GoalEngine {
  const GoalEngine();

  GoalProgress progress({
    required Decimal targetGrams,
    required Decimal currentGrams,
  }) {
    final remaining = currentGrams >= targetGrams ? zero : targetGrams - currentGrams;
    final pct = targetGrams == zero
        ? zero
        : (safeDiv(currentGrams * hundred, targetGrams) ?? zero);
    return GoalProgress(
      targetGrams: targetGrams,
      currentGrams: currentGrams,
      remainingGrams: remaining,
      progressPct: pct > hundred ? hundred : pct,
      completed: currentGrams >= targetGrams && targetGrams > zero,
    );
  }
}
