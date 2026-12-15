import 'package:flutter/material.dart';

import '../dialogs.dart';
import '../format.dart';
import '../ledger.dart';
import '../models.dart';
import '../theme.dart';

class CategoryHistoryScreen extends StatefulWidget {
  final Ledger ledger;
  final BudgetCategory category;

  const CategoryHistoryScreen({super.key, required this.ledger, required this.category});

  @override
  State<CategoryHistoryScreen> createState() => _CategoryHistoryScreenState();
}

class _CategoryHistoryScreenState extends State<CategoryHistoryScreen> {
  static const _pageSize = 12;
  static const _maxPeriods = 60;

  int _count = _pageSize;
  late Future<List<PeriodSummary>> _future;

  @override
  void initState() {
    super.initState();
    widget.ledger.addListener(_onLedger);
    _future = widget.ledger.loadHistory(widget.category.id, periods: _count);
  }

  @override
  void dispose() {
    widget.ledger.removeListener(_onLedger);
    super.dispose();
  }

  /// An expense was edited or deleted somewhere: the totals may have changed.
  void _onLedger() {
    if (!mounted) return;
    setState(() {
      _future = widget.ledger.loadHistory(widget.category.id, periods: _count);
    });
  }

  void _showMore() {
    setState(() {
      _count = _count + _pageSize > _maxPeriods ? _maxPeriods : _count + _pageSize;
      _future = widget.ledger.loadHistory(widget.category.id, periods: _count);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.category.name} history')),
      body: SpaceBackground(
        child: FutureBuilder<List<PeriodSummary>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return const EmptyNote('Could not load history. Check that the server is running.');
            }
            final history = snapshot.data ?? [];
            if (history.isEmpty) {
              return const EmptyNote('History is available when the app is connected to the server.');
            }
            return _HistoryList(
              ledger: widget.ledger,
              category: widget.category,
              history: history,
              canShowMore: history.length == _count && _count < _maxPeriods,
              onShowMore: _showMore,
            );
          },
        ),
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  final Ledger ledger;
  final BudgetCategory category;
  final List<PeriodSummary> history;
  final bool canShowMore;
  final VoidCallback onShowMore;

  const _HistoryList({
    required this.ledger,
    required this.category,
    required this.history,
    required this.canShowMore,
    required this.onShowMore,
  });

  @override
  Widget build(BuildContext context) {
    var overCount = 0;
    var totalSpent = 0.0;
    for (final period in history) {
      if (period.isOver) overCount++;
      totalSpent += period.spent;
    }
    final average = totalSpent / history.length;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(Space.l + 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatBlock(
                    label: 'Average',
                    value: money(average),
                    detail: 'per period',
                  ),
                  StatBlock(
                    label: 'Over the limit',
                    value: '$overCount of ${history.length}',
                    detail: 'periods',
                    color: overCount > 0 ? AppColors.rust : AppColors.moss,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SectionHeader(title: 'Periods')),
        SliverToBoxAdapter(
          child: GroupCard(
            dividerIndent: Space.l,
            children: [
              for (var index = 0; index < history.length; index++)
                PeriodRow(
                  period: history[index],
                  isCurrent: index == 0,
                  ledger: ledger,
                  category: category,
                ),
            ],
          ),
        ),
        if (canShowMore)
          SliverToBoxAdapter(
            child: Center(
              child: TextButton(onPressed: onShowMore, child: const Text('Show more')),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
      ],
    );
  }
}

/// One period's summary. Tapping it opens that period's transactions when [ledger] and [category] are given.
class PeriodRow extends StatelessWidget {
  final PeriodSummary period;
  final bool isCurrent;
  final Ledger? ledger;
  final BudgetCategory? category;

  const PeriodRow({
    super.key,
    required this.period,
    required this.isCurrent,
    this.ledger,
    this.category,
  });

