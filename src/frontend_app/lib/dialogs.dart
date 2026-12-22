import 'package:flutter/material.dart';

import 'api.dart';
import 'format.dart';
import 'ledger.dart';
import 'models.dart';
import 'theme.dart';

Future<Budget?> showCreateBudgetDialog(BuildContext context, {required String ownerName}) {
  return showDialog<Budget>(
    context: context,
    builder: (_) => _CreateBudgetDialog(ownerName: ownerName),
  );
}

class _CreateBudgetDialog extends StatefulWidget {
  final String ownerName;

  const _CreateBudgetDialog({required this.ownerName});

  @override
  State<_CreateBudgetDialog> createState() => _CreateBudgetDialogState();
}

class _CreateBudgetDialogState extends State<_CreateBudgetDialog> {
  final _nameController = TextEditingController();
  final _memberController = TextEditingController();
  final _emailController = TextEditingController();
  final _members = <Member>[];
  BudgetRole _role = BudgetRole.editor;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _memberController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _addMember() {
    final name = _memberController.text.trim();
    final email = _emailController.text.trim();
    if (name.isEmpty) return;
    if (apiBaseUrl.isNotEmpty && !email.contains('@')) {
      setState(() => _error = 'Enter the email for their account.');
      return;
    }
    final taken = name.toLowerCase() == widget.ownerName.toLowerCase() ||
        _members.any((member) => member.name.toLowerCase() == name.toLowerCase());
    if (taken) {
      setState(() => _error = '$name is already on this budget.');
      return;
    }
    setState(() {
      _error = null;
      _members.add(Member(name, _role, email: email.isEmpty ? null : email));
      _memberController.clear();
      _emailController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create budget'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('budget-name-field'),
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Budget name'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            const Text('People', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 4),
            Text(
              '${widget.ownerName} is the owner. Add anyone else who should work on this budget.',
              style: const TextStyle(fontSize: 12, color: AppColors.inkFade),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _memberController,
                    decoration: const InputDecoration(labelText: 'Name'),
                    onSubmitted: (_) => _addMember(),
                  ),
                ),
                if (apiBaseUrl.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('budget-member-email'),
                      controller: _emailController,
                      decoration: const InputDecoration(labelText: 'Email'),
                      onSubmitted: (_) => _addMember(),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                DropdownButton<BudgetRole>(
                  value: _role,
                  items: const [BudgetRole.editor, BudgetRole.viewer]
                      .map((role) => DropdownMenuItem(value: role, child: Text(role.label)))
                      .toList(),
                  onChanged: (role) => setState(() => _role = role ?? _role),
                ),
                IconButton(
                  icon: const Icon(Icons.add, color: AppColors.moss),
                  onPressed: _addMember,
                ),
              ],
            ),
            if (_members.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final member in _members)
                    Chip(
                      label: Text('${member.name} · ${member.role.label}', style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      onDeleted: () => setState(() => _members.remove(member)),
                    ),
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.rust, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              setState(() => _error = 'Give this budget a name.');
              return;
            }
            Navigator.of(context).pop(
              Budget(
                id: newId(),
                name: name,
                members: [Member(widget.ownerName, BudgetRole.owner), ..._members],
                categories: [],
              ),
            );
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}

Future<Member?> showAddMemberDialog(BuildContext context, Budget budget) {
  return showDialog<Member>(
    context: context,
    builder: (_) => _AddMemberDialog(budget: budget),
  );
}

class _AddMemberDialog extends StatefulWidget {
  final Budget budget;

  const _AddMemberDialog({required this.budget});

  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  BudgetRole _role = BudgetRole.editor;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add person'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('member-name-field'),
            controller: _nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('member-email-field'),
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<BudgetRole>(
            initialValue: _role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: const [BudgetRole.editor, BudgetRole.viewer]
                .map((role) => DropdownMenuItem(value: role, child: Text(role.label)))
                .toList(),
            onChanged: (role) => setState(() => _role = role ?? _role),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.rust, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              setState(() => _error = 'Enter a name.');
              return;
            }
            final taken = widget.budget.members.any(
              (member) => member.name.toLowerCase() == name.toLowerCase(),
            );
            if (taken) {
              setState(() => _error = '$name is already on this budget.');
              return;
            }
            Navigator.of(context).pop(Member(name, _role, email: _emailController.text.trim()));
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

/// Add a category, or edit [existing] when one is given.
/// Add a category, or edit [existing]. [allowTemporary] offers the Temporary type, which needs the server.
Future<BudgetCategory?> showCategoryDialog(BuildContext context, {BudgetCategory? existing, bool allowTemporary = false}) {
  return showDialog<BudgetCategory>(
    context: context,
    builder: (_) => _CategoryDialog(existing: existing, allowTemporary: allowTemporary),
  );
}

class _CategoryDialog extends StatefulWidget {
  final BudgetCategory? existing;
  final bool allowTemporary;

