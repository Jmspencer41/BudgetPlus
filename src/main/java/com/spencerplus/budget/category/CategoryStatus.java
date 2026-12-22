package com.spencerplus.budget.category;

// Worked out from today's date every time a category is read, never stored.
// Recurring categories and goals are always ACTIVE.
public enum CategoryStatus { ACTIVE, UPCOMING, ENDED }
