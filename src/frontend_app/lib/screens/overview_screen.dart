import 'package:flutter/material.dart';

import '../dialogs.dart';
import '../format.dart';
import '../ledger.dart';
import '../models.dart';
import '../theme.dart';
import 'settings_screen.dart';

class OverviewScreen extends StatelessWidget {
  final Ledger ledger;

  /// How many of this month's expenses the Overview lists. The rest are in each category.
  static const _recentShown = 10;

  const OverviewScreen({super.key, required this.ledger});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final income = ledger.receivedIncomeDuring(now); // only paydays that already happened
    final expectedIncome = ledger.expectedIncomeDuring(now);
    final spent = ledger.spentDuring(now);
    final spending = <_SpendLine>[];
    final overLimit = <_CategoryLine>[];
    for (final budget in ledger.budgets) {
      for (final category in budget.categories) {
        if (category.isOver && category.isActive) overLimit.add(_CategoryLine(budget, category)); // an ended one is not "over" any more
        for (final expense in category.expenses) {
          if (category.kind != CategoryKind.goal && sameMonth(expense.date, now)) { // every limit counts, savings goals do not
            spending.add(_SpendLine(budget, category, expense));
          }
        }
      }
    }
    spending.sort((a, b) => b.expense.date.compareTo(a.expense.date));
    final shown = spending.length > _recentShown ? spending.sublist(0, _recentShown) : spending;
    final manyBudgets = ledger.budgets.length > 1;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: PageHeader(
            title: 'This month',
            subtitle: monthYear(now),
            actions: [_AccountMenu(ledger: ledger)],
          ),
        ),
        SliverToBoxAdapter(
          child: _SummaryCard(
            income: income,
            expectedIncome: expectedIncome,
            spent: spent,
            expenseCount: spending.length,
            overCount: overLimit.length,
          ),
        ),
        if (overLimit.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SectionHeader(title: 'Over the limit')),
          SliverToBoxAdapter(
            child: GroupCard(
              tint: AppColors.rust,
              children: [
                for (final line in overLimit)
                  ListRow(
                    leading: categoryBadge(line.category),
                    title: line.category.name,
                    subtitle: manyBudgets ? line.budget.name : line.category.periodLabel,
                    trailing: AmountText(
                      'Over ${money(-line.category.remaining)}',
                      detail: '${money(line.category.current)} of ${money(line.category.target)}',
                      color: AppColors.rust,
                    ),
                  ),
              ],
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Recent spending',
            trailing: spending.isEmpty ? null : '${spending.length} this month',
          ),
        ),
        if (spending.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              message: 'No expenses this month yet. Open a budget, pick a category, and add one.',
            ),
          )
        else
          SliverToBoxAdapter(
            child: GroupCard(
              children: [
                for (final line in shown)
                  ListRow(
                    leading: expenseBadge(line.expense, category: line.category),
                    title: line.expense.headline,
                    subtitle: [
                      if (line.expense.merchant != null) line.expense.label,
                      line.category.name,
                      if (manyBudgets) line.budget.name,
                      dateShort(line.expense.date),
                    ].join(' · '),
                    trailing: AmountText(money(line.expense.amount)),
                    onTap: ledger.canEdit(line.budget)
                        ? () => editExpense(
                              context,
                              ledger: ledger,
                              budget: line.budget,
                              categoryId: line.category.id,
                              expense: line.expense,
                            )
                        : null,
                  ),
              ],
            ),
          ),
        if (spending.length > shown.length)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: EmptyNote('Showing the $_recentShown most recent. Open a category to see the rest.'),
            ),
          ),
        const SliverToBoxAdapter(child: SectionHeader(title: 'Income')),
        if (ledger.incomes.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.payments_outlined,
              message: 'Add a paycheck or a side hustle from the Income tab.',
            ),
          )
        else
          SliverToBoxAdapter(
            child: GroupCard(
              children: [
                for (final source in ledger.incomes) _incomeRow(source, now, manyBudgets),
              ],
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
      ],
    );
  }

  Widget _incomeRow(IncomeSource source, DateTime now, bool manyBudgets) {
    final isPaycheck = source.kind.isAutomatic;
    final nextPay = source.upcomingPayDate;
    final detail = <String>[
      if (manyBudgets) _budgetName(ledger, source.budgetId),
      isPaycheck ? (source.frequency?.label ?? 'Monthly') : 'Manual',
      if (isPaycheck && nextPay != null) 'next ${dateShort(nextPay)}',
    ].join(' · ');
    return ListRow(
      leading: IconBadge(
        icon: isPaycheck ? Icons.payments_outlined : Icons.work_outline,
        color: AppColors.moss,
      ),
      title: source.name,
      subtitle: detail,
      trailing: AmountText(
        money(source.receivedDuring(now)),
        detail: isPaycheck ? 'of ${money(source.expectedDuring(now))}' : 'this month',
        color: AppColors.moss,
      ),
    );
  }
}

