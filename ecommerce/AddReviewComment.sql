-- ============================================
-- REVIEW AND COMMENT TABLES
-- ============================================

DROP TABLE IF EXISTS public.comment CASCADE;
DROP TABLE IF EXISTS public.review CASCADE;

-- ============================================
-- REVIEW: one review per member per product
-- ============================================
CREATE TABLE public.review (
    id SERIAL PRIMARY KEY,
    member_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    rating INTEGER NOT NULL,
    review_text TEXT NOT NULL,
    created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_review_member FOREIGN KEY (member_id) REFERENCES public.member(id),
    CONSTRAINT fk_review_product FOREIGN KEY (product_id) REFERENCES public.product(id),
    CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5),
    CONSTRAINT chk_review_text CHECK (LENGTH(TRIM(review_text)) > 0),
    CONSTRAINT uq_review_member_product UNIQUE (member_id, product_id)
);

-- ============================================
-- COMMENT: supports replies via parent_comment_id (NULL = top-level)
-- Deleting a comment with replies is a soft delete (is_deleted = TRUE).
-- The delete_comment function removes a thread physically once every
-- comment in it has been deleted.
-- ============================================
CREATE TABLE public.comment (
    id SERIAL PRIMARY KEY,
    review_id INTEGER NOT NULL,
    member_id INTEGER NOT NULL,
    parent_comment_id INTEGER,
    comment_text TEXT NOT NULL,
    is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_comment_review FOREIGN KEY (review_id)
        REFERENCES public.review(id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_member FOREIGN KEY (member_id)
        REFERENCES public.member(id),
    CONSTRAINT chk_comment_text CHECK (LENGTH(TRIM(comment_text)) > 0),
    -- Needed so replies can reference (id, review_id) together
    CONSTRAINT uq_comment_id_review UNIQUE (id, review_id),
    -- A reply must belong to the same review as its parent
    CONSTRAINT fk_comment_parent FOREIGN KEY (parent_comment_id, review_id)
        REFERENCES public.comment(id, review_id) ON DELETE CASCADE
);

CREATE INDEX idx_comment_review ON public.comment(review_id);
CREATE INDEX idx_comment_parent ON public.comment(parent_comment_id);

CREATE INDEX idx_review_product ON public.review(product_id);