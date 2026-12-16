import { z } from "zod";

export const CHAT_THEME_KEYS = [
  "boobubble_default_chat",
  "discord",
  "yahoo_messenger",
  "whatsapp",
  "cyber_neon",
  "minimal_modern",
  "vip_gold",
  "gaming_arena",
] as const;

export const chatThemeSchema = z.enum(CHAT_THEME_KEYS);
export type ChatThemeKey = z.infer<typeof chatThemeSchema>;
export type ChatThemeVariant = "classic" | "modern" | "square";

export const DEFAULT_CHAT_THEME: ChatThemeKey = "boobubble_default_chat";
export const CHAT_THEME_PREFERENCE_KEY = "yaarzo_chatroom_theme";

export function isChatThemeKey(value: unknown): value is ChatThemeKey {
  return chatThemeSchema.safeParse(value).success;
}

export const CHAT_THEMES: ReadonlyArray<{
  key: ChatThemeKey;
  name: string;
  description: string;
  variant: ChatThemeVariant;
  accent: string;
  gradient: string;
}> = [
  {
    key: "boobubble_default_chat",
    name: "BooBubble Default Chat",
    description: "The original Yaarzo chat identity with a fresh lime accent.",
    variant: "modern",
    accent: "#7ed321",
    gradient: "linear-gradient(135deg, #7ed321, #24b47e)",
  },
  {
    key: "discord",
    name: "Discord",
    description: "Deep charcoal surfaces with familiar blurple highlights.",
    variant: "modern",
    accent: "#5865f2",
    gradient: "linear-gradient(135deg, #5865f2, #404eed)",
  },
  {
    key: "yahoo_messenger",
    name: "Yahoo Messenger",
    description: "A nostalgic violet, magenta and sunset-orange messenger look.",
    variant: "classic",
    accent: "#9b20bd",
    gradient: "linear-gradient(135deg, #7b0099, #c200a0 60%, #ff9100)",
  },
  {
    key: "whatsapp",
    name: "WhatsApp",
    description: "Calm green accents and distinct outgoing conversation bubbles.",
    variant: "modern",
    accent: "#25d366",
    gradient: "linear-gradient(135deg, #25d366, #128c7e)",
  },
  {
    key: "cyber_neon",
    name: "Cyber Neon",
    description: "Electric cyan, violet and pink light over a dark surface.",
    variant: "modern",
    accent: "#22d3ee",
    gradient: "linear-gradient(135deg, #22d3ee, #a855f7 60%, #ec4899)",
  },
  {
    key: "minimal_modern",
    name: "Minimal Modern",
    description: "Quiet monochrome, clean borders and barely-there shadows.",
    variant: "square",
    accent: "#64748b",
    gradient: "linear-gradient(135deg, #111827, #94a3b8)",
  },
  {
    key: "vip_gold",
    name: "VIP Gold",
    description: "Dark luxe surfaces, brushed gold accents and a restrained shimmer.",
    variant: "classic",
    accent: "#d4af37",
    gradient: "linear-gradient(135deg, #d4af37, #f5e08c 50%, #d4af37)",
  },
  {
    key: "gaming_arena",
    name: "Gaming Arena",
    description: "An esports-inspired space with a violet, cyan and magenta grid glow.",
    variant: "modern",
    accent: "#a855f7",
    gradient: "linear-gradient(135deg, #22d3ee, #a855f7 48%, #ec4899)",
  },
];