  const _CategoryDialog({this.existing, this.allowTemporary = false});

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

enum _StartMode { calendar, specific }

const _weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String _longDate(DateTime date) => '${dateShort(date)}, ${date.year}';

/// "42.50" for a text field, without a dollar sign or commas.
String _plainAmount(double amount) => amount.toStringAsFixed(2);

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late CategoryKind _kind;
  late CategoryFrequency _frequency;
  _StartMode _startMode = _StartMode.calendar;
  int _weekday = DateTime.now().weekday;
  int _dayOfMonth = DateTime.now().day;
  DateTime _specificDate = _today();

  // Temporary categories: the window of dates, and whether it comes back every year.
  DateTime _windowStart = _today();
  DateTime _windowEnd = _today().add(const Duration(days: 30)); // a temporary category always has an end date
  bool _repeats = false;

  /// Editing only. Stays false until the type, how often, or the start changes.
  /// Until then the saved anchor date is kept, so the periods and history stay exactly as they were.
  bool _scheduleChanged = false;
  String? _error;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _amountController = TextEditingController(text: existing == null ? '' : _plainAmount(existing.target));
    _kind = existing?.kind ?? CategoryKind.recurring;
    _frequency = existing?.frequency ?? CategoryFrequency.monthly;
    final anchor = existing?.anchorDate;
    if (existing != null && existing.isTemporary) {
      if (anchor != null) _windowStart = DateTime(anchor.year, anchor.month, anchor.day);
      final end = existing.endDate;
      _windowEnd = end == null ? _windowStart.add(const Duration(days: 30)) : DateTime(end.year, end.month, end.day);
      _repeats = existing.repeatsYearly;
    } else if (anchor != null) {
      _loadStartFrom(anchor);
    }
  }

  /// Fills the start options from a saved anchor date, so the dialog opens showing the current schedule.
  void _loadStartFrom(DateTime anchor) {
    final day = DateTime(anchor.year, anchor.month, anchor.day);
    final today = _today();
    _specificDate = day.isAfter(today) ? today : day; // the date pickers stop at today
    _weekday = day.weekday;
    _dayOfMonth = day.day;
    final firstOfMonth = day.day == 1;
    switch (_frequency) {
      case CategoryFrequency.monthly:
        _startMode = firstOfMonth ? _StartMode.calendar : _StartMode.specific;
      case CategoryFrequency.quarterly:
        _startMode = firstOfMonth && (day.month - 1) % 3 == 0 ? _StartMode.calendar : _StartMode.specific;
      case CategoryFrequency.semiannually:
        _startMode = firstOfMonth && (day.month == 1 || day.month == 7) ? _StartMode.calendar : _StartMode.specific;
      case CategoryFrequency.yearly:
        _startMode = firstOfMonth && day.month == 1 ? _StartMode.calendar : _StartMode.specific;
      case CategoryFrequency.daily:
      case CategoryFrequency.weekly:
      case CategoryFrequency.biweekly:
        _startMode = _StartMode.calendar;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  /// Any change to the schedule goes through here so editing knows to pick a new anchor.
  void _changeSchedule(VoidCallback change) {
    setState(() {
      change();
      _scheduleChanged = true;
    });
  }

  DateTime? _anchorDate() {
    if (_kind == CategoryKind.goal) return null;
    if (_kind == CategoryKind.temporary) return _windowStart;
    final saved = widget.existing?.anchorDate;
    if (saved != null && !_scheduleChanged) return saved;
    final today = _today();
    switch (_frequency) {
      case CategoryFrequency.daily:
        return today;
      case CategoryFrequency.weekly:
        final daysBack = (today.weekday - _weekday + 7) % 7;
        return DateTime(today.year, today.month, today.day - daysBack);
      case CategoryFrequency.biweekly:
        return _specificDate;
      case CategoryFrequency.monthly:
        if (_startMode == _StartMode.calendar) return DateTime(today.year, today.month, 1);
        return _mostRecentDayOfMonth(today, _dayOfMonth);
      case CategoryFrequency.quarterly:
        if (_startMode == _StartMode.calendar) {
          return DateTime(today.year, ((today.month - 1) ~/ 3) * 3 + 1, 1);
        }
        return _specificDate;
      case CategoryFrequency.semiannually:
        if (_startMode == _StartMode.calendar) {
          return DateTime(today.year, today.month <= 6 ? 1 : 7, 1);
        }
        return _specificDate;
      case CategoryFrequency.yearly:
        if (_startMode == _StartMode.calendar) return DateTime(today.year, 1, 1);
        return _specificDate;
    }
  }

  DateTime _mostRecentDayOfMonth(DateTime today, int day) {
    var year = today.year;
    var month = today.month;
    for (var i = 0; i < 12; i++) {
      final daysInMonth = DateTime(year, month + 1, 0).day;
      if (day <= daysInMonth) {
        final candidate = DateTime(year, month, day);
        if (!candidate.isAfter(today)) return candidate;
      }
      month--;
      if (month == 0) {
        month = 12;
        year--;
      }
    }
    return DateTime(today.year, today.month, 1);
  }

  Future<void> _pickSpecificDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _specificDate,
      firstDate: DateTime(2000),
      lastDate: _today(),
    );
    if (picked != null) _changeSchedule(() => _specificDate = picked);
  }

