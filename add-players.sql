-- DOMjudge provision 30 player teams & accounts
SET FOREIGN_KEY_CHECKS = 0;
START TRANSACTION;

-- player1
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player1', 3, 1, 'player1' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player1');
SET @tid_1 = (SELECT teamid FROM team WHERE name = 'player1' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player1', 'player1', '$2y$12$Fh2KZgKJbrLzsmgu.davpubMqw0/KODhLHNpmW7PHiWPfVO2fDz9a', 1, @tid_1 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player1');
UPDATE user SET password = '$2y$12$Fh2KZgKJbrLzsmgu.davpubMqw0/KODhLHNpmW7PHiWPfVO2fDz9a', teamid = @tid_1, enabled = 1 WHERE username = 'player1';
SET @uid_1 = (SELECT userid FROM user WHERE username = 'player1' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_1, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_1 AND roleid = 3);

-- player2
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player2', 3, 1, 'player2' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player2');
SET @tid_2 = (SELECT teamid FROM team WHERE name = 'player2' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player2', 'player2', '$2y$12$owZdlMwT2lBfaEPb2W8vb.RTfq117Ow6jl0gOK8l77hy4DVne1Wbu', 1, @tid_2 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player2');
UPDATE user SET password = '$2y$12$owZdlMwT2lBfaEPb2W8vb.RTfq117Ow6jl0gOK8l77hy4DVne1Wbu', teamid = @tid_2, enabled = 1 WHERE username = 'player2';
SET @uid_2 = (SELECT userid FROM user WHERE username = 'player2' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_2, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_2 AND roleid = 3);

-- player3
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player3', 3, 1, 'player3' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player3');
SET @tid_3 = (SELECT teamid FROM team WHERE name = 'player3' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player3', 'player3', '$2y$12$c092XGgvBIxX8gSUr.tS9OLIsV/KzrNiGcURGRjkA9I/OHji6xkuq', 1, @tid_3 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player3');
UPDATE user SET password = '$2y$12$c092XGgvBIxX8gSUr.tS9OLIsV/KzrNiGcURGRjkA9I/OHji6xkuq', teamid = @tid_3, enabled = 1 WHERE username = 'player3';
SET @uid_3 = (SELECT userid FROM user WHERE username = 'player3' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_3, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_3 AND roleid = 3);

-- player4
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player4', 3, 1, 'player4' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player4');
SET @tid_4 = (SELECT teamid FROM team WHERE name = 'player4' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player4', 'player4', '$2y$12$Wci/zpzLqcpgh56un4sMSOCHZL9NM9jdFvzAYWAvM78k//NKFb6XW', 1, @tid_4 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player4');
UPDATE user SET password = '$2y$12$Wci/zpzLqcpgh56un4sMSOCHZL9NM9jdFvzAYWAvM78k//NKFb6XW', teamid = @tid_4, enabled = 1 WHERE username = 'player4';
SET @uid_4 = (SELECT userid FROM user WHERE username = 'player4' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_4, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_4 AND roleid = 3);

-- player5
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player5', 3, 1, 'player5' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player5');
SET @tid_5 = (SELECT teamid FROM team WHERE name = 'player5' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player5', 'player5', '$2y$12$cwyCJsxwttNCm5BTilV2o.Ey6TdAoM3Xtd0bE1dCIl3BZ3.sc1eO.', 1, @tid_5 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player5');
UPDATE user SET password = '$2y$12$cwyCJsxwttNCm5BTilV2o.Ey6TdAoM3Xtd0bE1dCIl3BZ3.sc1eO.', teamid = @tid_5, enabled = 1 WHERE username = 'player5';
SET @uid_5 = (SELECT userid FROM user WHERE username = 'player5' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_5, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_5 AND roleid = 3);

-- player6
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player6', 3, 1, 'player6' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player6');
SET @tid_6 = (SELECT teamid FROM team WHERE name = 'player6' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player6', 'player6', '$2y$12$Y4m4i2fyEcBpl/57UWnQiOkBCiwOxR1VEwbZP3iSgW4wPOHRJ00d6', 1, @tid_6 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player6');
UPDATE user SET password = '$2y$12$Y4m4i2fyEcBpl/57UWnQiOkBCiwOxR1VEwbZP3iSgW4wPOHRJ00d6', teamid = @tid_6, enabled = 1 WHERE username = 'player6';
SET @uid_6 = (SELECT userid FROM user WHERE username = 'player6' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_6, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_6 AND roleid = 3);