  @override
  Widget build(BuildContext context) {
    final color = spendColor(period.spent, period.limit);
    final ledger = this.ledger;
    final category = this.category;
    final tappable = ledger != null && category != null;
    final status = period.isOver ? 'Over by ${money(-period.remaining)}' : '${money(period.remaining)} left';
    return ListRow(
      title: periodRange(period.start, period.end),
      subtitle: isCurrent ? 'Current · $status' : status,
      subtitleColor: period.isOver ? AppColors.rust : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AmountText(
            money(period.spent),
            detail: 'of ${money(period.limit)}',
            color: period.isOver ? AppColors.rust : AppColors.ink,
          ),
          if (tappable)
            const Padding(
              padding: EdgeInsets.only(left: Space.xs),
              child: Icon(Icons.chevron_right, size: 20, color: AppColors.inkFade),
            ),
        ],
      ),
      below: FillBar(fraction: period.fraction, color: color),
      onTap: tappable
          ? () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PeriodDetailScreen(ledger: ledger, category: category, period: period),
                ),
              )
          : null,
    );
  }
}

/// The transactions inside one period, fetched with the from/to filter.
class PeriodDetailScreen extends StatefulWidget {
  final Ledger ledger;
  final BudgetCategory category;
  final PeriodSummary period;

  const PeriodDetailScreen({
    super.key,
    required this.ledger,
    required this.category,
    required this.period,
  });

  @override
  State<PeriodDetailScreen> createState() => _PeriodDetailScreenState();
}

class _PeriodDetailScreenState extends State<PeriodDetailScreen> {
  late Future<List<Expense>> _future;

  @override
  void initState() {
    super.initState();
    widget.ledger.addListener(_onLedger);
    _load();
  }

  @override
  void dispose() {
    widget.ledger.removeListener(_onLedger);
    super.dispose();
  }

  void _load() {
    _future = widget.ledger.loadExpenses(
      widget.category.id,
      from: widget.period.start,
      to: widget.period.end,
    );
  }

  /// An edit or delete finished: fetch this period's list again.
  void _onLedger() {
    if (!mounted) return;
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final period = widget.period;
    final color = spendColor(period.spent, period.limit);
    final budget = widget.ledger.budgetForCategory(widget.category.id);
    final canEdit = budget != null && widget.ledger.canEdit(budget);
    return Scaffold(
      appBar: AppBar(title: Text(widget.category.name)),
      body: SpaceBackground(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: GlassCard(
                tint: period.isOver ? AppColors.rust : null,
                child: Padding(
                  padding: const EdgeInsets.all(Space.l + 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Overline(periodRange(period.start, period.end)),
                      const SizedBox(height: Space.s),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            money(period.spent),
                            style: ledgerNumber(
                              size: 30,
                              weight: FontWeight.w700,
                              color: period.isOver ? AppColors.rust : AppColors.ink,
                            ),
                          ),
                          const SizedBox(width: Space.s),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              'of ${money(period.limit)}',
                              style: ledgerNumber(size: 14, weight: FontWeight.w500, color: AppColors.inkFade),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.m),
                      FillBar(fraction: period.fraction, color: color, height: 8),
                      const SizedBox(height: Space.s),
                      Text(
                        period.isOver ? 'Over by ${money(-period.remaining)}' : '${money(period.remaining)} left',
                        style: TextStyle(color: period.isOver ? AppColors.rust : AppColors.inkFade, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SectionHeader(title: 'Transactions')),
            SliverToBoxAdapter(
              child: FutureBuilder<List<Expense>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const EmptyNote('Could not load transactions.');
                  }
                  if (!snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(Space.l),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final expenses = [...snapshot.data!]..sort((a, b) => b.date.compareTo(a.date));
                  if (expenses.isEmpty) {
                    return const EmptyState(
                      icon: Icons.receipt_long_outlined,
                      message: 'No transactions in this period.',
                    );
                  }
                  return GroupCard(
                    children: [
                      for (final expense in expenses)
                        ListRow(
                          leading: expenseBadge(expense, category: widget.category),
                          title: expense.headline,
                          subtitle: expense.merchant == null
                              ? dateShort(expense.date)
                              : '${expense.label} · ${dateShort(expense.date)}',
                          trailing: AmountText(money(expense.amount)),
                          onTap: canEdit
                              ? () => editExpense(
                                    context,
                                    ledger: widget.ledger,
                                    budget: budget!, // canEdit is only true when the budget was found
                                    categoryId: widget.category.id,
                                    expense: expense,
                                  )
                              : null,
                        ),
                    ],
                  );
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
          ],
        ),
      ),
    );
  }
}
