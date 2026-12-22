package com.spencerplus.budget.category;

import org.springframework.stereotype.Service;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import com.spencerplus.budget.category.Category.CategoryType;
import com.spencerplus.budget.category.Category.Frequency;
import com.spencerplus.budget.config.AccessService;
import com.spencerplus.budget.transaction.Transaction;
import com.spencerplus.budget.transaction.TransactionRepository;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

@Service
public class CategoryService {

	private static final int MAX_HISTORY_PERIODS = 60; // cap on how many periods one history request can return

	private final CategoryRepository categoryRepository;
	private final TransactionRepository transactionRepository;
	private final AccessService accessService;

	public CategoryService(CategoryRepository categoryRepository, TransactionRepository transactionRepository, AccessService accessService) {
		this.categoryRepository = categoryRepository;
		this.transactionRepository = transactionRepository;
		this.accessService = accessService;
	}

	public Category createCategory(UUID budgetId, String name, CategoryType categoryType, Frequency frequency, long amountCents, LocalDate anchorDate, LocalDate endDate, boolean repeatsYearly) {
		accessService.requireEditor(budgetId);
		validateSchedule(categoryType, frequency, anchorDate, endDate, repeatsYearly);

		Category category = new Category();
		category.setBudgetId(budgetId);
		category.setName(name);
		category.setCategoryType(categoryType);
		category.setFrequency(frequency);
		category.setAmountCents(amountCents);
		category.setAnchorDate(anchorDate);
		category.setEndDate(endDate);
		category.setRepeatsYearly(repeatsYearly);
		return categoryRepository.save(category);
	}

	// Everything but the budget can change. Transactions stay attached, so switching a recurring
	// limit to a goal (or back) just changes how the same transactions are counted.
	public Category updateCategory(UUID categoryId, String name, CategoryType categoryType, Frequency frequency, long amountCents, LocalDate anchorDate, LocalDate endDate, boolean repeatsYearly) {
		Category category = accessService.requireCategoryEditor(categoryId); // same check as delete
		validateSchedule(categoryType, frequency, anchorDate, endDate, repeatsYearly); // same rules as create

		category.setName(name);
		category.setCategoryType(categoryType);
		category.setFrequency(frequency);
		category.setAmountCents(amountCents);
		category.setAnchorDate(anchorDate);
		category.setEndDate(endDate);
		category.setRepeatsYearly(repeatsYearly);
		return categoryRepository.save(category);
	}