-- player7
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player7', 3, 1, 'player7' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player7');
SET @tid_7 = (SELECT teamid FROM team WHERE name = 'player7' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player7', 'player7', '$2y$12$he71gqQeTMY23HuPY6j4VuoOKupKh9ydiR6cHu5tiPgz9BOj38f2m', 1, @tid_7 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player7');
UPDATE user SET password = '$2y$12$he71gqQeTMY23HuPY6j4VuoOKupKh9ydiR6cHu5tiPgz9BOj38f2m', teamid = @tid_7, enabled = 1 WHERE username = 'player7';
SET @uid_7 = (SELECT userid FROM user WHERE username = 'player7' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_7, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_7 AND roleid = 3);

-- player8
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player8', 3, 1, 'player8' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player8');
SET @tid_8 = (SELECT teamid FROM team WHERE name = 'player8' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player8', 'player8', '$2y$12$CNVqOsMvWBHCaZzL6EzpCuSBV8v0kN8sCvXhMINmzP3MNc2J8aPDe', 1, @tid_8 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player8');
UPDATE user SET password = '$2y$12$CNVqOsMvWBHCaZzL6EzpCuSBV8v0kN8sCvXhMINmzP3MNc2J8aPDe', teamid = @tid_8, enabled = 1 WHERE username = 'player8';
SET @uid_8 = (SELECT userid FROM user WHERE username = 'player8' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_8, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_8 AND roleid = 3);

-- player9
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player9', 3, 1, 'player9' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player9');
SET @tid_9 = (SELECT teamid FROM team WHERE name = 'player9' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player9', 'player9', '$2y$12$KoHa.T4/9/2HVkjpGm0jDu3YFHovjgK87xCRfrN2JbuhWWdhSKUhm', 1, @tid_9 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player9');
UPDATE user SET password = '$2y$12$KoHa.T4/9/2HVkjpGm0jDu3YFHovjgK87xCRfrN2JbuhWWdhSKUhm', teamid = @tid_9, enabled = 1 WHERE username = 'player9';
SET @uid_9 = (SELECT userid FROM user WHERE username = 'player9' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_9, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_9 AND roleid = 3);

-- player10
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player10', 3, 1, 'player10' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player10');
SET @tid_10 = (SELECT teamid FROM team WHERE name = 'player10' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player10', 'player10', '$2y$12$GxNpA5AWaIfFwVkfvf8of.7FgeQG/P83rXnNkQalbJ6qR32YNxhJ2', 1, @tid_10 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player10');
UPDATE user SET password = '$2y$12$GxNpA5AWaIfFwVkfvf8of.7FgeQG/P83rXnNkQalbJ6qR32YNxhJ2', teamid = @tid_10, enabled = 1 WHERE username = 'player10';
SET @uid_10 = (SELECT userid FROM user WHERE username = 'player10' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_10, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_10 AND roleid = 3);

-- player11
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player11', 3, 1, 'player11' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player11');
SET @tid_11 = (SELECT teamid FROM team WHERE name = 'player11' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player11', 'player11', '$2y$12$.MoLhPQZoowZmnZW3IuCfeGH3Id7eUaonc0wdiHqtOjbgyfykhRH6', 1, @tid_11 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player11');
UPDATE user SET password = '$2y$12$.MoLhPQZoowZmnZW3IuCfeGH3Id7eUaonc0wdiHqtOjbgyfykhRH6', teamid = @tid_11, enabled = 1 WHERE username = 'player11';
SET @uid_11 = (SELECT userid FROM user WHERE username = 'player11' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_11, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_11 AND roleid = 3);

-- player12
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player12', 3, 1, 'player12' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player12');
SET @tid_12 = (SELECT teamid FROM team WHERE name = 'player12' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player12', 'player12', '$2y$12$nQ8AWtyUl6aLeXKJTkPX.eZP8x01aTbfjoYihVMlsQYgu2b2/c4He', 1, @tid_12 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player12');
UPDATE user SET password = '$2y$12$nQ8AWtyUl6aLeXKJTkPX.eZP8x01aTbfjoYihVMlsQYgu2b2/c4He', teamid = @tid_12, enabled = 1 WHERE username = 'player12';
SET @uid_12 = (SELECT userid FROM user WHERE username = 'player12' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_12, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_12 AND roleid = 3);

