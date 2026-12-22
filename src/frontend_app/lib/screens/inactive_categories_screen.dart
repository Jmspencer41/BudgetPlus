import 'package:flutter/material.dart';

import '../ledger.dart';
import '../models.dart';
import '../theme.dart';
import 'budgets_screen.dart';

/// The temporary categories of one budget that are not running right now: ones that start later, and ones
/// that have ended. They stay out of the main list but can still be opened, edited, and logged against.
class InactiveCategoriesScreen extends StatefulWidget {
  final Ledger ledger;
  final Budget budget;

  const InactiveCategoriesScreen({super.key, required this.ledger, required this.budget});

  @override
  State<InactiveCategoriesScreen> createState() => _InactiveCategoriesScreenState();
}

class _InactiveCategoriesScreenState extends State<InactiveCategoriesScreen> {
  @override
  void initState() {
    super.initState();
    widget.ledger.addListener(_onLedger);
  }

  @override
  void dispose() {
    widget.ledger.removeListener(_onLedger);
    super.dispose();
  }

  /// The budget as it is now, or null once it has been deleted.
  Budget? get _budget {
    for (final budget in widget.ledger.budgets) {
      if (budget.id == widget.budget.id) return budget;
    }
    return null;
  }

  void _onLedger() {
    if (!mounted) return;
    if (_budget == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  void _open(Budget budget, BudgetCategory category) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryScreen(ledger: widget.ledger, budget: budget, category: category),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final budget = _budget ?? widget.budget;
    final upcoming = <BudgetCategory>[];
    final ended = <BudgetCategory>[];
    for (final category in budget.categories) {
      if (category.status == CategoryStatus.upcoming) upcoming.add(category);
      if (category.status == CategoryStatus.ended) ended.add(category);
    }
    final far = DateTime(9999);
    upcoming.sort((a, b) => (a.periodStart ?? far).compareTo(b.periodStart ?? far)); // soonest first
    ended.sort((a, b) => (b.periodEnd ?? far).compareTo(a.periodEnd ?? far)); // most recent first

    return Scaffold(
      appBar: AppBar(title: const Text('Past and upcoming')),
      body: SpaceBackground(
        child: CustomScrollView(
          slivers: [
            if (upcoming.isEmpty && ended.isEmpty)
              const SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.history,
                  message: 'Temporary categories show up here before they start and after they end.',
                ),
              ),
            if (upcoming.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SectionHeader(title: 'Upcoming')),
              SliverToBoxAdapter(
                child: GroupCard(
                  children: [for (final category in upcoming) categoryListRow(category, onTap: () => _open(budget, category))],
                ),
              ),
            ],
            if (ended.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SectionHeader(title: 'Ended')),
              SliverToBoxAdapter(
                child: GroupCard(
                  children: [for (final category in ended) categoryListRow(category, onTap: () => _open(budget, category))],
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
          ],
        ),
      ),
    );
  }
}
