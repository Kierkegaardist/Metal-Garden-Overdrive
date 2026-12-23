return [==[
-- The radio's words. Write under a name, one thing said to a row; several rows are said in turn.
-- Quotes, commas and accents need no care. Rows starting with -- are notes and are never shown.
-- A long row splits into pages by itself. An empty name says nothing.
-- Write [name pick] to say only ONE of its rows each time, going round.
-- {attempt} and {integrity} become numbers where the note says so.
-- Leave the first and the last row of this file as they are.
-- To check it and put it in the game: double-click tools/Check radio lines.cmd

-- ==================== THE PENITENT ====================

-- 2 s in, once a visit (not after a death)
[op_sector_entry]

-- straight after penitent_phase_shift
[op_next_objective]

-- first time within 85 m, once a visit
[op_boss_approach]

-- straight after penitent_final_complete
[op_boss_defeated]

-- 28 s on that goal, 4 shots that do nothing, or G
[nudge_penitent_pylon_t1]

-- 62 s, 9 shots, 3 tries of its own with no clamp lost, or G again
[nudge_penitent_pylon_t2]

-- 28 s on that goal, 4 shots that do nothing, or G
[nudge_penitent_clamp_t1]

-- 62 s, 9 shots, 3 tries of its own with no clamp lost, or G again
[nudge_penitent_clamp_t2]

-- 28 s on that goal, 4 shots that do nothing, or G
[nudge_penitent_drone_t1]

-- 62 s, 9 shots, 3 tries of its own with no clamp lost, or G again
[nudge_penitent_drone_t2]

-- each later try at itself; has {attempt}
[penitent_bleed_loop]

-- it first turns the saw on itself, once a visit
[penitent_hijack_intro]

-- last pylon down
[penitent_phase_shift]

-- a clamp comes off; has {attempt}, {integrity}
[penitent_new_minimum]

-- a drone sets off to weld a clamp back
[penitent_do_not_repair]

-- it finishes itself; has {attempt}
[penitent_final_complete]

-- the firmware stops it, with the surge
[firmware_interlock_lock]

-- a shot drone is replaced
[firmware_drone_deploy]

-- last clamp off, the ending starts
[firmware_override_err]

-- ==================== THE SCRAPE ====================

-- 2 s in, once a visit
[op_scrape_entry]

-- the ship turns to that act, not on a restart from its checkpoint
[op_scrape_act2]

-- the ship turns to that act, not on a restart from its checkpoint
[op_scrape_act3]

-- the last act is won
[op_scrape_won]

-- 45 s with nothing broken, 4 shots at a gold heart (guns do nothing to it), or G
[nudge_scrape_act1_t1]

-- 90 s, 9 shots, 2 chances at the bell heart missed, or G again
[nudge_scrape_act1_t2]

-- 45 s with nothing broken, 4 shots at a gold heart (guns do nothing to it), or G
[nudge_scrape_act2_t1]

-- 90 s, 9 shots, 2 chances at the bell heart missed, or G again
[nudge_scrape_act2_t2]

-- 45 s with nothing broken, 4 shots at a gold heart (guns do nothing to it), or G
[nudge_scrape_act3_t1]

-- 90 s, 9 shots, 2 chances at the bell heart missed, or G again
[nudge_scrape_act3_t2]

-- crew land on the deck; at most every 45 s, never over someone else
[enemy_patrol_intercept]

-- one of the crew sees you and takes aim; at most every 60 s, never over someone else
[enemy_alert_intercept]

]==]
