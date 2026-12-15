import 'package:flutter/material.dart';

import '../dialogs.dart';
import '../format.dart';
import '../ledger.dart';
import '../models.dart';
import '../theme.dart';

class IncomeScreen extends StatelessWidget {
  final Ledger ledger;

  const IncomeScreen({super.key, required this.ledger});

  Future<void> _add(BuildContext context) async {
    if (ledger.budgets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a budget first so this income has a home.')),
      );
      return;
    }
    final source = await showIncomeDialog(context, budgets: ledger.budgets);
    if (source != null) ledger.addIncome(source);
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: PageHeader(
            title: 'Income',
            subtitle: 'Paychecks on a schedule and money you log by hand',
            actions: [
              CircleAction(
                key: const Key('add-income'),
                icon: Icons.add,
                tooltip: 'Add income',
                onTap: () => _add(context),
              ),
            ],
          ),
        ),
        if (ledger.incomes.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: Space.s),
              child: EmptyState(
                icon: Icons.payments_outlined,
                message: 'Automatic income repeats on a schedule. Manual income, like a side hustle, '
                    'stays at zero until you log it.',
                actionLabel: 'Add income',
                onAction: () => _add(context),
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: GroupCard(
              children: [
                for (final source in ledger.incomes)
                  IncomeRow(
                    ledger: ledger,
                    source: source,
                    budgetName: _nameFor(ledger, source.budgetId),
                  ),
              ],
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
      ],
    );
  }
}

/// One paycheck or side hustle, as a row inside a GroupCard.
class IncomeRow extends StatelessWidget {
  final Ledger ledger;
  final IncomeSource source;
  final String budgetName;

  /// False on a budget's own screen, where the budget's name would just repeat.
  final bool showBudget;

  const IncomeRow({
    super.key,
    required this.ledger,
    required this.source,
    required this.budgetName,
    this.showBudget = true,
  });