-- player13
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player13', 3, 1, 'player13' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player13');
SET @tid_13 = (SELECT teamid FROM team WHERE name = 'player13' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player13', 'player13', '$2y$12$lcVPrRdpHRWrjcPsgrJR6eD932I7/XMZKIXxE4kPyfwAHkA7A6j6C', 1, @tid_13 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player13');
UPDATE user SET password = '$2y$12$lcVPrRdpHRWrjcPsgrJR6eD932I7/XMZKIXxE4kPyfwAHkA7A6j6C', teamid = @tid_13, enabled = 1 WHERE username = 'player13';
SET @uid_13 = (SELECT userid FROM user WHERE username = 'player13' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_13, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_13 AND roleid = 3);

-- player14
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player14', 3, 1, 'player14' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player14');
SET @tid_14 = (SELECT teamid FROM team WHERE name = 'player14' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player14', 'player14', '$2y$12$ugpdUaqsMK2nDxecaYvScO1Vv3gqmB7yVpAJGHv6jzFsxTI6lnKLW', 1, @tid_14 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player14');
UPDATE user SET password = '$2y$12$ugpdUaqsMK2nDxecaYvScO1Vv3gqmB7yVpAJGHv6jzFsxTI6lnKLW', teamid = @tid_14, enabled = 1 WHERE username = 'player14';
SET @uid_14 = (SELECT userid FROM user WHERE username = 'player14' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_14, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_14 AND roleid = 3);

-- player15
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player15', 3, 1, 'player15' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player15');
SET @tid_15 = (SELECT teamid FROM team WHERE name = 'player15' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player15', 'player15', '$2y$12$UY61OR.hPCIbC8ng8AziY.dugXIJcrcCXyYfKtGyU9C0VOSXI0gce', 1, @tid_15 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player15');
UPDATE user SET password = '$2y$12$UY61OR.hPCIbC8ng8AziY.dugXIJcrcCXyYfKtGyU9C0VOSXI0gce', teamid = @tid_15, enabled = 1 WHERE username = 'player15';
SET @uid_15 = (SELECT userid FROM user WHERE username = 'player15' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_15, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_15 AND roleid = 3);

-- player16
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player16', 3, 1, 'player16' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player16');
SET @tid_16 = (SELECT teamid FROM team WHERE name = 'player16' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player16', 'player16', '$2y$12$v1hKZnDjImulITVkpLYTRO/wA8KmbPkiseGAwoTSjuRzd4fQG/5Tq', 1, @tid_16 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player16');
UPDATE user SET password = '$2y$12$v1hKZnDjImulITVkpLYTRO/wA8KmbPkiseGAwoTSjuRzd4fQG/5Tq', teamid = @tid_16, enabled = 1 WHERE username = 'player16';
SET @uid_16 = (SELECT userid FROM user WHERE username = 'player16' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_16, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_16 AND roleid = 3);

-- player17
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player17', 3, 1, 'player17' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player17');
SET @tid_17 = (SELECT teamid FROM team WHERE name = 'player17' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player17', 'player17', '$2y$12$8v8gCAWNgwKgMRB/NiNYCeT3ZXMVqvJ7SCB4BoChS1IRJxBruw.M2', 1, @tid_17 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player17');
UPDATE user SET password = '$2y$12$8v8gCAWNgwKgMRB/NiNYCeT3ZXMVqvJ7SCB4BoChS1IRJxBruw.M2', teamid = @tid_17, enabled = 1 WHERE username = 'player17';
SET @uid_17 = (SELECT userid FROM user WHERE username = 'player17' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_17, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_17 AND roleid = 3);

-- player18
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player18', 3, 1, 'player18' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player18');
SET @tid_18 = (SELECT teamid FROM team WHERE name = 'player18' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player18', 'player18', '$2y$12$XTWl1ClAPLR2AS9LIdg6.e0bu7dnNpRici/r4LSUITJxM8eyBtHWq', 1, @tid_18 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player18');
UPDATE user SET password = '$2y$12$XTWl1ClAPLR2AS9LIdg6.e0bu7dnNpRici/r4LSUITJxM8eyBtHWq', teamid = @tid_18, enabled = 1 WHERE username = 'player18';
SET @uid_18 = (SELECT userid FROM user WHERE username = 'player18' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_18, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_18 AND roleid = 3);

