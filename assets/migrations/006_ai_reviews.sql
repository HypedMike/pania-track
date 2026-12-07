-- The AI review of a trail, kept on the device so it can be read again offline and exported.
-- One review per trail; asking again replaces it. The review is JSON (see AiReview in Dart).
CREATE TABLE trail_ai_reviews (
    trail_id   TEXT PRIMARY KEY NOT NULL REFERENCES trails(id) ON DELETE CASCADE,
    created_at TEXT NOT NULL,
    model      TEXT NOT NULL,
    review     TEXT NOT NULL
);