  Future<void> _open(BuildContext context) async {
    if (!source.kind.isAutomatic) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SideHustleScreen(ledger: ledger, source: source),
        ),
      );
      return;
    }
    if (!_canEdit) return;
    final updated = await showIncomeDialog(
      context,
      budgets: ledger.budgets,
      existing: source,
    );
    if (updated != null) {
      ledger.updatePaycheck(
        source,
        name: updated.name,
        amount: updated.paycheckAmount,
        frequency: updated.frequency ?? PayFrequency.monthly,
        anchorDate: updated.anchorDate,
        secondPayDay: updated.secondPayDay,
      );
    }
  }

  Future<void> _log(BuildContext context) async {
    final payment = await showLogIncomeDialog(context);
    if (payment != null) ledger.logSideHustle(source.id, payment);
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete income',
      message: source.kind.isAutomatic
          ? 'Delete ${source.name}? It will stop counting toward your income.'
          : 'Delete ${source.name} and everything logged for it?',
    );
    if (confirmed) ledger.removeIncome(source.id);
  }

  bool get _canEdit {
    for (final budget in ledger.budgets) {
      if (budget.id == source.budgetId) return ledger.canEdit(budget);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isPaycheck = source.kind.isAutomatic;
    final nextPay = source.upcomingPayDate;
    final schedule = [
      if (showBudget) budgetName,
      isPaycheck ? (source.frequency?.label ?? 'Monthly') : 'Manual',
      if (isPaycheck && nextPay != null) 'next ${dateShort(nextPay)}',
    ].join(' · ');
    final monthLine = isPaycheck
        ? '${money(source.receivedDuring(now))} so far of ${money(source.expectedDuring(now))} this month'
        : '${money(source.receivedDuring(now))} logged this month';
    final amount = isPaycheck ? source.paycheckAmount : source.totalLogged;
    final canEdit = _canEdit;

    return ListRow(
      leading: IconBadge(
        icon: isPaycheck ? Icons.payments_outlined : Icons.work_outline,
        color: AppColors.moss,
      ),
      title: source.name,
      subtitle: '$schedule\n$monthLine',
      onTap: () => _open(context),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AmountText(
            money(amount),
            detail: isPaycheck ? 'each' : 'total',
            color: AppColors.moss,
          ),
          if (!isPaycheck && canEdit)
            Padding(
              padding: const EdgeInsets.only(left: Space.xs),
              child: TextButton(
                key: Key('log-${source.id}'),
                onPressed: () => _log(context),
                child: const Text('Log'),
              ),
            ),
          if (canEdit)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert, size: 20, color: AppColors.inkFade),
              onSelected: (choice) {
                if (choice == 'delete') _delete(context);
              },
              itemBuilder: (context) => const [
                PopupMenuItem<String>(
                  value: 'delete',
                  child: Text('Delete', style: TextStyle(color: AppColors.rust)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class SideHustleScreen extends StatefulWidget {
  final Ledger ledger;
  final IncomeSource source;

  const SideHustleScreen({super.key, required this.ledger, required this.source});

  @override
  State<SideHustleScreen> createState() => _SideHustleScreenState();
}

class _SideHustleScreenState extends State<SideHustleScreen> {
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

  IncomeSource? get _currentSource {
    for (final income in widget.ledger.incomes) {
      if (income.id == widget.source.id) return income;
    }
    return null;
  }

  void _onLedger() {
    if (!mounted) return;
    if (_currentSource == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  Future<void> _log() async {
    final payment = await showLogIncomeDialog(context);
    if (payment != null) widget.ledger.logSideHustle(widget.source.id, payment);
  }

  Future<void> _removePayment(IncomeSource source, IncomePayment payment) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete entry',
      message: 'Delete the ${money(payment.amount)} logged on ${dateShort(payment.date)}?',
    );
    if (confirmed) widget.ledger.removePayment(source.id, payment.id);
  }

  @override
  Widget build(BuildContext context) {
    final source = _currentSource ?? widget.source;
    final now = DateTime.now();
    final payments = [...source.payments]..sort((a, b) => b.date.compareTo(a.date));
    return Scaffold(
      appBar: AppBar(
        title: Text(source.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: Space.m),
            child: CircleAction(
              key: const Key('log-side-hustle'),
              tooltip: 'Log money',
              icon: Icons.add,
              onTap: _log,
            ),
          ),
        ],
      ),
      body: SpaceBackground(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: GlassCard(
                child: Padding(
                  padding: const EdgeInsets.all(Space.l + 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Overline('Brought in'),
                      const SizedBox(height: Space.xs + 2),
                      Text(money(source.totalLogged), style: ledgerNumber(size: 34, weight: FontWeight.w700, color: AppColors.moss)),
                      const SizedBox(height: Space.xs),
                      Text(
                        '${money(source.receivedDuring(now))} this month',
                        style: const TextStyle(color: AppColors.inkFade, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SectionHeader(title: 'Logged')),
            if (payments.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.work_outline,
                  message: 'Nothing logged yet. Add what this brought in and the total updates.',
                  actionLabel: 'Log money',
                  onAction: _log,
                ),
              )
            else
              SliverToBoxAdapter(
                child: GroupCard(
                  children: [
                    for (final payment in payments)
                      ListRow(
                        leading: const IconBadge(icon: Icons.south_west, color: AppColors.moss),
                        title: dateShort(payment.date),
                        subtitle: '${payment.date.year}',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AmountText(money(payment.amount), color: AppColors.moss),
                            RowAction(
                              icon: Icons.close,
                              tooltip: 'Delete',
                              onTap: () => _removePayment(source, payment),
                            ),
                          ],
                        ),
                      ),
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

String _nameFor(Ledger ledger, String budgetId) {
  for (final budget in ledger.budgets) {
    if (budget.id == budgetId) return budget.name;
  }
  return 'Budget';
}
