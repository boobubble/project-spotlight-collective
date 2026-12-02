import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { supabase } from "@/integrations/supabase/client";
import { hasAuthCallbackError, isRecoveryCallback } from "@/lib/auth-recovery";

const AuthState = createContext({ revision: 0, recovery: false, callbackError: false });

export function ChatAuthState({ children }: { children: ReactNode }) {
  const [revision, setRevision] = useState(0);
  const [recovery, setRecovery] = useState(false);
  const [callbackError, setCallbackError] = useState(false);

  useEffect(() => {
    setRecovery(isRecoveryCallback(window.location.hash));
    setCallbackError(hasAuthCallbackError(window.location.hash, window.location.search));
    const { data } = supabase.auth.onAuthStateChange((event) => {
      if (event === "PASSWORD_RECOVERY") setRecovery(true);
      if (event === "SIGNED_OUT") setRecovery(false);
      if (["SIGNED_IN", "SIGNED_OUT", "USER_UPDATED", "PASSWORD_RECOVERY"].includes(event)) {
        // Avoid calling Auth again while Supabase holds its auth callback lock.
        setTimeout(() => setRevision((current) => current + 1), 0);
      }
    });
    return () => data.subscription.unsubscribe();
  }, []);

  return (
    <AuthState.Provider value={{ revision, recovery, callbackError }}>
      {callbackError ? (
        <p
          role="alert"
          className="border-b border-border bg-background px-4 py-3 text-sm text-alert"
        >
          This email link is invalid or expired. Request a new link and try again.
        </p>
      ) : null}
      {children}
    </AuthState.Provider>
  );
}

export const useChatAuthState = () => useContext(AuthState);
