package com.spencerplus.budget.category;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import com.spencerplus.budget.category.Category.CategoryType;
import com.spencerplus.budget.config.AccessService;
import com.spencerplus.budget.transaction.Transaction;
import com.spencerplus.budget.transaction.TransactionRepository;

// Remaining amount and history for temporary categories, with the repositories mocked.
// Dates are built from today so the tests do not go stale.
@ExtendWith(MockitoExtension.class)
class TemporaryCategoryServiceTest {

    @Mock private CategoryRepository categoryRepository;
    @Mock private TransactionRepository transactionRepository;
    @Mock private AccessService accessService;

    private CategoryService service;
    private final UUID categoryId = UUID.randomUUID();
    private final LocalDate today = LocalDate.now();

    @BeforeEach
    void setUp() {
        service = new CategoryService(categoryRepository, transactionRepository, accessService);
    }

    private Category temporary(long amountCents, LocalDate start, LocalDate end, boolean repeats) {
        Category category = new Category();
        category.setId(categoryId);
        category.setCategoryType(CategoryType.TEMPORARY);
        category.setAmountCents(amountCents);
        category.setAnchorDate(start);
        category.setEndDate(end);
        category.setRepeatsYearly(repeats);
        when(accessService.requireCategoryMember(categoryId)).thenReturn(category);
        return category;
    }

    private Transaction spent(long cents) {
        Transaction transaction = new Transaction();
        transaction.setAmountCents(cents);
        return transaction;
    }

    @Test
    void remainingCountsOnlyTheWindow() {
        LocalDate start = today.minusDays(5);
        LocalDate end = today.plusDays(5);
        temporary(200000, start, end, false);
        when(transactionRepository.findByCategoryIdAndTransactionDateBetween(categoryId, start, end))
                .thenReturn(List.of(spent(50000), spent(25000)));

        assertEquals(125000, service.getRemainingAmount(categoryId));
    }

    @Test
    void remainingWithNoEndCountsEverythingFromTheStart() {
        LocalDate start = today.minusDays(5);
        temporary(200000, start, null, false);
        when(transactionRepository.findByCategoryIdAndTransactionDateGreaterThanEqual(categoryId, start))
                .thenReturn(List.of(spent(230000)));

        assertEquals(-30000, service.getRemainingAmount(categoryId)); // over by $300, like any other category
    }

    @Test
    void yearlyHistoryListsEachYearNewestFirst() {
        LocalDate start = today.minusYears(2).minusDays(1); // two windows ago, so today is inside window 2
        LocalDate end = start.plusDays(30);
        temporary(100000, start, end, true);
        when(transactionRepository.findByCategoryIdAndTransactionDateBetween(eq(categoryId), any(), any()))
                .thenReturn(List.of(spent(40000)));

        List<CategoryPeriodResponse> history = service.getHistory(categoryId, 10);

        assertEquals(3, history.size()); // windows 2, 1, and 0
        assertEquals(start.plusYears(2), history.get(0).periodStart());
        assertEquals(end.plusYears(2), history.get(0).periodEnd());
        assertEquals(start, history.get(2).periodStart());
        assertEquals(60000, history.get(0).remainingCents());
    }

    @Test
    void yearlyHistoryHonorsTheRequestedCount() {
        LocalDate start = today.minusYears(2).minusDays(1);
        temporary(100000, start, start.plusDays(30), true);
        when(transactionRepository.findByCategoryIdAndTransactionDateBetween(eq(categoryId), any(), any()))
                .thenReturn(List.of());

        assertEquals(2, service.getHistory(categoryId, 2).size());
    }

    @Test
    void oneTimeCategoriesHaveNoHistory() {
        temporary(100000, today.minusDays(5), today.plusDays(5), false);

        ResponseStatusException error = assertThrows(ResponseStatusException.class, () -> service.getHistory(categoryId, 6));
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
    }

    @Test
    void currentWindowOfARecurringCategoryIsAlwaysActive() {
        Category category = new Category();
        category.setCategoryType(CategoryType.RECURRING);
        category.setFrequency(Category.Frequency.MONTHLY);
        category.setAnchorDate(today.minusMonths(3));

        assertEquals(CategoryStatus.ACTIVE, service.getCurrentWindow(category).status());
    }

    @Test
    void currentWindowOfAGoalHasNoPeriod() {
        Category category = new Category();
        category.setCategoryType(CategoryType.GOAL);

        CategoryWindow window = service.getCurrentWindow(category);
        assertEquals(CategoryStatus.ACTIVE, window.status());
        assertEquals(null, window.period());
    }
}
