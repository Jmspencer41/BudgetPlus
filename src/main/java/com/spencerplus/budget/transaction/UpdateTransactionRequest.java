package com.spencerplus.budget.transaction;

import java.time.LocalDate;
import java.util.UUID;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

// Same fields as CreateTransactionRequest. categoryId can point at a different category in the same budget to move it.
public record UpdateTransactionRequest(
		@NotNull UUID categoryId,
		@Size(max = 100, message = "Store names can be up to 100 characters") String merchantName, // null or blank clears the store
		@Size(max = 255) String description,
		@Positive long amountCents,
		@NotNull LocalDate transactionDate
	) {}