	// Recurring needs both a frequency and an anchor date; a goal has neither. Matches chk_categories_schedule in V9.
	// A temporary category is a window of dates: it needs a start (the anchor date) and an end, and never a frequency.
	// Repeating every year also needs the window to be shorter than a year so one year's window cannot run into the next.
	void validateSchedule(CategoryType categoryType, Frequency frequency, LocalDate anchorDate, LocalDate endDate, boolean repeatsYearly) { // package private so tests can call it
		if (categoryType != CategoryType.TEMPORARY && (endDate != null || repeatsYearly)) {
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Only temporary categories have an end date or repeat");
		}
		if (categoryType == CategoryType.RECURRING) {
			if (frequency == null || anchorDate == null) {
				throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Recurring categories require a frequency and anchor date");
			}
		} else if (categoryType == CategoryType.GOAL) {
			if (frequency != null || anchorDate != null) {
				throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Goal categories cannot have a frequency or anchor date");
			}
		} else if (categoryType == CategoryType.TEMPORARY) {
			if (anchorDate == null) {
				throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Temporary categories require a start date");
			}
			if (frequency != null) {
				throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Temporary categories cannot have a frequency");
			}
			if (endDate == null) {
				throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Temporary categories require an end date");
			}
			if (endDate.isBefore(anchorDate)) {
				throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "The end date cannot be before the start date");
			}
			if (repeatsYearly) {
				if (!endDate.isBefore(anchorDate.plusYears(1))) {
					throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "A category that repeats every year must be shorter than a year");
				}
			}
		}
	}

	public void deleteCategory(UUID categoryId) {
		accessService.requireCategoryEditor(categoryId);
		categoryRepository.deleteById(categoryId);
	}

	public Category getCategory(UUID categoryId) {
		return accessService.requireCategoryMember(categoryId);
	}

	public long getRemainingAmount(UUID categoryId) {
		Category category = getCategory(categoryId); // uses the shared lookup now

		List<Transaction> transactions; // filled differently for goals, recurring, and temporary categories
		if (category.getCategoryType() == CategoryType.GOAL) { // goals have no periods
			transactions = transactionRepository.findByCategoryId(categoryId); // so every contribution ever counts
		} else if (category.getCategoryType() == CategoryType.TEMPORARY) { // only the window being shown counts
			transactions = getWindowTransactions(categoryId, getCurrentWindow(category).period());
		} else { // recurring categories reset each period
			CategoryPeriod period = getCurrentWindow(category).period(); // the period that contains today
			transactions = transactionRepository.findByCategoryIdAndTransactionDateBetween(categoryId, period.start(), period.end()); // only this period's spending
		}

		return category.getAmountCents() - sumAmounts(transactions); // limit minus what was spent
	}

	// Transactions inside a window. A window with no end date runs from its start with no upper limit.
	private List<Transaction> getWindowTransactions(UUID categoryId, CategoryPeriod window) {
		if (window.end() == null) {
			return transactionRepository.findByCategoryIdAndTransactionDateGreaterThanEqual(categoryId, window.start());
		}
		return transactionRepository.findByCategoryIdAndTransactionDateBetween(categoryId, window.start(), window.end());
	}

	// Used by the controller to fill periodStart, periodEnd and status, and by BudgetService to skip inactive categories.
	public CategoryWindow getCurrentWindow(Category category) {
		if (category.getCategoryType() == CategoryType.GOAL) { // goals have no period and never end
			return new CategoryWindow(null, CategoryStatus.ACTIVE, 0); // CategoryResponse turns the null period into null fields
		}
		if (category.getCategoryType() == CategoryType.TEMPORARY) {
			return getTemporaryWindow(category.getAnchorDate(), category.getEndDate(), category.isRepeatsYearly(), LocalDate.now());
		}
		CategoryPeriod period = getPeriodContaining(category.getFrequency(), category.getAnchorDate(), LocalDate.now()); // the period containing today
		return new CategoryWindow(period, CategoryStatus.ACTIVE, 0); // a recurring category is always active
	}

	// The window a temporary category is showing on a given day, and whether it is active, not started, or over.
	// Public so it can be unit tested directly, like getPeriodContaining.
	public CategoryWindow getTemporaryWindow(LocalDate start, LocalDate end, boolean repeatsYearly, LocalDate today) {
		if (!repeatsYearly) { // one time: a single window, and end may be null (no end yet)
			CategoryPeriod window = new CategoryPeriod(start, end);
			if (today.isBefore(start)) {
				return new CategoryWindow(window, CategoryStatus.UPCOMING, 0);
			}
			if (end != null && today.isAfter(end)) {
				return new CategoryWindow(window, CategoryStatus.ENDED, 0);
			}
			return new CategoryWindow(window, CategoryStatus.ACTIVE, 0);
		}

		// Yearly: window i is the start and end dates moved forward i years. Always measured from the saved dates, never chained.
		long index = 0; // the newest window that has already started
		while (!start.plusYears(index + 1).isAfter(today)) {
			index++;
		}
		CategoryPeriod window = new CategoryPeriod(start.plusYears(index), end.plusYears(index));
		if (today.isBefore(start)) { // the very first window has not started
			return new CategoryWindow(window, CategoryStatus.UPCOMING, 0);
		}
		if (!today.isAfter(window.end())) { // inside this year's window
			return new CategoryWindow(window, CategoryStatus.ACTIVE, index);
		}
		// Between windows: show next year's window as upcoming. Last year's spending is in the history.
		CategoryPeriod next = new CategoryPeriod(start.plusYears(index + 1), end.plusYears(index + 1));
		return new CategoryWindow(next, CategoryStatus.UPCOMING, index + 1);
	}

	public List<CategoryPeriodResponse> getHistory(UUID categoryId, int periods) { // newest period first
		if (periods < 1 || periods > MAX_HISTORY_PERIODS) { // keep requests bounded
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "periods must be between 1 and " + MAX_HISTORY_PERIODS); // bad count is a 400
		}

		Category category = getCategory(categoryId); // 404 if it does not exist
		if (category.getCategoryType() == CategoryType.GOAL) { // goals have no periods to list
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Goal categories have no period history"); // client should use the transaction list instead
		}
		if (category.getCategoryType() == CategoryType.TEMPORARY && !category.isRepeatsYearly()) { // a single window is not a list of periods
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "One-time categories have no period history");
		}

		LocalDate anchorDate = category.getAnchorDate(); // pulled out to keep the loop readable
		boolean yearly = category.getCategoryType() == CategoryType.TEMPORARY; // otherwise recurring
		long currentIndex; // which period number today falls in (0 is the anchor's period)
		if (yearly) {
			currentIndex = getCurrentWindow(category).index();
		} else {
			currentIndex = getPeriodIndex(category.getFrequency(), anchorDate, LocalDate.now());
		}

		List<CategoryPeriodResponse> history = new ArrayList<>(); // result list
		for (long i = currentIndex; i >= 0 && i > currentIndex - periods; i--) { // walk backward, stop at the anchor or the requested count
			LocalDate start; // first day of period i
			LocalDate end; // last day of period i
			if (yearly) {
				start = anchorDate.plusYears(i);
				end = category.getEndDate().plusYears(i);
			} else {
				start = getPeriodStart(category.getFrequency(), anchorDate, i);
				end = getPeriodStart(category.getFrequency(), anchorDate, i + 1).minusDays(1); // day before the next period starts
			}
			long spent = sumAmounts(transactionRepository.findByCategoryIdAndTransactionDateBetween(categoryId, start, end)); // spending inside this period
			history.add(new CategoryPeriodResponse(start, end, category.getAmountCents(), spent, category.getAmountCents() - spent)); // one history row
		}
		return history;
	}

	public CategoryPeriod getPeriodContaining(Frequency frequency, LocalDate anchorDate, LocalDate date) { // public so it can be unit tested directly
		long index = getPeriodIndex(frequency, anchorDate, date); // which period the date falls in
		LocalDate start = getPeriodStart(frequency, anchorDate, index); // that period's first day
		LocalDate end = getPeriodStart(frequency, anchorDate, index + 1).minusDays(1); // that period's last day
		return new CategoryPeriod(start, end);
	}

	private long getPeriodIndex(Frequency frequency, LocalDate anchorDate, LocalDate date) { // period number containing date, counting from the anchor
		if (date.isBefore(anchorDate)) { // anchor is in the future
			return 0; // treat the first period as the current one
		}

		long index = switch (frequency) { // rough estimate from the calendar difference
			case DAILY -> ChronoUnit.DAYS.between(anchorDate, date);
			case WEEKLY -> ChronoUnit.WEEKS.between(anchorDate, date);
			case BIWEEKLY -> ChronoUnit.WEEKS.between(anchorDate, date) / 2;
			case MONTHLY -> ChronoUnit.MONTHS.between(anchorDate, date);
			case QUARTERLY -> ChronoUnit.MONTHS.between(anchorDate, date) / 3;
			case SEMIANNUALLY -> ChronoUnit.MONTHS.between(anchorDate, date) / 6;
			case YEARLY -> ChronoUnit.YEARS.between(anchorDate, date);
		};

		while (index > 0 && getPeriodStart(frequency, anchorDate, index).isAfter(date)) { // estimate overshot (month-end clamping can cause this)
			index--; // step back one period
		}
		while (!getPeriodStart(frequency, anchorDate, index + 1).isAfter(date)) { // next period already started on or before date
			index++; // step forward one period
		}
		return index;
	}

	private LocalDate getPeriodStart(Frequency frequency, LocalDate anchorDate, long index) { // first day of period number index
		return switch (frequency) { // always measured from the anchor, never chained, so month-end dates don't drift
			case DAILY -> anchorDate.plusDays(index);
			case WEEKLY -> anchorDate.plusWeeks(index);
			case BIWEEKLY -> anchorDate.plusWeeks(index * 2);
			case MONTHLY -> anchorDate.plusMonths(index); // Jan 31 + 1 month clamps to Feb 28/29
			case QUARTERLY -> anchorDate.plusMonths(index * 3);
			case SEMIANNUALLY -> anchorDate.plusMonths(index * 6);
			case YEARLY -> anchorDate.plusYears(index);
		};
	}

	private long sumAmounts(List<Transaction> transactions) { // adds up transaction amounts
		long total = 0;
		for (Transaction transaction : transactions) {
			total += transaction.getAmountCents();
		}
		return total;
	}

	public List<Category> getCategoriesForBudget(UUID budgetId) {
		accessService.requireMember(budgetId);
		return categoryRepository.findByBudgetId(budgetId);
	}

}
