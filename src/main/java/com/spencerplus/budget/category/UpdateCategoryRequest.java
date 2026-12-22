package com.spencerplus.budget.category;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;
import com.spencerplus.budget.category.Category.CategoryType;
import com.spencerplus.budget.category.Category.Frequency;

import java.time.LocalDate;

// Same fields as CreateCategoryRequest minus budgetId: a category stays in the budget it was made in.
public record UpdateCategoryRequest(
    @NotBlank @Size(max = 100) String name,
    @NotNull CategoryType categoryType,
    Frequency frequency,
    @Positive long amountCents,
    LocalDate anchorDate,
    LocalDate endDate,
    boolean repeatsYearly
) {}
