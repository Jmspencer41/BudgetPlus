package com.spencerplus.budget.category;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import com.spencerplus.budget.category.Category.CategoryType;
import com.spencerplus.budget.category.Category.Frequency;

// The date math and the rules for temporary categories. Needs no database or Spring.
class TemporaryCategoryTest {

    private final CategoryService service = new CategoryService(null, null, null);

    private static LocalDate d(String date) {
        return LocalDate.parse(date);
    }

    private CategoryWindow yearly(String start, String end, String today) {
        return service.getTemporaryWindow(d(start), d(end), true, d(today));
    }

    private CategoryWindow once(String start, String end, String today) {
        return service.getTemporaryWindow(d(start), end == null ? null : d(end), false, d(today));
    }

    // ---------- yearly windows ----------

    @Test
    void yearlyInsideTheWindowIsActive() {
        CategoryWindow window = yearly("2026-10-01", "2026-12-31", "2026-11-15");
        assertEquals(CategoryStatus.ACTIVE, window.status());
        assertEquals(d("2026-10-01"), window.period().start());
        assertEquals(d("2026-12-31"), window.period().end());
        assertEquals(0, window.index());
    }

    @Test
    void yearlyOnTheFirstAndLastDayIsStillActive() {
        assertEquals(CategoryStatus.ACTIVE, yearly("2026-10-01", "2026-12-31", "2026-10-01").status());
        assertEquals(CategoryStatus.ACTIVE, yearly("2026-10-01", "2026-12-31", "2026-12-31").status());
    }

    @Test
    void yearlyBetweenWindowsShowsNextYearAsUpcoming() {
        CategoryWindow window = yearly("2026-10-01", "2026-12-31", "2027-01-10");
        assertEquals(CategoryStatus.UPCOMING, window.status());
        assertEquals(d("2027-10-01"), window.period().start());
        assertEquals(d("2027-12-31"), window.period().end());
        assertEquals(1, window.index());
    }

    @Test
    void yearlyComesBackTheNextYear() {
        CategoryWindow window = yearly("2026-10-01", "2026-12-31", "2027-11-15");
        assertEquals(CategoryStatus.ACTIVE, window.status());
        assertEquals(d("2027-10-01"), window.period().start());
        assertEquals(1, window.index());
    }

    @Test
    void yearlyBeforeTheFirstWindowIsUpcoming() {
        CategoryWindow window = yearly("2026-10-01", "2026-12-31", "2026-06-01");
        assertEquals(CategoryStatus.UPCOMING, window.status());
        assertEquals(d("2026-10-01"), window.period().start());
        assertEquals(0, window.index());
    }

    @Test
    void yearlyWindowThatCrossesNewYearIsActiveInJanuary() {
        CategoryWindow window = yearly("2026-11-15", "2027-02-15", "2027-01-05");
        assertEquals(CategoryStatus.ACTIVE, window.status());
        assertEquals(d("2026-11-15"), window.period().start());
        assertEquals(d("2027-02-15"), window.period().end());
        assertEquals(0, window.index());
    }

    @Test
    void yearlyWindowThatCrossesNewYearIsUpcomingAfterItEnds() {
        CategoryWindow window = yearly("2026-11-15", "2027-02-15", "2027-03-01");
        assertEquals(CategoryStatus.UPCOMING, window.status());
        assertEquals(d("2027-11-15"), window.period().start());
        assertEquals(d("2028-02-15"), window.period().end());
        assertEquals(1, window.index());
    }

    @Test
    void yearlyLeapDayEndClampsInOtherYears() {
        // Feb 29 2028 plus a year is Feb 28 2029, the same clamping the recurring periods use
        CategoryWindow last = yearly("2028-02-01", "2028-02-29", "2029-02-28");
        assertEquals(CategoryStatus.ACTIVE, last.status());
        assertEquals(d("2029-02-28"), last.period().end());
        assertEquals(CategoryStatus.UPCOMING, yearly("2028-02-01", "2028-02-29", "2029-03-01").status());
    }

    // ---------- one time windows ----------