-- player19
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player19', 3, 1, 'player19' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player19');
SET @tid_19 = (SELECT teamid FROM team WHERE name = 'player19' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player19', 'player19', '$2y$12$U5K.7xnaXkHNWztWs573COt5Q35R0ffFRfYMie2AkcV48aNwMg2Mm', 1, @tid_19 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player19');
UPDATE user SET password = '$2y$12$U5K.7xnaXkHNWztWs573COt5Q35R0ffFRfYMie2AkcV48aNwMg2Mm', teamid = @tid_19, enabled = 1 WHERE username = 'player19';
SET @uid_19 = (SELECT userid FROM user WHERE username = 'player19' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_19, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_19 AND roleid = 3);

-- player20
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player20', 3, 1, 'player20' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player20');
SET @tid_20 = (SELECT teamid FROM team WHERE name = 'player20' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player20', 'player20', '$2y$12$.jcCcXSD6NZ3DNlOelWf6u58k0/Bv4bHCy1CkUkZGVQw5VnWwhTzi', 1, @tid_20 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player20');
UPDATE user SET password = '$2y$12$.jcCcXSD6NZ3DNlOelWf6u58k0/Bv4bHCy1CkUkZGVQw5VnWwhTzi', teamid = @tid_20, enabled = 1 WHERE username = 'player20';
SET @uid_20 = (SELECT userid FROM user WHERE username = 'player20' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_20, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_20 AND roleid = 3);

-- player21
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player21', 3, 1, 'player21' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player21');
SET @tid_21 = (SELECT teamid FROM team WHERE name = 'player21' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player21', 'player21', '$2y$12$eiKH6ytOG.ByiNJtR2IBcO2dFv8DIDKf/fIk5dTE6QGgyhJchbepC', 1, @tid_21 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player21');
UPDATE user SET password = '$2y$12$eiKH6ytOG.ByiNJtR2IBcO2dFv8DIDKf/fIk5dTE6QGgyhJchbepC', teamid = @tid_21, enabled = 1 WHERE username = 'player21';
SET @uid_21 = (SELECT userid FROM user WHERE username = 'player21' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_21, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_21 AND roleid = 3);

-- player22
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player22', 3, 1, 'player22' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player22');
SET @tid_22 = (SELECT teamid FROM team WHERE name = 'player22' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player22', 'player22', '$2y$12$1BwUQwaUbG80lVok75.5yOQvC3Ao/ep9ZumqOVR5MD7Q7CL9qmO9i', 1, @tid_22 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player22');
UPDATE user SET password = '$2y$12$1BwUQwaUbG80lVok75.5yOQvC3Ao/ep9ZumqOVR5MD7Q7CL9qmO9i', teamid = @tid_22, enabled = 1 WHERE username = 'player22';
SET @uid_22 = (SELECT userid FROM user WHERE username = 'player22' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_22, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_22 AND roleid = 3);

-- player23
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player23', 3, 1, 'player23' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player23');
SET @tid_23 = (SELECT teamid FROM team WHERE name = 'player23' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player23', 'player23', '$2y$12$J62p4Gl.HZGjQYZ3cg52PeOGwmud.NZ8XxklHuvYP/RxpppCN2YHK', 1, @tid_23 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player23');
UPDATE user SET password = '$2y$12$J62p4Gl.HZGjQYZ3cg52PeOGwmud.NZ8XxklHuvYP/RxpppCN2YHK', teamid = @tid_23, enabled = 1 WHERE username = 'player23';
SET @uid_23 = (SELECT userid FROM user WHERE username = 'player23' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_23, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_23 AND roleid = 3);

-- player24
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player24', 3, 1, 'player24' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player24');
SET @tid_24 = (SELECT teamid FROM team WHERE name = 'player24' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player24', 'player24', '$2y$12$iYq03SamdCnPlDkcpIiv0OH1o02rXwV.d4UrN04D6hF1z7Q1/SxYi', 1, @tid_24 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player24');
UPDATE user SET password = '$2y$12$iYq03SamdCnPlDkcpIiv0OH1o02rXwV.d4UrN04D6hF1z7Q1/SxYi', teamid = @tid_24, enabled = 1 WHERE username = 'player24';
SET @uid_24 = (SELECT userid FROM user WHERE username = 'player24' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_24, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_24 AND roleid = 3);

-- player25
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player25', 3, 1, 'player25' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player25');
SET @tid_25 = (SELECT teamid FROM team WHERE name = 'player25' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player25', 'player25', '$2y$12$kHLaLkURHFpMBH1u.0ZYdu4busOhn6fKVhEbjXKczKQToJjwhw/na', 1, @tid_25 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player25');
UPDATE user SET password = '$2y$12$kHLaLkURHFpMBH1u.0ZYdu4busOhn6fKVhEbjXKczKQToJjwhw/na', teamid = @tid_25, enabled = 1 WHERE username = 'player25';
SET @uid_25 = (SELECT userid FROM user WHERE username = 'player25' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_25, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_25 AND roleid = 3);