/// The big card at the top: what's left, a ring for how much of the income is spent, and three small numbers.
class _SummaryCard extends StatelessWidget {
  final double income;
  final double expectedIncome;
  final double spent;
  final int expenseCount;
  final int overCount;

  const _SummaryCard({
    required this.income,
    required this.expectedIncome,
    required this.spent,
    required this.expenseCount,
    required this.overCount,
  });

  @override
  Widget build(BuildContext context) {
    final left = income - spent;
    final double ringFraction;
    final String ringLabel;
    if (income > 0) {
      ringFraction = spent / income;
      ringLabel = '${(spent / income * 100).round()}%';
    } else {
      ringFraction = spent > 0 ? 1.0 : 0.0;
      ringLabel = spent > 0 ? '!' : '0%';
    }
    final ringColor = income > 0 ? spendColor(spent, income) : (spent > 0 ? AppColors.rust : AppColors.moss);

    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(Space.l + 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProgressRing(
                  fraction: ringFraction,
                  color: ringColor,
                  size: 92,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(ringLabel, style: ledgerNumber(size: 18, weight: FontWeight.w700)),
                      const Text('spent', style: TextStyle(fontSize: 11, color: AppColors.inkFade)),
                    ],
                  ),
                ),
                const SizedBox(width: Space.l + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Overline('Left this month'),
                      const SizedBox(height: Space.xs + 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          money(left),
                          style: ledgerNumber(
                            size: 34,
                            weight: FontWeight.w700,
                            color: left < 0 ? AppColors.rust : AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        left < 0 ? 'Spending is ahead of income so far' : 'of ${money(income)} received so far',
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
                  label: 'Income',
                  value: money(income),
                  detail: 'of ${money(expectedIncome)} expected',
                  color: AppColors.moss,
                ),
                StatBlock(
                  label: 'Spent',
                  value: money(spent),
                  detail: expenseCount == 1 ? '1 expense' : '$expenseCount expenses',
                ),
                StatBlock(
                  label: 'Over limit',
                  value: '$overCount',
                  detail: overCount == 0 ? 'All on track' : (overCount == 1 ? 'category' : 'categories'),
                  color: overCount == 0 ? AppColors.moss : AppColors.rust,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The initials button in the corner: who is signed in, Settings for the admin, and Sign out.
class _AccountMenu extends StatelessWidget {
  final Ledger ledger;

  const _AccountMenu({required this.ledger});

  @override
  Widget build(BuildContext context) {
    final account = ledger.account;
    final name = account?.displayName.isNotEmpty == true ? account!.displayName : 'Account';
    return PopupMenuButton<String>(
      key: const Key('account-menu'),
      tooltip: 'Account',
      offset: const Offset(0, 48),
      onSelected: (choice) {
        if (choice == 'settings') {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(ledger: ledger)));
        } else if (choice == 'signout') {
          ledger.signOut();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
              if (account != null && account.email.isNotEmpty)
                Text(account.email, style: const TextStyle(fontSize: 12, color: AppColors.inkFade)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        if (account?.isAdmin == true)
          const PopupMenuItem<String>(
            value: 'settings',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.settings_outlined, size: 20),
              title: Text('Settings'),
            ),
          ),
        const PopupMenuItem<String>(
          value: 'signout',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout, size: 20),
            title: Text('Sign out'),
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: LetterBadge(name: name, size: 40, circle: true),
      ),
    );
  }
}

class _SpendLine {
  final Budget budget;
  final BudgetCategory category;
  final Expense expense;

  const _SpendLine(this.budget, this.category, this.expense);
}

class _CategoryLine {
  final Budget budget;
  final BudgetCategory category;

  const _CategoryLine(this.budget, this.category);
}

String _budgetName(Ledger ledger, String budgetId) {
  for (final budget in ledger.budgets) {
    if (budget.id == budgetId) return budget.name;
  }
  return 'Budget';
}