  String _calendarLabel() {
    switch (_frequency) {
      case CategoryFrequency.monthly:
        return '1st of the month';
      case CategoryFrequency.quarterly:
        return 'Calendar quarters';
      case CategoryFrequency.semiannually:
        return 'January and July';
      case CategoryFrequency.yearly:
        return 'January 1';
      default:
        return 'Calendar';
    }
  }

  Widget _startModeChips() {
    return Wrap(
      spacing: 8,
      children: [
        ChoiceChip(
          label: Text(_calendarLabel()),
          selected: _startMode == _StartMode.calendar,
          onSelected: (_) {
            if (_startMode != _StartMode.calendar) _changeSchedule(() => _startMode = _StartMode.calendar);
          },
        ),
        ChoiceChip(
          label: Text(_frequency == CategoryFrequency.monthly ? 'Specific day' : 'Specific date'),
          selected: _startMode == _StartMode.specific,
          onSelected: (_) {
            if (_startMode != _StartMode.specific) _changeSchedule(() => _startMode = _StartMode.specific);
          },
        ),
      ],
    );
  }

  List<Widget> _startOptions() {
    if (_kind != CategoryKind.recurring) return [];
    switch (_frequency) {
      case CategoryFrequency.daily:
        return [];
      case CategoryFrequency.weekly:
        return [
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _weekday,
            decoration: const InputDecoration(labelText: 'Week starts on'),
            items: [
              for (var day = 1; day <= 7; day++)
                DropdownMenuItem(value: day, child: Text(_weekdayNames[day - 1])),
            ],
            onChanged: (day) {
              if (day != null && day != _weekday) _changeSchedule(() => _weekday = day);
            },
          ),
        ];
      case CategoryFrequency.biweekly:
        return [
          const SizedBox(height: 12),
          DateField(label: 'First day of a 2 week period', date: _specificDate, onTap: _pickSpecificDate),
        ];
      case CategoryFrequency.monthly:
        return [
          const SizedBox(height: 12),
          _startModeChips(),
          if (_startMode == _StartMode.specific) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _dayOfMonth,
              decoration: const InputDecoration(labelText: 'Day of the month'),
              items: [
                for (var day = 1; day <= 31; day++)
                  DropdownMenuItem(value: day, child: Text('$day')),
              ],
              onChanged: (day) {
                if (day != null && day != _dayOfMonth) _changeSchedule(() => _dayOfMonth = day);
              },
            ),
            const SizedBox(height: 4),
            const HelperText('In shorter months, days past the end use the last day.'),
          ],
        ];
      case CategoryFrequency.quarterly:
      case CategoryFrequency.semiannually:
      case CategoryFrequency.yearly:
        return [
          const SizedBox(height: 12),
          _startModeChips(),
          if (_startMode == _StartMode.specific) ...[
            const SizedBox(height: 12),
            DateField(label: 'First day of a period', date: _specificDate, onTap: _pickSpecificDate),
          ],
        ];
    }
  }

  Future<void> _pickWindowStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _windowStart,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100), // a temporary category can start in the future
    );
    if (picked == null) return;
    setState(() {
      _windowStart = picked;
      if (_windowEnd.isBefore(picked)) _windowEnd = picked; // the end cannot come before the start
    });
  }

  Future<void> _pickWindowEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _windowEnd,
      firstDate: _windowStart,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _windowEnd = picked);
  }

  /// Start date, optional end date, and the repeat switch for the Temporary type.
  List<Widget> _windowOptions() {
    if (_kind != CategoryKind.temporary) return [];
    final String note;
    if (_repeats) {
      note = 'Comes back on these dates every year.';
    } else {
      note = 'Runs once, then moves to Past and upcoming.';
    }
    return [
      const SizedBox(height: 12),
      DateField(label: 'Starts', date: _windowStart, onTap: _pickWindowStart),
      DateField(label: 'Ends', date: _windowEnd, onTap: _pickWindowEnd),
      SwitchListTile(
        key: const Key('category-repeats'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Repeats every year'),
        value: _repeats,
        onChanged: (on) => setState(() => _repeats = on),
      ),
      HelperText(note),
    ];
  }

  /// Editing a temporary category: the dates or the repeat differ from what was saved.
  bool get _windowChanged {
    final existing = widget.existing;
    if (existing == null || !existing.isTemporary) return false;
    bool sameDay(DateTime? a, DateTime? b) {
      if (a == null || b == null) return false;
      return a.year == b.year && a.month == b.month && a.day == b.day;
    }
    return !sameDay(existing.anchorDate, _windowStart) ||
        !sameDay(existing.endDate, _windowEnd) ||
        existing.repeatsYearly != _repeats;
  }

  /// The line under the schedule options. When editing, also says what the change does to past entries.
  List<Widget> _scheduleNotes(DateTime? anchor) {
    final existing = widget.existing;
    final notes = <Widget>[];
    if (anchor != null && _kind == CategoryKind.recurring) {
      final keeping = existing != null && !_scheduleChanged && existing.anchorDate != null;
      notes.add(
        HelperText(
          keeping
              ? 'Keeps its current schedule. Change how often it resets or when it starts to pick a new one.'
              : 'Current period starts ${_longDate(anchor)}.',
        ),
      );
    }
    if (existing != null && existing.expenses.isNotEmpty) {
      if (existing.kind != _kind) {
        final String message;
        if (_kind == CategoryKind.goal) {
          message = 'Everything already logged here will count toward the goal.';
        } else if (_kind == CategoryKind.temporary) {
          message = 'Only expenses dated inside its dates will count against the limit.';
        } else {
          message = 'Only entries in the current period will count against the limit.';
        }
        notes.add(HelperText(message, color: AppColors.gold));
      } else if (_kind == CategoryKind.recurring && _scheduleChanged) {
        notes.add(const HelperText('Past expenses will be grouped into the new periods.', color: AppColors.gold));
      } else if (_kind == CategoryKind.temporary && _windowChanged) {
        notes.add(const HelperText('Expenses outside the new dates will stop counting.', color: AppColors.gold));
      }
    }
    if (notes.isEmpty) return [];
    return [
      const SizedBox(height: 8),
      for (final note in notes) Padding(padding: const EdgeInsets.only(bottom: 4), child: note),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final recurring = _kind == CategoryKind.recurring;
    final anchor = _anchorDate();
    return AlertDialog(
      title: Text(_editing ? 'Edit category' : 'Add category'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('category-name-field'),
              controller: _nameController,
              autofocus: !_editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Category name'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<CategoryKind>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Type'),
              items: CategoryKind.values
                  .where((kind) => kind != CategoryKind.temporary || widget.allowTemporary || _kind == CategoryKind.temporary)
                  .map((kind) => DropdownMenuItem(value: kind, child: Text(kind.label)))
                  .toList(),
              onChanged: (kind) {
                if (kind != null && kind != _kind) _changeSchedule(() => _kind = kind);
              },
            ),
            if (recurring) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<CategoryFrequency>(
                initialValue: _frequency,
                decoration: const InputDecoration(labelText: 'Limit resets'),
                items: CategoryFrequency.values
                    .map((frequency) => DropdownMenuItem(value: frequency, child: Text(frequency.label)))
                    .toList(),
                onChanged: (frequency) {
                  if (frequency == null || frequency == _frequency) return;
                  _changeSchedule(() {
                    _frequency = frequency;
                    _startMode = _StartMode.calendar;
                  });
                },
              ),
            ],
            ..._startOptions(),
            ..._windowOptions(),
            ..._scheduleNotes(anchor),
            const SizedBox(height: 12),
            TextField(
              key: const Key('category-amount-field'),
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: _kind.targetLabel, prefixText: '\$'),
            ),
            const SizedBox(height: 8),
            HelperText(
              _kind == CategoryKind.goal
                  ? 'Amounts you add count toward the savings goal.'
                  : (_kind == CategoryKind.temporary
                      ? 'Expenses dated inside the dates count against the limit.'
                      : 'Expenses in this category count against the limit.'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.rust, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            final amount = parseMoney(_amountController.text);
            if (name.isEmpty || amount == null || amount <= 0) {
              setState(() => _error = 'Enter a name and an amount greater than zero.');
              return;
            }
            final temporary = _kind == CategoryKind.temporary;
            final end = temporary ? _windowEnd : null;
            if (end != null && end.isBefore(_windowStart)) {
              setState(() => _error = 'The end date cannot be before the start date.');
              return;
            }
            if (temporary && _repeats && end != null && !end.isBefore(addYears(_windowStart, 1))) {
              setState(() => _error = 'A category that repeats every year must be shorter than a year.');
              return;
            }
            final existing = widget.existing;
            Navigator.of(context).pop(
              BudgetCategory(
                id: existing?.id ?? newId(),
                name: name,
                kind: _kind,
                frequency: _frequency,
                anchorDate: anchor,
                endDate: end,
                repeatsYearly: temporary && _repeats,
                target: amount,
                expenses: existing?.expenses,
              ),
            );
          },
          child: Text(_editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}

/// What the expense dialog hands back: the expense, the category it belongs in,
/// and whether the person chose Delete instead of Save.
class ExpenseResult {
  final Expense expense;
  final String? categoryId;
  final bool delete;

  const ExpenseResult(this.expense, {this.categoryId, this.delete = false});
}

/// Add an expense. [merchants] are the store names already used on the budget, shown as tap-to-fill suggestions.
/// [initialDate] pre-fills the date (today when left out).
Future<Expense?> showExpenseDialog(
  BuildContext context, {
  List<String> merchants = const [],
  DateTime? initialDate,
}) async {
  final result = await showDialog<ExpenseResult>(
    context: context,
    builder: (_) => _ExpenseDialog(merchants: merchants, initialDate: initialDate),
  );
  return result?.expense;
}

/// Edit [existing], which is in [categoryId]. Picking another of [categories] moves it there.
/// [canDelete] adds a Delete button; the result then has `delete: true`.
Future<ExpenseResult?> showEditExpenseDialog(
  BuildContext context, {
  required Expense existing,
  required String categoryId,
  required List<BudgetCategory> categories,
  List<String> merchants = const [],
  bool canDelete = true,
}) {
  return showDialog<ExpenseResult>(
    context: context,
    builder: (_) => _ExpenseDialog(
      merchants: merchants,
      existing: existing,
      categoryId: categoryId,
      categories: categories,
      canDelete: canDelete,
    ),
  );
}

class _ExpenseDialog extends StatefulWidget {
  final List<String> merchants;
  final Expense? existing;
  final DateTime? initialDate;
  final String? categoryId;
  final List<BudgetCategory> categories;
  final bool canDelete;

  const _ExpenseDialog({
    required this.merchants,
    this.initialDate,
    this.existing,
    this.categoryId,
    this.categories = const [],
    this.canDelete = false,
  });

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  static const _maxSuggestions = 5;
  static const _maxMerchantLength = 100; // matches merchants.name on the server

  late final TextEditingController _merchantController;
  late final TextEditingController _labelController;
  late final TextEditingController _amountController;
  late DateTime _date;
  String? _categoryId;
  String? _error;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _merchantController = TextEditingController(text: existing?.merchant ?? '');
    _labelController = TextEditingController(text: existing?.label ?? '');
    _amountController = TextEditingController(text: existing == null ? '' : _plainAmount(existing.amount));
    _date = existing?.date ?? widget.initialDate ?? DateTime.now();
    _categoryId = widget.categoryId;
  }

  @override
  void dispose() {
    _merchantController.dispose();
    _labelController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  /// Known stores that match what has been typed so far. With nothing typed, the first few stores.
  List<String> _suggestions() {
    final typed = merchantKey(_merchantController.text);
    final matches = <String>[];
    for (final name in widget.merchants) {
      final key = merchantKey(name);
      if (key.isEmpty || key == typed) continue; // already typed exactly, nothing to suggest
      if (typed.isEmpty || key.contains(typed)) matches.add(name);
      if (matches.length == _maxSuggestions) break;
    }
    return matches;
  }

  void _useSuggestion(String name) {
    setState(() {
      _merchantController.text = name;
      _merchantController.selection = TextSelection.collapsed(offset: name.length);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// The category picker. Only shown when editing and the budget has somewhere else to move it.
  List<Widget> _categoryField() {
    if (!_editing || widget.categories.length < 2) return [];
    var known = false;
    for (final category in widget.categories) {
      if (category.id == _categoryId) known = true;
    }
    if (!known) return [];
    return [
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const Key('expense-category-field'),
        initialValue: _categoryId,
        decoration: const InputDecoration(labelText: 'Category'),
        items: [
          for (final category in widget.categories)
            DropdownMenuItem(
              value: category.id,
              child: Text(_categoryLabel(category)),
            ),
        ],
        onChanged: (id) => setState(() => _categoryId = id ?? _categoryId),
      ),
    ];
  }

  /// The name in the move-to picker, with a note when it is not an ordinary running limit.
  String _categoryLabel(BudgetCategory category) {
    if (category.kind == CategoryKind.goal) return '${category.name} (goal)';
    if (category.status == CategoryStatus.upcoming) return '${category.name} (upcoming)';
    if (category.status == CategoryStatus.ended) return '${category.name} (ended)';
    return category.name;
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete expense',
      message: 'Delete this ${money(widget.existing!.amount)} expense? This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    Navigator.of(context).pop(ExpenseResult(widget.existing!, categoryId: _categoryId, delete: true));
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = _suggestions();
    return AlertDialog(
      title: Text(_editing ? 'Edit expense' : 'Add expense'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('expense-merchant-field'),
              controller: _merchantController,
              autofocus: !_editing,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Where was it from', hintText: 'Optional'),
              onChanged: (_) => setState(() {}), // refresh the suggestions
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final name in suggestions)
                    ActionChip(
                      label: Text(name, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _useSuggestion(name),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('expense-label-field'),
              controller: _labelController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'What was it'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('expense-amount-field'),
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '\$'),
            ),
            const SizedBox(height: 12),
            DateField(label: 'Date', date: _date, onTap: _pickDate),
            ..._categoryField(),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.rust, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        if (_editing && widget.canDelete)
          TextButton(
            key: const Key('expense-delete'),
            style: TextButton.styleFrom(foregroundColor: AppColors.rust),
            onPressed: _confirmDelete,
            child: const Text('Delete'),
          ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final merchantName = cleanMerchantName(_merchantController.text);
            final label = _labelController.text.trim();
            final amount = parseMoney(_amountController.text);
            if (label.isEmpty || amount == null || amount <= 0) {
              setState(() => _error = 'Enter what it was and an amount greater than zero.');
              return;
            }
            if (merchantName.length > _maxMerchantLength) {
              setState(() => _error = 'Store names can be up to $_maxMerchantLength characters.');
              return;
            }
            Navigator.of(context).pop(
              ExpenseResult(
                Expense(
                  id: widget.existing?.id ?? newId(),
                  label: label,
                  amount: amount,
                  date: _date,
                  merchant: merchantKey(merchantName).isEmpty ? null : merchantName, // blank or only symbols = no store
                ),
                categoryId: _categoryId,
              ),
            );
          },
          child: Text(_editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}

/// A yes/no question with a red confirm button. Answers false when dismissed.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  bool destructive = true, // false for a plain "are you sure", so the button is not red
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: AppColors.rust, foregroundColor: Colors.white) : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<IncomeSource?> showIncomeDialog(
  BuildContext context, {
  required List<Budget> budgets,
  Budget? lockedBudget,
  IncomeSource? existing,
}) {
  return showDialog<IncomeSource>(
    context: context,
    builder: (_) => _IncomeDialog(
      budgets: budgets,
      lockedBudget: lockedBudget,
      existing: existing,
    ),
  );
}

class _IncomeDialog extends StatefulWidget {
  final List<Budget> budgets;
  final Budget? lockedBudget;
  final IncomeSource? existing;

  const _IncomeDialog({
    required this.budgets,
    this.lockedBudget,
    this.existing,
  });

  @override
  State<_IncomeDialog> createState() => _IncomeDialogState();
}

class _IncomeDialogState extends State<_IncomeDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late IncomeKind _kind;
  late PayFrequency _frequency;
  late String _budgetId;
  late DateTime _anchorDate;
  late int _secondPayDay;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    final startingAmount = existing?.paycheckAmount;
    _amountController = TextEditingController(
      text: startingAmount == null || startingAmount == 0 ? '' : startingAmount.toStringAsFixed(2),
    );
    _kind = existing?.kind ?? IncomeKind.paycheck;
    _frequency = existing?.frequency ?? PayFrequency.biweekly;
    _budgetId = existing?.budgetId ?? widget.lockedBudget?.id ?? widget.budgets.first.id;
    _anchorDate = existing?.anchorDate ?? _today();
    _secondPayDay = existing?.secondPayDay ?? (_anchorDate.day == 15 ? 31 : 15);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  bool get _isPaycheck => _kind == IncomeKind.paycheck;

  bool get _isSemimonthly => _frequency == PayFrequency.semimonthly;

  Future<void> _pickAnchorDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchorDate,
      firstDate: DateTime(2000),
      lastDate: _today().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _anchorDate = picked);
  }

  /// The payday picker, plus the second day for twice-a-month pay.
  List<Widget> _scheduleFields() {
    return [
      const SizedBox(height: 12),
      DateField(
        key: const Key('income-payday-button'),
        label: _isSemimonthly ? 'First payday' : 'Payday',
        date: _anchorDate,
        onTap: _pickAnchorDate,
      ),
      const SizedBox(height: 4),
      const HelperText('Pick your most recent payday, or your first one if it has not happened yet.'),
      if (_isSemimonthly) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _secondPayDay,
          decoration: const InputDecoration(labelText: 'Second payday each month'),
          items: [
            for (var day = 1; day <= 31; day++)
              DropdownMenuItem(value: day, child: Text(day == 31 ? '31 (last day)' : '$day')),
          ],
          onChanged: (day) => setState(() => _secondPayDay = day ?? _secondPayDay),
        ),
        const SizedBox(height: 4),
        Text(
          'Paid on day ${_anchorDate.day} and day $_secondPayDay. In shorter months, days past the end use the last day.',
          style: const TextStyle(fontSize: 12, color: AppColors.inkFade),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Edit paycheck' : 'Add income'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!editing) ...[
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Automatic'),
                    selected: _isPaycheck,
                    onSelected: (_) => setState(() => _kind = IncomeKind.paycheck),
                  ),
                  ChoiceChip(
                    label: const Text('Manual'),
                    selected: !_isPaycheck,
                    onSelected: (_) => setState(() => _kind = IncomeKind.sideHustle),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _isPaycheck
                    ? 'A set amount that is counted automatically on each payday.'
                    : 'A side hustle or other income you update by logging what came in.',
                style: const TextStyle(fontSize: 12, color: AppColors.inkFade),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('income-name-field'),
              controller: _nameController,
              autofocus: true,
              decoration: InputDecoration(labelText: _isPaycheck ? 'Paycheck name' : 'Side hustle name'),
            ),
            if (widget.lockedBudget == null && widget.existing == null) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _budgetId,
                decoration: const InputDecoration(labelText: 'Budget'),
                items: widget.budgets
                    .map((budget) => DropdownMenuItem(value: budget.id, child: Text(budget.name)))
                    .toList(),
                onChanged: (id) => setState(() => _budgetId = id ?? _budgetId),
              ),
            ],
            if (_isPaycheck) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('income-amount-field'),
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Payment amount', prefixText: '\$'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<PayFrequency>(
                initialValue: _frequency,
                decoration: const InputDecoration(labelText: 'How often'),
                items: PayFrequency.values
                    .map((frequency) => DropdownMenuItem(value: frequency, child: Text(frequency.label)))
                    .toList(),
                onChanged: (frequency) => setState(() => _frequency = frequency ?? _frequency),
              ),
              ..._scheduleFields(),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.rust, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              setState(() => _error = 'Give this income a name.');
              return;
            }
            if (_isPaycheck) {
              final amount = parseMoney(_amountController.text);
              if (amount == null || amount <= 0) {
                setState(() => _error = 'Enter the amount of each payment.');
                return;
              }
              if (_isSemimonthly && _secondPayDay == _anchorDate.day) {
                setState(() => _error = 'Pick a second payday that is different from the first.');
                return;
              }
              final secondPayDay = _isSemimonthly ? _secondPayDay : null;
              final existing = widget.existing;
              if (existing != null) {
                existing
                  ..name = name
                  ..paycheckAmount = amount
                  ..frequency = _frequency
                  ..anchorDate = _anchorDate
                  ..secondPayDay = secondPayDay;
                Navigator.of(context).pop(existing);
                return;
              }
              Navigator.of(context).pop(
                IncomeSource(
                  id: newId(),
                  budgetId: _budgetId,
                  name: name,
                  kind: IncomeKind.paycheck,
                  frequency: _frequency,
                  paycheckAmount: amount,
                  anchorDate: _anchorDate,
                  secondPayDay: secondPayDay,
                ),
              );
              return;
            }
            Navigator.of(context).pop(
              IncomeSource(
                id: newId(),
                budgetId: _budgetId,
                name: name,
                kind: IncomeKind.sideHustle,
              ),
            );
          },
          child: Text(editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}

