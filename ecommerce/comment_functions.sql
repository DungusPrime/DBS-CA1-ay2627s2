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



-- ============================================
-- get_comments: the full comment thread of one review, in display order.
-- depth 1 = top-level comment, 2 = reply, 3 = reply to a reply, and so on.
-- Deleted comments are masked but kept so their replies stay nested under them.
-- ============================================
CREATE OR REPLACE FUNCTION public.get_comments(
    p_review_id INTEGER,
    p_viewer_id INTEGER DEFAULT NULL
)
RETURNS TABLE (
    comment_id INTEGER,
    review_id INTEGER,
    parent_comment_id INTEGER,
    depth INTEGER,
    member_id INTEGER,
    username TEXT,
    comment_text TEXT,
    is_deleted BOOLEAN,
    created_at TIMESTAMP WITHOUT TIME ZONE,
    is_mine BOOLEAN
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review is required.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.review r WHERE r.id = p_review_id) THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    RETURN QUERY
    WITH RECURSIVE thread AS (
        -- anchor: top-level comments of this review
        SELECT c.id AS cid, 1 AS lvl, ARRAY[c.id] AS path
        FROM public.comment c
        WHERE c.review_id = p_review_id
          AND c.parent_comment_id IS NULL
        UNION ALL
        -- recursive step: replies to comments already in the thread
        SELECT c.id, t.lvl + 1, t.path || c.id
        FROM public.comment c
        JOIN thread t ON c.parent_comment_id = t.cid
    )
    SELECT c.id,
           c.review_id,
           c.parent_comment_id,
           t.lvl,
           CASE WHEN c.is_deleted THEN NULL ELSE c.member_id END,
           CASE WHEN c.is_deleted THEN NULL ELSE m.username::TEXT END,
           CASE WHEN c.is_deleted THEN '[deleted]' ELSE c.comment_text END,
           c.is_deleted,
           c.created_at,
           COALESCE(NOT c.is_deleted AND c.member_id = p_viewer_id, FALSE)
    FROM thread t
    JOIN public.comment c ON c.id = t.cid
    JOIN public.member m ON m.id = c.member_id
    ORDER BY t.path;
END;
$$;


-- ============================================
-- delete_comment: only the owner can delete.
--  * has replies  -> soft delete (shown as [deleted])
--  * no replies   -> removed, plus any soft-deleted ancestors left with no replies
-- Returns 'MARKED_DELETED' or 'REMOVED'.
-- ============================================
CREATE OR REPLACE FUNCTION public.delete_comment(
    p_member_id INTEGER,
    p_comment_id INTEGER
)
RETURNS TEXT
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner INTEGER;
    v_deleted BOOLEAN;
    v_parent INTEGER;
    v_parent_deleted BOOLEAN;
    v_next INTEGER;
BEGIN
    IF p_member_id IS NULL OR p_comment_id IS NULL THEN
        RAISE EXCEPTION 'Member and comment are required.';
    END IF;

    SELECT c.member_id, c.is_deleted, c.parent_comment_id
    INTO v_owner, v_deleted, v_parent
    FROM public.comment c
    WHERE c.id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment does not exist.';
    END IF;

    IF v_deleted THEN
        RAISE EXCEPTION 'This comment has already been deleted.';
    END IF;

    IF v_owner <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own comments.';
    END IF;

    -- Has replies: keep the row as a placeholder
    IF EXISTS (SELECT 1 FROM public.comment c WHERE c.parent_comment_id = p_comment_id) THEN
        UPDATE public.comment SET is_deleted = TRUE WHERE id = p_comment_id;
        RETURN 'MARKED_DELETED';
    END IF;

    -- No replies: remove it, then clear placeholder ancestors left childless
    DELETE FROM public.comment WHERE id = p_comment_id;

    LOOP
        EXIT WHEN v_parent IS NULL;

        SELECT c.is_deleted, c.parent_comment_id
        INTO v_parent_deleted, v_next
        FROM public.comment c
        WHERE c.id = v_parent;

        EXIT WHEN NOT FOUND OR NOT v_parent_deleted;
        EXIT WHEN EXISTS (SELECT 1 FROM public.comment c WHERE c.parent_comment_id = v_parent);

        DELETE FROM public.comment WHERE id = v_parent;
        v_parent := v_next;
    END LOOP;

    RETURN 'REMOVED';
END;
$$;