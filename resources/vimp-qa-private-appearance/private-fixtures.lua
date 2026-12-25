-- Trusted local operator configuration; never fill from network or user input.
-- Copy this resource only to your isolated local-visual disposable QA lab.
-- Populate real verified per-model clothing fixtures here.
QAPrivateAppearanceFixtures = {
    -- Wardrobe SLOTLOCK requires exact locked and replacement item tables
    -- {hash,variant,category}, distinct worn slots. PROFILE requires approved
    -- batch plus disposable baseline. No player wardrobe fixtures shipped.
    -- Documented SDK example name; validated against IsModelValid/IsModelAnObject
    -- at runtime. Bench is NOT a genuine pickup/bag/hat or a visual certificate.
    bench = {kind='prop', model='prop_bench_01a'},
    -- For a validated model actually observed in your own game, add an entry
    -- of shape {kind='prop', modelKey=<exact Lua uint64 integer literal>}.
    -- Install the same recorded key in both lab clients. Do not use rounded
    -- floating-point or guessed keys; no placeholder key is supplied.
}
