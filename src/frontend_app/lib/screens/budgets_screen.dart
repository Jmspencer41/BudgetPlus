import 'package:flutter/material.dart';

import '../dialogs.dart';
import '../format.dart';
import '../ledger.dart';
import '../models.dart';
import '../theme.dart';
import 'category_history_screen.dart';
import 'income_screen.dart';
import 'inactive_categories_screen.dart';

/// One category in a list: icon, name, its schedule or dates, and spent of limit. A category that is not
/// running (temporary and upcoming or ended) is dimmed.
Widget categoryListRow(BudgetCategory category, {required VoidCallback onTap}) {
  final isGoal = category.kind == CategoryKind.goal;
  final Color color;
  if (!category.isActive) {
    color = AppColors.inkFade;
  } else if (isGoal) {
    color = AppColors.violet;
  } else {
    color = spendColor(category.current, category.target);
  }
  final detail = [
    category.scheduleLabel,
    ?category.statusNote,
    if (category.limitReached) 'Limit reached',
  ].join(' · ');
  return ListRow(
    leading: categoryBadge(category),
    title: category.name,
    subtitle: detail,
    trailing: AmountText(
      money(category.current),
      detail: 'of ${money(category.target)}',
      color: category.isOver ? AppColors.rust : AppColors.ink,
    ),
    below: FillBar(fraction: category.fraction, color: color),
    onTap: onTap,
  );
}

class BudgetsScreen extends StatelessWidget {
  final Ledger ledger;

  const BudgetsScreen({super.key, required this.ledger});

  Future<void> _create(BuildContext context) async {
    final budget = await showCreateBudgetDialog(context, ownerName: ledger.ownerLabel);
    if (budget != null) ledger.addBudget(budget);
  }

  void _open(BuildContext context, Budget budget) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => BudgetDetailScreen(ledger: ledger, budget: budget)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final budgets = ledger.budgets;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: PageHeader(
            title: 'Budgets',
            subtitle: 'Shared with the people you live with',
            actions: [
              CircleAction(
                key: const Key('add-budget'),
                icon: Icons.add,
                tooltip: 'New budget',
                onTap: () => _create(context),
              ),
            ],
          ),
        ),
        if (budgets.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: Space.s),
              child: EmptyState(
                icon: Icons.account_balance_wallet_outlined,
                message: 'A budget holds categories, each one a spending limit or a savings goal. '
                    'Create one to get started.',
                actionLabel: 'Create budget',
                onAction: () => _create(context),
              ),
            ),
          ),
        SliverList.builder(
          itemCount: budgets.length,
          itemBuilder: (context, index) => _BudgetCard(
            budget: budgets[index],
            onTap: () => _open(context, budgets[index]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
      ],
    );
  }
}

class _BudgetCard extends StatelessWidget {
  final Budget budget;
  final VoidCallback onTap;

  const _BudgetCard({required this.budget, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final spent = budget.totalSpent;
    final limit = budget.totalLimit;
    final isOver = spent > limit && limit > 0;
    final color = spendColor(spent, limit);
    final categoryCount = budget.categories.length;
    final peopleCount = budget.members.length;
    return GlassCard(
      tint: isOver ? AppColors.rust : null,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Space.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(icon: Icons.account_balance_wallet_outlined, color: colorFor(budget.name), size: 42),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        budget.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5, color: AppColors.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${categoryCount == 1 ? '1 category' : '$categoryCount categories'} · '
                        '${peopleCount == 1 ? '1 person' : '$peopleCount people'}',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.inkFade),
                      ),
                    ],
                  ),
                ),
                AvatarStack(names: [for (final member in budget.members) member.name]),
              ],
            ),
            const SizedBox(height: Space.l),
            if (limit <= 0)
              const Text('No spending limits yet', style: TextStyle(fontSize: 13, color: AppColors.inkFade))
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(money(spent), style: ledgerNumber(size: 18, color: isOver ? AppColors.rust : AppColors.ink)),
                  const SizedBox(width: Space.xs + 2),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      'of ${money(limit)}',
                      style: ledgerNumber(size: 13, weight: FontWeight.w500, color: AppColors.inkFade),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    isOver ? 'Over by ${money(spent - limit)}' : '${money(limit - spent)} left',
                    style: TextStyle(fontSize: 12.5, color: isOver ? AppColors.rust : AppColors.inkFade),
                  ),
                ],
              ),
              const SizedBox(height: Space.s),
              FillBar(fraction: spent / limit, color: color),
            ],
          ],
        ),
      ),
    );
  }
}

