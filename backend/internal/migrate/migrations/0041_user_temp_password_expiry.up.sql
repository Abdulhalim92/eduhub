-- 0041_user_temp_password_expiry — срок действия временного пароля (Q-023, SYS-ACC-010, BR-025): 24 часа
-- с момента выдачи. Nullable: NULL = срок не задан (легаси-учётки), гейт к ним не применяется. Истёкший
-- временный пароль нельзя использовать ни для входа, ни для смены — требуется повторная выдача.
ALTER TABLE users ADD COLUMN temp_password_expires_at TIMESTAMPTZ;
