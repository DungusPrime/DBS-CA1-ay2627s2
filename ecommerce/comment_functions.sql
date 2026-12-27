-- ============================================
-- COMMENT FUNCTIONS
-- ============================================

-- create_comment: p_parent_comment_id NULL = top-level comment, otherwise a reply.
-- Returns the id of the new comment.
CREATE OR REPLACE FUNCTION public.create_comment(
    p_member_id INTEGER,
    p_review_id INTEGER,
    p_parent_comment_id INTEGER,
    p_comment_text TEXT
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_review_owner INTEGER;
    v_parent_review INTEGER;
    v_parent_member INTEGER;
    v_parent_deleted BOOLEAN;
    v_comment_id INTEGER;
BEGIN
    IF p_member_id IS NULL OR p_review_id IS NULL THEN
        RAISE EXCEPTION 'Member and review are required.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    SELECT member_id INTO v_review_owner FROM public.review WHERE id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    IF p_comment_text IS NULL OR LENGTH(TRIM(p_comment_text)) = 0 THEN
        RAISE EXCEPTION 'Comment text cannot be empty.';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        -- Top-level comment: the review author may not comment on their own review
        IF v_review_owner = p_member_id THEN
            RAISE EXCEPTION 'You cannot comment on your own review. You can reply to other members'' comments instead.';
        END IF;
    ELSE
        -- Reply: validate the parent comment
        SELECT review_id, member_id, is_deleted
        INTO v_parent_review, v_parent_member, v_parent_deleted
        FROM public.comment
        WHERE id = p_parent_comment_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'The comment you are replying to does not exist.';
        END IF;

        IF v_parent_review <> p_review_id THEN
            RAISE EXCEPTION 'The comment you are replying to does not belong to this review.';
        END IF;

        IF v_parent_deleted THEN
            RAISE EXCEPTION 'You cannot reply to a deleted comment.';
        END IF;

        -- The review author may only reply to comments made by other members
        IF p_member_id = v_review_owner AND v_parent_member = v_review_owner THEN
            RAISE EXCEPTION 'As the review author, you can only reply to comments made by other members.';
        END IF;
    END IF;

    INSERT INTO public.comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (p_review_id, p_member_id, p_parent_comment_id, TRIM(p_comment_text))
    RETURNING id INTO v_comment_id;

    RETURN v_comment_id;
END;
$$;