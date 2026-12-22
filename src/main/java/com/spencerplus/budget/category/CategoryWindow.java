package com.spencerplus.budget.category;

// Where a category stands right now: the period it is showing (null for goals), its status,
// and which window that is (0 is the first; only a yearly temporary category goes past 0).
public record CategoryWindow(
		CategoryPeriod period,
		CategoryStatus status,
		long index
) {}
