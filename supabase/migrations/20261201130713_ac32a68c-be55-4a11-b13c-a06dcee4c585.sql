DROP POLICY IF EXISTS "Signed-in users read profiles" ON public.profiles;

CREATE POLICY "Profiles visible to people you share a room or DM with"
ON public.profiles
FOR SELECT TO authenticated
USING (
  id = (select auth.uid())
  OR (select public.chat_is_staff())
  OR EXISTS (
    SELECT 1 FROM public.chat_room_members rm
    WHERE rm.user_id = profiles.id
      AND public.chat_can_read_room(rm.room_id)
  )
  OR EXISTS (
    SELECT 1 FROM public.chat_conversation_members cm
    WHERE cm.user_id = profiles.id
      AND public.chat_is_conversation_member(cm.conversation_id)
  )
);