class BudgetDetailScreen extends StatefulWidget {
  final Ledger ledger;
  final Budget budget;

  const BudgetDetailScreen({super.key, required this.ledger, required this.budget});

  @override
  State<BudgetDetailScreen> createState() => _BudgetDetailScreenState();
}

class _BudgetDetailScreenState extends State<BudgetDetailScreen> {
  Ledger get ledger => widget.ledger;
  Budget get budget {
    for (final candidate in ledger.budgets) {
      if (candidate.id == widget.budget.id) return candidate;
    }
    return widget.budget;
  }

  bool get _budgetExists {
    for (final candidate in ledger.budgets) {
      if (candidate.id == widget.budget.id) return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    ledger.addListener(_onLedger);
  }

  @override
  void dispose() {
    ledger.removeListener(_onLedger);
    super.dispose();
  }

  void _onLedger() {
    if (!mounted) return;
    if (!_budgetExists) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  Future<void> _addCategory() async {
    final category = await showCategoryDialog(context, allowTemporary: ledger.supportsTemporaryCategories);
    if (category == null) return;
    ledger.addCategory(budget.id, category);
    final start = category.anchorDate;
    if (category.isTemporary && start != null && start.isAfter(DateTime.now()) && mounted) {
      // It starts later, so it will not be in the main list yet. Say where it went.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${category.name} starts ${dateShort(start)}. Find it under Past and upcoming until then.')),
      );
    }
  }

  void _openInactive() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InactiveCategoriesScreen(ledger: ledger, budget: budget),
      ),
    );
  }

  Future<void> _addMember() async {
    final member = await showAddMemberDialog(context, budget);
    if (member != null) ledger.addMember(budget.id, member);
  }

  Future<void> _removeMember(Member member) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove person',
      message: 'Remove ${member.name} from ${budget.name}? They will lose access to it.',
      confirmLabel: 'Remove',
    );
    if (confirmed) ledger.removeMember(budget.id, member);
  }

  Future<void> _addIncome() async {
    final source = await showIncomeDialog(context, budgets: ledger.budgets, lockedBudget: budget);
    if (source != null) ledger.addIncome(source);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete budget',
      message: 'Delete ${budget.name}? Its categories, expenses, and income will be removed too.',
    );
    if (confirmed) ledger.deleteBudget(budget.id);
  }

  void _openCategory(BudgetCategory category) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryScreen(ledger: ledger, budget: budget, category: category),
      ),
    );
  }

  Widget _summary() {
    final now = DateTime.now();
    final spent = budget.totalSpent;
    final limit = budget.totalLimit;
    final fraction = limit > 0 ? spent / limit : 0.0;
    final color = spendColor(spent, limit);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(Space.l + 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProgressRing(
                  fraction: fraction,
                  color: color,
                  size: 84,
                  stroke: 8,
                  child: Text(
                    limit > 0 ? '${(fraction * 100).round()}%' : '0%',
                    style: ledgerNumber(size: 16, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: Space.l + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Overline('Spent against limits'),
                      const SizedBox(height: Space.xs + 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          money(spent),
                          style: ledgerNumber(
                            size: 30,
                            weight: FontWeight.w700,
                            color: spent > limit && limit > 0 ? AppColors.rust : AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        limit > 0 ? 'of ${money(limit)} this period' : 'No spending limits yet',
                        style: const TextStyle(fontSize: 13, color: AppColors.inkFade),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.l + 4),
            const Hairline(),
            const SizedBox(height: Space.l),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatBlock(
                  label: 'This month',
                  value: money(budget.spentDuring(now)),
                  detail: 'spent',
                ),
                StatBlock(
                  label: 'Income',
                  value: money(ledger.receivedIncomeFor(budget.id, now)),
                  detail: 'received so far',
                  color: AppColors.moss,
                ),
                StatBlock(
                  label: 'Expected',
                  value: money(ledger.expectedIncomeFor(budget.id, now)),
                  detail: 'income this month',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryRow(BudgetCategory category) => categoryListRow(category, onTap: () => _openCategory(category));

  @override
  Widget build(BuildContext context) {
    final sources = ledger.incomeFor(budget.id);
    final canEdit = ledger.canEdit(budget);
    final running = [for (final category in budget.categories) if (category.isActive) category];
    final notRunning = budget.categories.length - running.length; // temporary ones that are upcoming or ended
    return Scaffold(
      appBar: AppBar(
        title: Text(budget.name),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: 'Delete budget',
              onPressed: _confirmDelete,
              icon: const Icon(Icons.delete_outline, color: AppColors.inkFade),
            ),
          const SizedBox(width: Space.xs),
        ],
      ),
      body: SpaceBackground(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _summary()),
            SliverToBoxAdapter(
              child: SectionHeader(
                title: 'Categories',
                onAdd: canEdit ? _addCategory : null,
                addKey: const Key('add-category'),
              ),
            ),
            if (budget.categories.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.category_outlined,
                  message: 'Add a recurring limit, like Groceries, a savings goal, or a temporary category '
                      'for a set of dates. Then log what you spend against it.',
                  actionLabel: canEdit ? 'Add category' : null,
                  onAction: canEdit ? _addCategory : null,
                ),
              )
            else
              SliverToBoxAdapter(
                child: GroupCard(
                  children: [
                    for (final category in running) _categoryRow(category),
                    if (notRunning > 0)
                      ListRow(
                        key: const Key('past-and-upcoming'),
                        leading: const IconBadge(icon: Icons.history, color: AppColors.inkFade),
                        title: 'Past and upcoming',
                        subtitle: 'Temporary categories that are not running now',
                        trailing: Text('$notRunning', style: ledgerNumber(size: 15, color: AppColors.inkFade)),
                        onTap: _openInactive,
                      ),
                  ],
                ),
              ),
            SliverToBoxAdapter(
              child: SectionHeader(
                title: 'People',
                onAdd: canEdit ? _addMember : null,
                addKey: const Key('add-member'),
              ),
            ),
            SliverToBoxAdapter(
              child: GroupCard(
                children: [
                  for (final member in budget.members)
                    ListRow(
                      leading: LetterBadge(name: member.name, circle: true),
                      title: member.name,
                      subtitle: member.email,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RoleBadge(role: member.role),
                          if (canEdit && member.role != BudgetRole.owner)
                            RowAction(
                              icon: Icons.close,
                              tooltip: 'Remove',
                              onTap: () => _removeMember(member),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: SectionHeader(
                title: 'Income',
                onAdd: canEdit ? _addIncome : null,
                addKey: const Key('add-budget-income'),
              ),
            ),
            if (sources.isEmpty)
              const SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.payments_outlined,
                  message: 'Paychecks and side income that go to this budget show up here.',
                ),
              )
            else
              SliverToBoxAdapter(
                child: GroupCard(
                  children: [
                    for (final source in sources)
                      IncomeRow(ledger: ledger, source: source, budgetName: budget.name, showBudget: false),
                  ],
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
          ],
        ),
      ),
    );
  }
}

class CategoryScreen extends StatefulWidget {
  final Ledger ledger;
  final Budget budget;
  final BudgetCategory category;

  const CategoryScreen({
    super.key,
    required this.ledger,
    required this.budget,
    required this.category,
  });

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  static const _pastPeriodsShown = 3;
  Future<List<PeriodSummary>>? _pastFuture;

  @override
  void initState() {
    super.initState();
    widget.ledger.addListener(_onLedger);
    _loadPast();
  }

  @override
  void dispose() {
    widget.ledger.removeListener(_onLedger);
    super.dispose();
  }

  BudgetCategory? get _currentCategory {
    for (final budget in widget.ledger.budgets) {
      if (budget.id != widget.budget.id) continue;
      for (final category in budget.categories) {
        if (category.id == widget.category.id) return category;
      }
    }
    return null;
  }

  /// The budget as it is now, so an edit's category list is never stale.
  Budget get _budget => widget.ledger.budgetForCategory(widget.category.id) ?? widget.budget;

  void _onLedger() {
    if (!mounted) return;
    if (_currentCategory == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(_loadPast);
  }

  void _loadPast() {
    final category = _currentCategory ?? widget.category;
    if (!category.hasHistory) {
      _pastFuture = null;
      return;
    }
    _pastFuture = widget.ledger.loadHistory(category.id, periods: _pastPeriodsShown + 1);
  }

  void _openHistory() {
    final category = _currentCategory ?? widget.category;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryHistoryScreen(ledger: widget.ledger, category: category),
      ),
    );
  }

  Future<void> _addExpense() async {
    final merchants = await widget.ledger.loadMerchants(widget.budget.id); // suggestions for "Where was it from"
    if (!mounted) return; // the screen closed while the list loaded
    final category = _currentCategory ?? widget.category;
    final expense = await showExpenseDialog(
      context,
      merchants: merchants,
      initialDate: category.suggestedExpenseDate(DateTime.now()), // inside the dates when it is not running today
    );
    if (expense == null || !mounted) return;
    final ok = await confirmExpenseDate(context, category, expense.date); // warns when it would not count
    if (!ok || !mounted) return;
    widget.ledger.addExpense(widget.budget.id, widget.category.id, expense);
  }

  Future<void> _edit() async {
    final category = _currentCategory ?? widget.category;
    final updated = await showCategoryDialog(
      context,
      existing: category,
      allowTemporary: widget.ledger.supportsTemporaryCategories,
    );
    if (updated != null) widget.ledger.updateCategory(widget.budget.id, updated);
  }

  Future<void> _delete() async {
    final category = _currentCategory ?? widget.category;
    final count = category.expenses.length;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete category',
      message: count == 0
          ? 'Delete ${category.name}?'
          : 'Delete ${category.name}? Everything logged in it will be deleted too. This cannot be undone.',
    );
    if (confirmed) widget.ledger.removeCategory(widget.budget.id, category.id);
  }

  Widget _summary(BudgetCategory category) {
    final isGoal = category.kind == CategoryKind.goal;
    final color = isGoal ? AppColors.violet : spendColor(category.current, category.target);
    String status;
    if (isGoal) {
      status = category.remaining <= 0 ? 'Goal reached' : '${money(category.remaining)} left to save';
    } else if (category.isOver) {
      status = 'Over by ${money(-category.remaining)}';
    } else if (category.limitReached) {
      status = 'Limit reached';
    } else {
      status = '${money(category.remaining)} left';
    }
    final note = category.statusNote; // "Starts Oct 1" or "Ended Dec 31" when it is not running
    if (note != null) status = '$note · $status';
    return GlassCard(
      tint: category.isOver ? AppColors.rust : null,
      child: Padding(
        padding: const EdgeInsets.all(Space.l + 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                categoryBadge(category, size: 44),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Overline(isGoal ? 'Saved so far' : (category.isTemporary ? 'Spent in this window' : 'Spent this period')),
                      const SizedBox(height: 2),
                      Text(
                        isGoal
                            ? 'Savings goal'
                            : (category.isTemporary ? category.scheduleLabel : (category.periodLabel ?? category.frequency.label)),
                        style: const TextStyle(fontSize: 12.5, color: AppColors.inkFade),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.l),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      money(category.current),
                      style: ledgerNumber(
                        size: 34,
                        weight: FontWeight.w700,
                        color: category.isOver ? AppColors.rust : AppColors.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Space.s),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'of ${money(category.target)}',
                    style: ledgerNumber(size: 14, weight: FontWeight.w500, color: AppColors.inkFade),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.m),
            FillBar(fraction: category.fraction, color: color, height: 8),
            const SizedBox(height: Space.s),
            Text(
              status,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: category.isOver
                    ? AppColors.rust
                    : (category.limitReached ? AppColors.gold : AppColors.inkFade),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final category = _currentCategory ?? widget.category;
    final budget = _budget;
    final canEdit = widget.ledger.canEdit(budget);
    final isGoal = category.kind == CategoryKind.goal;
    final expenses = [...category.periodExpenses]..sort((a, b) => b.date.compareTo(a.date));
    return Scaffold(
      appBar: AppBar(
        title: Text(category.name),
        actions: [
          if (canEdit) ...[
            IconButton(
              key: const Key('edit-category'),
              tooltip: 'Edit category',
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined, color: AppColors.inkFade),
            ),
            IconButton(
              tooltip: 'Delete category',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline, color: AppColors.inkFade),
            ),
          ],
          const SizedBox(width: Space.xs),
        ],
      ),
      body: SpaceBackground(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _summary(category)),
            SliverToBoxAdapter(
              child: SectionHeader(
                title: isGoal
                    ? 'Contributions'
                    : (category.isTemporary ? 'Expenses in this window' : (category.hasPeriod ? 'Expenses this period' : 'Expenses')),
                onAdd: canEdit ? _addExpense : null,
                addKey: const Key('add-expense'),
              ),
            ),
            if (expenses.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: isGoal ? Icons.savings_outlined : Icons.receipt_long_outlined,
                  message: isGoal
                      ? 'Nothing saved yet. Add an amount and it counts toward the goal.'
                      : (category.isTemporary
                          ? 'Nothing spent yet. Expenses dated inside its dates count against the limit.'
                          : 'Nothing spent yet. Add an expense and it counts against the limit.'),
                ),
              )
            else
              SliverToBoxAdapter(
                child: GroupCard(
                  children: [
                    for (final expense in expenses)
                      ListRow(
                        leading: expenseBadge(expense, category: category),
                        title: expense.headline,
                        subtitle: expense.merchant == null
                            ? dateShort(expense.date)
                            : '${expense.label} · ${dateShort(expense.date)}',
                        trailing: AmountText(money(expense.amount)),
                        onTap: canEdit
                            ? () => editExpense(
                                  context,
                                  ledger: widget.ledger,
                                  budget: budget,
                                  categoryId: category.id,
                                  expense: expense,
                                )
                            : null,
                      ),
                  ],
                ),
              ),
            if (canEdit && expenses.isNotEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: Space.xs),
                  child: EmptyNote('Tap an entry to change it, move it to another category, or delete it.'),
                ),
              ),
            if (_pastFuture != null) ...[
              const SliverToBoxAdapter(child: SectionHeader(title: 'Past periods')),
              SliverToBoxAdapter(
                child: FutureBuilder<List<PeriodSummary>>(
                  future: _pastFuture,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const EmptyNote('Could not load past periods.');
                    }
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(Space.l),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final history = snapshot.data!;
                    final past = history.length > 1 ? history.sublist(1) : <PeriodSummary>[];
                    if (past.isEmpty) {
                      return const EmptyNote('No past periods yet. This is the first one.');
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GroupCard(
                          dividerIndent: Space.l,
                          children: [
                            for (final period in past)
                              PeriodRow(period: period, isCurrent: false, ledger: widget.ledger, category: category),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: Space.s),
                          child: TextButton(onPressed: _openHistory, child: const Text('See all history')),
                        ),
                      ],
                    );
                  },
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