Future<IncomePayment?> showLogIncomeDialog(BuildContext context) {
  return showDialog<IncomePayment>(
    context: context,
    builder: (_) => const _LogIncomeDialog(),
  );
}

class _LogIncomeDialog extends StatefulWidget {
  const _LogIncomeDialog();

  @override
  State<_LogIncomeDialog> createState() => _LogIncomeDialogState();
}

class _LogIncomeDialogState extends State<_LogIncomeDialog> {
  final _amountController = TextEditingController();
  DateTime _date = DateTime.now();
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Log money'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter what this side hustle brought in. It is added to the running total.',
            style: TextStyle(fontSize: 12, color: AppColors.inkFade),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('log-amount-field'),
            controller: _amountController,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount', prefixText: '\$'),
          ),
          const SizedBox(height: 12),
          DateField(
            label: 'Date',
            date: _date,
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _date = picked);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.rust, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final amount = parseMoney(_amountController.text);
            if (amount == null || amount <= 0) {
              setState(() => _error = 'Enter an amount greater than zero.');
              return;
            }
            Navigator.of(context).pop(
              IncomePayment(id: newId(), amount: amount, date: _date),
            );
          },
          child: const Text('Log'),
        ),
      ],
    );
  }
}

/// Opens the edit dialog for [expense] (in [categoryId] on [budget]) and saves or deletes it.
/// Shared by every screen that lists expenses.
/// Asks before logging an expense whose date is outside a temporary category's dates, since it would not count
/// toward the limit. True means go ahead (the date is fine, or the person chose to add it anyway).
Future<bool> confirmExpenseDate(
  BuildContext context,
  BudgetCategory category,
  DateTime date, {
  String confirmLabel = 'Add anyway',
}) async {
  if (category.windowContains(date)) return true;
  return showConfirmDialog(
    context,
    title: 'Outside its dates',
    message: '${_longDate(date)} is outside ${category.name}\'s dates (${category.windowLabel}), '
        'so it will not count toward its limit. Log it anyway?',
    confirmLabel: confirmLabel,
    destructive: false,
  );
}

