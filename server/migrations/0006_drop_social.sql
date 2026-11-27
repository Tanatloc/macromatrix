-- Sociale functies weg (27-11-2026): vrienden, battles, groepsuitdagingen, Duo, blokkeren en melden, weekscores en
-- de meldingstokens voor battles. Uitdagingen voor jezelf staan alleen in de app (instelling challenges).
DROP TABLE IF EXISTS challenge_days;
DROP TABLE IF EXISTS challenge_members;
DROP TABLE IF EXISTS challenges;
DROP TABLE IF EXISTS battles;
DROP TABLE IF EXISTS weekly_scores;
DROP TABLE IF EXISTS user_reports;
DROP TABLE IF EXISTS user_blocks;
DROP TABLE IF EXISTS friendships;
DROP TABLE IF EXISTS friend_profiles;
DROP TABLE IF EXISTS notify_tokens;
DROP TABLE IF EXISTS duo_members;