-- player26
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player26', 3, 1, 'player26' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player26');
SET @tid_26 = (SELECT teamid FROM team WHERE name = 'player26' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player26', 'player26', '$2y$12$2J/bhl/gCr6Y3FJIF78ML.YMvVTLLZBYmD31me9hqWx0U.iBrD/.O', 1, @tid_26 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player26');
UPDATE user SET password = '$2y$12$2J/bhl/gCr6Y3FJIF78ML.YMvVTLLZBYmD31me9hqWx0U.iBrD/.O', teamid = @tid_26, enabled = 1 WHERE username = 'player26';
SET @uid_26 = (SELECT userid FROM user WHERE username = 'player26' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_26, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_26 AND roleid = 3);

-- player27
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player27', 3, 1, 'player27' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player27');
SET @tid_27 = (SELECT teamid FROM team WHERE name = 'player27' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player27', 'player27', '$2y$12$eAa3mT3it4o9A8GO0F4KkuAdm26Ly4kUUdecOp1LliPaYildJlc.6', 1, @tid_27 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player27');
UPDATE user SET password = '$2y$12$eAa3mT3it4o9A8GO0F4KkuAdm26Ly4kUUdecOp1LliPaYildJlc.6', teamid = @tid_27, enabled = 1 WHERE username = 'player27';
SET @uid_27 = (SELECT userid FROM user WHERE username = 'player27' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_27, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_27 AND roleid = 3);

-- player28
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player28', 3, 1, 'player28' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player28');
SET @tid_28 = (SELECT teamid FROM team WHERE name = 'player28' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player28', 'player28', '$2y$12$l5gYsgdlDr4qlrtE2g4lhO1plQcNgIUgbTvgWq0f5oQSxhA65QGf6', 1, @tid_28 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player28');
UPDATE user SET password = '$2y$12$l5gYsgdlDr4qlrtE2g4lhO1plQcNgIUgbTvgWq0f5oQSxhA65QGf6', teamid = @tid_28, enabled = 1 WHERE username = 'player28';
SET @uid_28 = (SELECT userid FROM user WHERE username = 'player28' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_28, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_28 AND roleid = 3);

-- player29
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player29', 3, 1, 'player29' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player29');
SET @tid_29 = (SELECT teamid FROM team WHERE name = 'player29' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player29', 'player29', '$2y$12$ZAEudq4SqNtXjIfE.WW0quzop8hZKMMQLLHvu99T.18S23d2e59GK', 1, @tid_29 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player29');
UPDATE user SET password = '$2y$12$ZAEudq4SqNtXjIfE.WW0quzop8hZKMMQLLHvu99T.18S23d2e59GK', teamid = @tid_29, enabled = 1 WHERE username = 'player29';
SET @uid_29 = (SELECT userid FROM user WHERE username = 'player29' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_29, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_29 AND roleid = 3);

-- player30
INSERT INTO team (name, categoryid, enabled, externalid) SELECT 'player30', 3, 1, 'player30' WHERE NOT EXISTS (SELECT 1 FROM team WHERE name = 'player30');
SET @tid_30 = (SELECT teamid FROM team WHERE name = 'player30' LIMIT 1);
INSERT INTO user (username, name, password, enabled, teamid) SELECT 'player30', 'player30', '$2y$12$f.JDbKH5aSUpD4MAyORjde4f3ZwMobIDtCNmoXDymmNiDdL4Rcice', 1, @tid_30 WHERE NOT EXISTS (SELECT 1 FROM user WHERE username = 'player30');
UPDATE user SET password = '$2y$12$f.JDbKH5aSUpD4MAyORjde4f3ZwMobIDtCNmoXDymmNiDdL4Rcice', teamid = @tid_30, enabled = 1 WHERE username = 'player30';
SET @uid_30 = (SELECT userid FROM user WHERE username = 'player30' LIMIT 1);
INSERT INTO userrole (userid, roleid) SELECT @uid_30, 3 WHERE NOT EXISTS (SELECT 1 FROM userrole WHERE userid = @uid_30 AND roleid = 3);

COMMIT;
SET FOREIGN_KEY_CHECKS = 1;


-- Ensure all player teams have externalid populated for DOMjudge API serialization
UPDATE team SET externalid = name WHERE externalid IS NULL OR externalid = "";
