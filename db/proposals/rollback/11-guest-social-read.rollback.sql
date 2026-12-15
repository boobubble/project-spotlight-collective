-- REVIEW ONLY. Not executed. Undoes proposal 11 exactly: removes the one function it adds.
-- No table, row, policy or other function is touched; guests return to having no social reads.
BEGIN;
DROP FUNCTION IF EXISTS public.social_guest_page(uuid, text, text, integer, uuid);
COMMIT;
