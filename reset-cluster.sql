-- ==============================================================================
-- DOMJUDGE CLUSTER RESET SCRIPT
-- Purges contests, resets users (admin, tbk, judgehost, spectator), sets passwords
-- ==============================================================================

SET FOREIGN_KEY_CHECKS = 0;

-- 1. PURGE ALL CONTEST DATA, SUBMISSIONS, AND JUDGINGS
DELETE FROM submission_file;
DELETE FROM judging_run_output;
DELETE FROM judging_run;
DELETE FROM judging;
DELETE FROM submission;
DELETE FROM judgetask;
DELETE FROM queuetask;
DELETE FROM scorecache;
DELETE FROM rankcache;
DELETE FROM balloon;
DELETE FROM clarification;
DELETE FROM event;
DELETE FROM rejudging;
DELETE FROM internal_error;
DELETE FROM removed_interval;
DELETE FROM external_run;
DELETE FROM external_judgement;
DELETE FROM external_source_warning;
DELETE FROM external_contest_source;
DELETE FROM contestteamcategoryformedals;
DELETE FROM contestteamcategory;
DELETE FROM contestteam;
DELETE FROM contestproblem;
DELETE FROM contestlanguage;
DELETE FROM contest_problemset_content;
DELETE FROM team_unread;
DELETE FROM debug_package;
DELETE FROM sessions;
DELETE FROM contest;

-- 2. PURGE OBSOLETE / DEMO TEAMS
DELETE FROM team;

-- 3. USER MANAGEMENT: KEEP ONLY 'admin', 'tbk', 'judgehost'
DELETE FROM user WHERE username NOT IN ('admin', 'tbk', 'judgehost', 'spectator');
DELETE FROM userrole WHERE userid NOT IN (SELECT userid FROM user);

-- 4. UPDATE ADMIN PASSWORD TO 22038570
-- Password hash generated with PHP password_hash("22038570", PASSWORD_BCRYPT)
UPDATE user 
SET password = '$2y$12$UQKtYynvOD3UxREQTH0krehl41jH5dMzx5eJfqmt50mCIDLh6Fez.',
    enabled = 1
WHERE username = 'admin';

-- Ensure admin has role 'admin' (roleid = 1)
INSERT INTO userrole (userid, roleid)
SELECT u.userid, 1 FROM user u WHERE u.username = 'admin'
AND NOT EXISTS (SELECT 1 FROM userrole ur WHERE ur.userid = u.userid AND ur.roleid = 1);

-- 5. ENSURE 'tbk' USER IS ACTIVE WITH ADMIN ROLE
INSERT INTO user (username, name, enabled)
SELECT 'tbk', 'tbk', 1
WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'tbk');

INSERT INTO userrole (userid, roleid)
SELECT u.userid, 1 FROM user u WHERE u.username = 'tbk'
AND NOT EXISTS (SELECT 1 FROM userrole ur WHERE ur.userid = u.userid AND ur.roleid = 1);

-- 6. ENSURE 'judgehost' SYSTEM USER IS ACTIVE WITH JUDGEHOST ROLE (roleid = 5)
INSERT INTO user (username, name, enabled)
SELECT 'judgehost', 'User for judgedaemons', 1
WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'judgehost');

INSERT INTO userrole (userid, roleid)
SELECT u.userid, 5 FROM user u WHERE u.username = 'judgehost'
AND NOT EXISTS (SELECT 1 FROM userrole ur WHERE ur.userid = u.userid AND ur.roleid = 5);

-- 7. CREATE 'spectator' ACCOUNT (Public / View-Only: API Reader, NO Jury Role)
-- Keeps the scoreboard FROZEN during freeze time (cannot view unfrozen jury standings)
-- Password hash generated with PHP password_hash("spectator", PASSWORD_BCRYPT)
INSERT INTO user (username, name, email, password, enabled)
SELECT 'spectator', 'Spectator', NULL, '$2y$12$MHRNLpDFLry.XhTb65eB4.BNowrTumy1fncql7.C2oOLG66R8g0p2', 1
WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'spectator');

UPDATE user 
SET password = '$2y$12$MHRNLpDFLry.XhTb65eB4.BNowrTumy1fncql7.C2oOLG66R8g0p2',
    name = 'Spectator',
    enabled = 1
WHERE username = 'spectator';

-- Remove jury role if previously granted to prevent viewing unfrozen scoreboard
DELETE FROM userrole 
WHERE userid = (SELECT userid FROM user WHERE username = 'spectator') 
AND roleid = 2;

-- Assign api_reader role (roleid = 6) only
INSERT INTO userrole (userid, roleid)
SELECT u.userid, 6 FROM user u WHERE u.username = 'spectator'
AND NOT EXISTS (SELECT 1 FROM userrole ur WHERE ur.userid = u.userid AND ur.roleid = 6);

SET FOREIGN_KEY_CHECKS = 1;
