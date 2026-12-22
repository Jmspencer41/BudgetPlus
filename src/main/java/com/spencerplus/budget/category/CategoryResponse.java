package com.spencerplus.budget.category;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.UUID;
import com.spencerplus.budget.category.Category.CategoryType;
import com.spencerplus.budget.category.Category.Frequency;

public record CategoryResponse(
		
		UUID id,
		UUID budgetId,
		String name,
		CategoryType categoryType,
		Frequency frequency,
		long amountCents,
		LocalDateTime createdAt,
		LocalDate anchorDate,
		LocalDate periodStart, 
		LocalDate periodEnd, // null for goals, and for a temporary category with no end date
		LocalDate endDate, // temporary only: the saved last day of the window
		boolean repeatsYearly,
		CategoryStatus status // ACTIVE for recurring categories and goals
		
) {
	
	public static CategoryResponse fromEntity(Category category, CategoryWindow window) {
		
		LocalDate periodStart = null; 
		LocalDate periodEnd = null;
		if (window.period() != null) { 
			periodStart = window.period().start();
			periodEnd = window.period().end();
		}
		
		return new CategoryResponse(
				category.getId(),
				category.getBudgetId(),
				category.getName(),
				category.getCategoryType(),
				category.getFrequency(),
				category.getAmountCents(),
				category.getCreatedAt(),
				category.getAnchorDate(),
				periodStart, 
				periodEnd,
				category.getEndDate(),
				category.isRepeatsYearly(),
				window.status()
		);
	
	}
	
}
