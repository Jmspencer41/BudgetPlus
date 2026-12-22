-- Temporary categories: a budget for a window of dates (a Christmas fund, a one-off purchase).
-- anchor_date is the window's first day, end_date its last day (null = no end yet).
-- repeats_yearly makes the same window come back every year, so it needs an end_date.
ALTER TABLE categories ADD COLUMN end_date DATE;
ALTER TABLE categories ADD COLUMN repeats_yearly BOOLEAN NOT NULL DEFAULT false;

-- Replaces chk_categories_anchor_date from V6, which only knew RECURRING and GOAL.
ALTER TABLE categories DROP CONSTRAINT chk_categories_anchor_date;
ALTER TABLE categories ADD CONSTRAINT chk_categories_schedule CHECK (
    (category_type = 'RECURRING' AND anchor_date IS NOT NULL AND end_date IS NULL AND NOT repeats_yearly)
    OR (category_type = 'GOAL' AND anchor_date IS NULL AND end_date IS NULL AND NOT repeats_yearly)
    OR (category_type = 'TEMPORARY' AND anchor_date IS NOT NULL AND frequency IS NULL
        AND (end_date IS NULL OR end_date >= anchor_date)
        AND (NOT repeats_yearly OR end_date IS NOT NULL))
);