Future<void> editExpense(
  BuildContext context, {
  required Ledger ledger,
  required Budget budget,
  required String categoryId,
  required Expense expense,
}) async {
  final merchants = await ledger.loadMerchants(budget.id); // suggestions for "Where was it from"
  if (!context.mounted) return; // the screen closed while the list loaded
  final result = await showEditExpenseDialog(
    context,
    existing: expense,
    categoryId: categoryId,
    categories: budget.categories,
    merchants: merchants,
    canDelete: ledger.canEdit(budget),
  );
  if (result == null) return;
  if (result.delete) {
    ledger.removeExpense(budget.id, categoryId, expense.id);
    return;
  }
  final targetId = result.categoryId ?? categoryId;
  final sameDay = result.expense.date.year == expense.date.year &&
      result.expense.date.month == expense.date.month &&
      result.expense.date.day == expense.date.day;
  if (targetId != categoryId || !sameDay) { // only ask when the date or category changed, not on every small edit
    for (final category in budget.categories) {
      if (category.id != targetId) continue;
      final ok = await confirmExpenseDate(context, category, result.expense.date, confirmLabel: 'Save anyway');
      if (!ok || !context.mounted) return;
    }
  }
  ledger.updateExpense(budget.id, categoryId, targetId, result.expense);
}
