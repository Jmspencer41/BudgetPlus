package com.spencerplus.budget.budget;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import com.spencerplus.budget.budgetmembers.BudgetMemberRepository;
import com.spencerplus.budget.category.Category;
import com.spencerplus.budget.category.Category.CategoryType;
import com.spencerplus.budget.category.CategoryPeriod;
import com.spencerplus.budget.category.CategoryRepository;
import com.spencerplus.budget.category.CategoryService;
import com.spencerplus.budget.category.CategoryStatus;
import com.spencerplus.budget.category.CategoryWindow;
import com.spencerplus.budget.config.AccessService;
import com.spencerplus.budget.incomesource.IncomeSourceService;

// Budget totals count recurring limits and running temporary categories, never goals or inactive ones.
@ExtendWith(MockitoExtension.class)
class BudgetServiceTotalsTest {

    @Mock private BudgetRepository budgetRepository;
    @Mock private CategoryRepository categoryRepository;
    @Mock private CategoryService categoryService;
    @Mock private BudgetMemberRepository budgetMemberRepository;
    @Mock private IncomeSourceService incomeSourceService;
    @Mock private AccessService accessService;

    private final UUID budgetId = UUID.randomUUID();
    private final CategoryPeriod anyPeriod = new CategoryPeriod(LocalDate.now(), LocalDate.now());

    private Category category(CategoryType type, long cents, CategoryStatus status) {
        Category category = new Category();
        category.setId(UUID.randomUUID());
        category.setCategoryType(type);
        category.setAmountCents(cents);
        if (type != CategoryType.GOAL) { // goals are skipped before their window is ever asked for
            when(categoryService.getCurrentWindow(category)).thenReturn(new CategoryWindow(anyPeriod, status, 0));
        }
        return category;
    }

    private BudgetService service(List<Category> categories) {
        when(categoryRepository.findByBudgetId(budgetId)).thenReturn(categories);
        return new BudgetService(budgetRepository, categoryRepository, categoryService, budgetMemberRepository, incomeSourceService, accessService);
    }

    @Test
    void totalSkipsGoalsAndInactiveTemporaryCategories() {
        BudgetService service = service(List.of(
                category(CategoryType.RECURRING, 100000, CategoryStatus.ACTIVE),
                category(CategoryType.GOAL, 500000, CategoryStatus.ACTIVE),
                category(CategoryType.TEMPORARY, 70000, CategoryStatus.ACTIVE),
                category(CategoryType.TEMPORARY, 90000, CategoryStatus.ENDED),
                category(CategoryType.TEMPORARY, 30000, CategoryStatus.UPCOMING)));

        assertEquals(170000, service.getTotal(budgetId));
    }

    @Test
    void remainingSkipsGoalsAndInactiveTemporaryCategories() {
        Category recurring = category(CategoryType.RECURRING, 100000, CategoryStatus.ACTIVE);
        Category goal = category(CategoryType.GOAL, 500000, CategoryStatus.ACTIVE);
        Category running = category(CategoryType.TEMPORARY, 70000, CategoryStatus.ACTIVE);
        Category ended = category(CategoryType.TEMPORARY, 90000, CategoryStatus.ENDED);
        BudgetService service = service(List.of(recurring, goal, running, ended));
        when(categoryService.getRemainingAmount(recurring.getId())).thenReturn(40000L);
        when(categoryService.getRemainingAmount(running.getId())).thenReturn(-5000L);

        assertEquals(35000, service.getRemainingBalance(budgetId));
    }
}
