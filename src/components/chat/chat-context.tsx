import { createContext, useContext, type ReactNode } from "react";

import { useYaarzoChat, type YaarzoChatState } from "@/hooks/use-yaarzo-chat";

const ChatContext = createContext<YaarzoChatState | null>(null);

export function ChatProvider({ children }: { children: ReactNode }) {
  const chat = useYaarzoChat();
  return <ChatContext.Provider value={chat}>{children}</ChatContext.Provider>;
}

export function useChat(): YaarzoChatState {
  const ctx = useContext(ChatContext);
  if (!ctx) throw new Error("useChat must be used inside ChatProvider");
  return ctx;
}

/** Returns the chat state when a ChatProvider is present, otherwise null. */
export function useOptionalChat(): YaarzoChatState | null {
  return useContext(ChatContext);
}