    @Test
    void oneTimeBeforeItStartsIsUpcoming() {
        CategoryWindow window = once("2026-12-01", "2026-12-31", "2026-11-20");
        assertEquals(CategoryStatus.UPCOMING, window.status());
        assertEquals(d("2026-12-01"), window.period().start());
    }

    @Test
    void oneTimeInsideAndOnTheLastDayIsActive() {
        assertEquals(CategoryStatus.ACTIVE, once("2026-12-01", "2026-12-31", "2026-12-10").status());
        assertEquals(CategoryStatus.ACTIVE, once("2026-12-01", "2026-12-31", "2026-12-31").status());
    }

    @Test
    void oneTimeAfterItEndsIsEndedAndKeepsItsWindow() {
        CategoryWindow window = once("2026-12-01", "2026-12-31", "2027-01-01");
        assertEquals(CategoryStatus.ENDED, window.status());
        assertEquals(d("2026-12-01"), window.period().start());
        assertEquals(d("2026-12-31"), window.period().end());
    }

    @Test
    void oneTimeWithNoEndStaysActiveForever() {
        CategoryWindow window = once("2026-12-01", null, "2031-06-15");
        assertEquals(CategoryStatus.ACTIVE, window.status());
        assertNull(window.period().end());
    }

    // ---------- rules ----------

    private void assertBadRequest(CategoryType type, Frequency frequency, LocalDate anchor, LocalDate end, boolean repeats) {
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> service.validateSchedule(type, frequency, anchor, end, repeats));
        assertEquals(HttpStatus.BAD_REQUEST, error.getStatusCode());
    }

    @Test
    void validTemporaryCategoriesPass() {
        assertBadRequest(CategoryType.TEMPORARY, null, d("2026-12-01"), null, false); // an end date is required
        assertDoesNotThrow(() -> service.validateSchedule(CategoryType.TEMPORARY, null, d("2026-12-01"), d("2026-12-01"), false)); // one day
        assertDoesNotThrow(() -> service.validateSchedule(CategoryType.TEMPORARY, null, d("2026-10-01"), d("2026-12-31"), true));
        assertDoesNotThrow(() -> service.validateSchedule(CategoryType.TEMPORARY, null, d("2026-10-01"), d("2027-09-30"), true)); // longest allowed
    }

    @Test
    void temporaryNeedsAStartDateAndNoFrequency() {
        assertBadRequest(CategoryType.TEMPORARY, null, null, null, false);
        assertBadRequest(CategoryType.TEMPORARY, Frequency.MONTHLY, d("2026-12-01"), null, false);
    }

    @Test
    void temporaryEndCannotBeBeforeStart() {
        assertBadRequest(CategoryType.TEMPORARY, null, d("2026-12-01"), d("2026-11-30"), false);
    }

    @Test
    void repeatingNeedsAnEndAndMustBeShorterThanAYear() {
        assertBadRequest(CategoryType.TEMPORARY, null, d("2026-10-01"), null, true);
        assertBadRequest(CategoryType.TEMPORARY, null, d("2026-10-01"), d("2027-10-01"), true); // a full year would touch the next window
    }

    @Test
    void onlyTemporaryCategoriesHaveAnEndOrRepeat() {
        assertBadRequest(CategoryType.RECURRING, Frequency.MONTHLY, d("2026-12-01"), d("2026-12-31"), false);
        assertBadRequest(CategoryType.RECURRING, Frequency.MONTHLY, d("2026-12-01"), null, true);
        assertBadRequest(CategoryType.GOAL, null, null, d("2026-12-31"), false);
        assertBadRequest(CategoryType.GOAL, null, null, null, true);
    }

    @Test
    void existingRulesStillApply() {
        assertBadRequest(CategoryType.RECURRING, null, d("2026-12-01"), null, false);
        assertBadRequest(CategoryType.GOAL, Frequency.MONTHLY, null, null, false);
        assertDoesNotThrow(() -> service.validateSchedule(CategoryType.RECURRING, Frequency.MONTHLY, d("2026-12-01"), null, false));
        assertDoesNotThrow(() -> service.validateSchedule(CategoryType.GOAL, null, null, null, false));
    }
}
