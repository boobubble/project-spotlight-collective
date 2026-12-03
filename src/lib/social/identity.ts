import { useEffect, useState } from "react";
import { supabase } from "@/integrations/supabase/client";
import { useChatAuthState } from "@/components/chat/auth-state";
export function useSocialIdentity() {
  const { revision } = useChatAuthState();
  const [state, setState] = useState<{ revision: number; id: string | null }>();
  useEffect(() => {
    let alive = true;
    void supabase.auth
      .getUser()
      .then(({ data, error }) => {
        if (alive) setState({ revision, id: error ? null : (data.user?.id ?? null) });
      })
      .catch(() => {
        if (alive) setState({ revision, id: null });
      });
    return () => {
      alive = false;
    };
  }, [revision]);
  return { revision, id: state?.revision === revision ? state.id : undefined };
}
