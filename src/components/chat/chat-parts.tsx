import { BrandLogo } from "@/components/branding/brand-logo";
import { SocialLoginButtons } from "./social-login-buttons";
import { memo, useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import {
  CheckCheck,
  LogOut,
  MessageCircle,
  Paperclip,
  RotateCw,
  Send,
  Users,
  X,
} from "lucide-react";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { supabase } from "@/integrations/supabase/client";
import type { UiMessage, YaarzoChatState } from "@/hooks/use-yaarzo-chat";
import { useChat } from "./chat-context";
import { MessageActions, ProfileSettings } from "./chat-tools";
import { MessageAttachment } from "./message-attachment";
import { useAttachmentQueue } from "@/hooks/use-attachment-queue";
import { EmojiPicker } from "./emoji-picker";
import { insertComposerEmoji } from "@/lib/chat/composer-emoji";
import { DraftImages } from "./draft-images";
import { useChatAuthState } from "./auth-state";
import {
  nextScrollPosition,
  resizedScrollPosition,
  type ScrollSnapshot,
} from "@/lib/chat/scroll-anchor";
import { useServerFn } from "@tanstack/react-start";
import {
  discardChatAttachment,
  getChatAttachmentAvailability,
  uploadChatAttachment,
} from "@/lib/chat/chat.functions";
import { ATTACHMENT_MAX_COUNT } from "@/lib/chat/attachments";

const initials = (name: string) => name.trim().slice(0, 2).toUpperCase() || "YZ";

function Avatar({ name, guest }: { name: string; guest?: boolean }) {
  return (
    <div
      className={`flex size-8 shrink-0 items-center justify-center rounded-full border text-[10px] font-extrabold ${guest ? "border-border bg-secondary text-muted-foreground" : "border-primary/50 bg-primary/15 text-primary"}`}
    >
      {initials(name)}
    </div>
  );
}

/* ---------- Sidebar account card ---------- */
export function ChatAccountCard({ onOpenProfile }: { onOpenProfile?: (() => void) | undefined }) {
  const { me, signOut } = useChat();
  const label = me.kind === "none" ? "Guest" : me.name;
  const sub =
    me.kind === "user" ? "Signed in" : me.kind === "guest" ? "Guest session" : "Not signed in";
  return (
    <div className="flex items-center gap-2 rounded-md border border-sidebar-border bg-background/35 px-2 py-1.5">
      <Button
        variant="ghost"
        type="button"
        onClick={onOpenProfile}
        className="h-auto min-w-0 flex-1 justify-start gap-2 p-0 text-left"
        aria-label="Open my profile"
      >
        {me.kind === "none" ? (
          <div className="flex size-8 items-center justify-center rounded-full border border-border bg-secondary text-muted-foreground">
            <Users className="size-4" />
          </div>
        ) : (
          <Avatar name={label} guest={me.kind === "guest"} />
        )}
        <div className="min-w-0 flex-1">
          <p className="truncate text-[11px] font-bold text-foreground">{label}</p>
          <p className="truncate text-[8px] text-muted-foreground">{sub}</p>
        </div>
      </Button>
      {me.kind !== "none" ? (
        <Button
          variant="ghost"
          size="icon"
          onClick={() => void signOut()}
          aria-label={me.kind === "user" ? "Logout" : "End guest session"}
          title={me.kind === "user" ? "Logout" : "End guest session"}
          className="size-8 text-muted-foreground"
        >
          <LogOut />
        </Button>
      ) : null}
    </div>
  );
}

/* ---------- Profile panel body: sign in, sign up, guest ---------- */
export function ProfileAccount({
  initialMode = "guest",
  publicAccount = false,
}: { initialMode?: "guest" | "signin" | "signup" | undefined; publicAccount?: boolean } = {}) {
  const { me, meLoaded, joinAsGuest, signOut } = useChat();
  const [mode, setMode] = useState<"guest" | "signin" | "signup" | "forgot">(initialMode);
  const [nickname, setNickname] = useState("");
  const [gender, setGender] = useState<"male" | "female" | "other">("other");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState<string | null>(null);

  if (meLoaded === false)
    return (
      <p role="status" className="text-xs text-muted-foreground">
        Checking account…
      </p>
    );

  if (me.kind === "user" || (me.kind === "guest" && mode !== "signup" && !publicAccount)) {
    return (
      <>
        <h2 className="max-w-full truncate text-sm font-extrabold text-foreground">{me.name}</h2>
        <p className="mt-1 text-[9px] text-muted-foreground">
          {me.kind === "user" ? "Signed in" : "Guest session · public rooms only"}
        </p>
        <ProfileSettings />
        <Button
          onClick={() => void signOut()}
          className="accent-button mt-4 h-8 w-full text-[10px]"
        >
          {me.kind === "user" ? "Logout" : "End guest session"}
        </Button>
      </>
    );
  }

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setNote(null);
    try {
      if (mode === "guest") {
        const err = await joinAsGuest(nickname, gender);
        if (err) setNote(err);
      } else if (mode === "forgot") {
        const { error } = await supabase.auth.resetPasswordForEmail(email, {
          redirectTo: `${window.location.origin}/reset-password`,
        });
        setNote(error ? error.message : "Check your email for a password reset link.");
      } else if (mode === "signin") {
        const { error } = await supabase.auth.signInWithPassword({ email, password });
        if (error)
          setNote(
            error.message === "Invalid login credentials"
              ? "Email or password is incorrect."
              : error.message,
          );
      } else {
        const { data, error } = await supabase.auth.signUp({
          email,
          password,
          options: {
            data: { display_name: displayName || email.split("@")[0] },
            emailRedirectTo: `${window.location.origin}/chatroom`,
          },
        });
        if (error) setNote(error.message);
        else if (!data.session)
          setNote(
            "Check your email to confirm your account. Once confirmed, open Yaarzo from the homepage.",
          );
      }
    } catch {
      setNote("Unable to connect. Please try again.");
    } finally {
      setBusy(false);
    }
  };

  const field = "h-8 bg-background/55 text-[11px]";
  return (
    <form onSubmit={submit} className="w-full text-left">
      <div className="mb-4 flex justify-center">
        <BrandLogo />
      </div>
      <h2 className="text-center text-sm font-extrabold text-foreground">Join Yaarzo</h2>
      {publicAccount ? (
        <div className="mt-3 grid grid-cols-2 gap-1">
          {(["signin", "signup"] as const).map((m) => (
            <Button
              key={m}
              type="button"
              variant="ghost"
              onClick={() => {
                setMode(m);
                setNote(null);
              }}
              data-on={mode === m}
              className="h-7 rounded-md border border-border px-1 text-[9px] font-bold text-muted-foreground data-[on=true]:bg-secondary data-[on=true]:text-primary"
            >
              {m === "signin" ? "Sign in" : "Sign up"}
            </Button>
          ))}
        </div>
      ) : null}
      <div className="mt-3 space-y-2">
        {mode === "guest" ? (
          <>
            <Input
              aria-label="Nickname"
              placeholder="Nickname"
              value={nickname}
              onChange={(e) => setNickname(e.target.value)}
              className={field}
              required
              minLength={2}
              maxLength={24}
            />
            <Select value={gender} onValueChange={(v) => setGender(v as typeof gender)}>
              <SelectTrigger aria-label="Gender" className={`${field} w-full`}>
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value="male">Male</SelectItem>
                <SelectItem value="female">Female</SelectItem>
                <SelectItem value="other">Other</SelectItem>
              </SelectContent>
            </Select>
          </>
        ) : (
          <>
            {mode === "signup" ? (
              <Input
                aria-label="Display name"
                placeholder="Display name"
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
                className={field}
                maxLength={40}
              />
            ) : null}
            <Input
              aria-label="Email"
              type="email"
              placeholder="Email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              className={field}
              required
            />
            {mode !== "forgot" ? (
              <Input
                aria-label="Password"
                type="password"
                placeholder="Password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                className={field}
                required
                minLength={6}
              />
            ) : null}
          </>
        )}
      </div>
      {note ? (
        <p role="status" className="mt-2 text-[10px] leading-4 text-alert">
          {note}
        </p>
      ) : null}
      <Button type="submit" disabled={busy} className="accent-button mt-3 h-8 w-full text-[10px]">
        {mode === "guest"
          ? "Join as guest"
          : mode === "signin"
            ? "Sign in"
            : mode === "forgot"
              ? "Send reset link"
              : "Create account"}
      </Button>
      {mode === "signin" || mode === "signup" ? <SocialLoginButtons /> : null}
      {mode === "signin" ? (
        <Button
          type="button"
          variant="link"
          onClick={() => {
            setMode("forgot");
            setNote(null);
          }}
          className="mt-1 w-full text-[10px]"
        >
          Forgot password?
        </Button>
      ) : null}
    </form>
  );
}

/* ---------- Members panel body ---------- */
export function MembersList({ onOpenDm }: { onOpenDm: (userId: string, name: string) => void }) {
  const { presence, me, target } = useChat();
  const [q, setQ] = useState("");
  const list = presence.filter((p) => p.name.toLowerCase().includes(q.toLowerCase()));
  if (me.kind === "none" || !target?.roomId) {
    return (
      <div className="flex flex-1 flex-col items-center justify-center px-7 text-center">
        <div className="mb-4 flex size-14 items-center justify-center rounded-full border border-border bg-secondary text-muted-foreground">
          <Users className="size-6" />
        </div>
        <h3 className="text-sm font-bold text-foreground">
          {me.kind === "none" ? "Join to see who's here" : "Members show in rooms"}
        </h3>
        <p className="mt-2 text-xs leading-5 text-muted-foreground">
          {me.kind === "none"
            ? "Join as a guest from your profile."
            : "Open a chatroom to see who's online."}
        </p>
      </div>
    );
  }
  return (
    <>
      <div className="border-b border-border p-2.5">
        <Input
          aria-label="Search room members"
          placeholder="Search members…"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          className="h-8 bg-background/45 text-[9px]"
        />
      </div>
      <div className="min-h-0 flex-1 overflow-y-auto p-2" aria-label="Online members">
        <p className="mb-1 px-1 text-[8px] font-extrabold uppercase text-muted-foreground">
          Online · {list.length}
        </p>
        {list.map((p) => {
          const canDm = me.kind === "user" && !p.isGuest && p.userId && p.userId !== me.id;
          return (
            <div
              key={p.key}
              className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-2 rounded-md px-1 py-1.5 hover:bg-secondary/50"
            >
              <Avatar name={p.name} guest={p.isGuest} />
              <div className="min-w-0">
                <p className="truncate text-[11px] font-bold text-foreground">{p.name}</p>
                <p className="truncate text-[8px] text-muted-foreground">
                  {p.isGuest ? "Guest" : "Member"} · {p.status}
                </p>
              </div>
              {canDm ? (
                <Button
                  variant="ghost"
                  size="icon"
                  onClick={() => {
                    if (p.userId) onOpenDm(p.userId, p.name);
                  }}
                  aria-label={`Message ${p.name}`}
                  title={`Message ${p.name}`}
                  className="size-7 text-muted-foreground"
                >
                  <MessageCircle />
                </Button>
              ) : (
                <span className="size-2 rounded-full bg-success" aria-hidden="true" />
              )}
            </div>
          );
        })}
      </div>
    </>
  );
}

/* ---------- Room & DM switcher (lives in the chip bar) ---------- */
export function RoomChips({ showDms }: { showDms: boolean }) {
  const { rooms, conversations, target, setTarget, me } = useChat();
  const chip =
    "topic-chip h-6 shrink-0 rounded-full border-border bg-secondary/55 px-2.5 text-[9px] text-muted-foreground hover:text-foreground data-[on=true]:border-primary/60 data-[on=true]:text-primary";
  if (showDms) {
    if (me.kind !== "user")
      return (
        <span className="text-[10px] text-muted-foreground">
          A registered account is required for direct messages.
        </span>
      );
    if (!conversations.length)
      return (
        <span className="text-[10px] text-muted-foreground">
          No conversations yet — tap the message icon next to a member.
        </span>
      );
    return (
      <>
        {conversations.map((c) => (
          <Button
            key={c.id}
            variant="outline"
            size="sm"
            data-on={target?.conversationId === c.id}
            onClick={() => setTarget({ roomId: null, conversationId: c.id, title: c.otherName })}
            className={chip}
          >
            {c.otherName}
            {c.unread > 0 ? (
              <span className="ml-1 font-bold text-highlight">{c.unread}</span>
            ) : null}
          </Button>
        ))}
      </>
    );
  }
  return (
    <>
      {rooms.map((r) => (
        <Button
          key={r.id}
          variant="outline"
          size="sm"
          data-on={target?.roomId === r.id}
          onClick={() => setTarget({ roomId: r.id, conversationId: null, title: r.name })}
          className={chip}
        >
          {r.name}
        </Button>
      ))}
    </>
  );
}

/* ---------- Message feed ---------- */
const MessageRow = memo(function MessageRow({
  m,
  quoted,
  read,
  isUser,
  sendMessage,
  toggleReaction,
}: {
  m: UiMessage;
  quoted: UiMessage | undefined;
  read: boolean;
  isUser: boolean;
  sendMessage: YaarzoChatState["sendMessage"];
  toggleReaction: YaarzoChatState["toggleReaction"];
}) {
  return (
    <div
      className={`group grid grid-cols-[auto_minmax(0,1fr)_auto] gap-2 rounded-lg px-2 py-1.5 ${m.state === "failed" ? "bg-alert/10" : ""}`}
    >
      <Avatar name={m.senderName} guest={!!m.senderGuestId} />
      <div className="min-w-0">
        <div className="flex min-w-0 flex-wrap items-baseline gap-x-2">
          <span className="truncate text-[11px] font-extrabold text-foreground">
            {m.senderName}
          </span>
          {m.senderGuestId ? (
            <span className="text-[8px] font-bold uppercase text-muted-foreground">Guest</span>
          ) : null}
          <time className="shrink-0 text-[9px] text-muted-foreground" dateTime={m.createdAt}>
            {new Date(m.createdAt).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
          </time>
        </div>
        {m.replyToId ? (
          <blockquote className="my-1 truncate border-l-2 border-primary/60 pl-2 text-[10px] text-muted-foreground">
            {quoted
              ? `${quoted.senderName}: ${quoted.deletedAt ? "Message removed" : quoted.body}`
              : "Earlier message"}
          </blockquote>
        ) : null}
        <p
          className={`whitespace-pre-wrap [overflow-wrap:anywhere] text-[12px] leading-5 ${m.deletedAt ? "italic text-muted-foreground" : "text-foreground"}`}
        >
          {m.deletedAt ? "Message removed" : m.body}
        </p>
        {m.editedAt && !m.deletedAt ? (
          <p className="text-[9px] text-muted-foreground">Edited</p>
        ) : null}
        {!m.deletedAt && !m.state
          ? (m.attachments ?? []).map((file) => (
              <MessageAttachment key={file.id} attachment={file} />
            ))
          : null}
        {read && !m.state ? (
          <span className="inline-flex items-center gap-1 text-[9px] text-cyan">
            <CheckCheck className="size-3" /> Read
          </span>
        ) : null}
        {m.state === "pending" ? (
          <p className="text-[9px] text-muted-foreground">Sending…</p>
        ) : null}
        {m.state === "failed" ? (
          <Button
            variant="ghost"
            type="button"
            onClick={() => void sendMessage(m.body ?? "", m)}
            className="mt-0.5 h-auto gap-1 p-0 text-[9px] font-bold text-alert"
          >
            <RotateCw className="size-3" /> Not sent — retry
          </Button>
        ) : null}
        {m.reactions.length ? (
          <div className="mt-1 flex flex-wrap gap-1">
            {m.reactions.map((r) => (
              <Button
                variant="outline"
                key={r.emoji}
                type="button"
                disabled={!isUser}
                onClick={() => void toggleReaction(m.id, r.emoji)}
                className={`h-5 rounded-full border px-1.5 text-[10px] ${r.mine ? "border-primary/60 bg-primary/15" : "border-border bg-secondary/55"}`}
              >
                {r.emoji} {r.count}
              </Button>
            ))}
          </div>
        ) : null}
      </div>
      <MessageActions message={m} />
    </div>
  );
});

export function ChatFeed({ showDms = false }: { showDms?: boolean }) {
  const {
    messages,
    me,
    meLoaded,
    target,
    hasOlder,
    loadingOlder,
    loadOlder,
    receipts,
    sendMessage,
    toggleReaction,
  } = useChat();
  const byId = useMemo(() => new Map(messages.map((message) => [message.id, message])), [messages]);
  const readSeq = receipts.reduce((max, pointer) => Math.max(max, pointer.last_read_seq), 0);
  const end = useRef<HTMLDivElement>(null);
  const scroll = useRef<ScrollSnapshot>({
    firstId: null,
    lastId: null,
    height: 0,
    top: 0,
    nearBottom: true,
  });
  useEffect(() => {
    const main = end.current?.closest("main");
    if (!main) {
      end.current?.scrollIntoView({ block: "end" });
      return;
    }
    const last = messages.at(-1);
    const position = nextScrollPosition(scroll.current, {
      firstId: messages[0]?.id ?? null,
      lastId: last?.id ?? null,
      height: main.scrollHeight,
      ownPending:
        last?.state === "pending" && last.senderUserId === (me.kind === "user" ? me.id : null),
    });
    if (position !== null) main.scrollTop = position;
    const update = () => {
      scroll.current = {
        firstId: messages[0]?.id ?? null,
        lastId: last?.id ?? null,
        height: main.scrollHeight,
        top: main.scrollTop,
        nearBottom: main.scrollHeight - main.scrollTop - main.clientHeight < 80,
      };
    };
    update();
    main.addEventListener("scroll", update);
    const resize = new ResizeObserver(() => {
      main.scrollTop = resizedScrollPosition(scroll.current, main.scrollHeight);
      update();
    });
    resize.observe(main);
    return () => {
      main.removeEventListener("scroll", update);
      resize.disconnect();
    };
  }, [messages, me]);

  if (showDms && !target?.conversationId)
    return <p className="m-auto text-sm text-muted-foreground">Choose a conversation.</p>;
  if (meLoaded && me.kind === "none") {
    return (
      <div className="empty-state m-auto max-w-xs text-center">
        <div className="mx-auto mb-4 flex size-14 items-center justify-center rounded-xl border border-primary/45 bg-primary/10 text-primary shadow-brand">
          <MessageCircle className="size-6" />
        </div>
        <h2 className="text-base font-extrabold text-foreground">Join the conversation</h2>
        <p className="mt-2 text-[11px] leading-5 text-muted-foreground">
          Join as a guest from your profile to read and send messages.
        </p>
      </div>
    );
  }
  if (!messages.length) {
    return (
      <div className="empty-state m-auto max-w-xs text-center">
        <div className="mx-auto mb-4 flex size-14 items-center justify-center rounded-xl border border-primary/45 bg-primary/10 text-primary shadow-brand">
          <MessageCircle className="size-6" />
        </div>
        <h2 className="text-base font-extrabold text-foreground">
          {target ? `No messages in ${target.title} yet` : "Loading rooms…"}
        </h2>
        <p className="mt-2 text-[11px] leading-5 text-muted-foreground">
          Say hello to start the conversation.
        </p>
      </div>
    );
  }
  return (
    <div className="w-full min-w-0 space-y-0.5" aria-label="Messages" role="log">
      {hasOlder ? (
        <Button
          variant="ghost"
          className="mx-auto flex h-8 text-xs"
          disabled={loadingOlder}
          onClick={() => void loadOlder()}
        >
          Load earlier messages
        </Button>
      ) : null}
      {messages.map((m) => (
        <MessageRow
          key={m.id}
          m={m}
          quoted={m.replyToId ? byId.get(m.replyToId) : undefined}
          read={
            m.seq <= readSeq &&
            ((me.kind === "user" && m.senderUserId === me.id) ||
              (me.kind === "guest" && m.senderGuestId === me.id))
          }
          isUser={me.kind === "user"}
          sendMessage={sendMessage}
          toggleReaction={toggleReaction}
        />
      ))}
      <div ref={end} />
    </div>
  );
}

/* ---------- Composer ---------- */
export function ChatComposer({ enabled = true }: { enabled?: boolean }) {
  const { me, target, sendMessage, error, notifyTyping, typing, reply, setReply, canSend } =
    useChat();
  const [text, setText] = useState("");
  const textRef = useRef("");
  const textarea = useRef<HTMLTextAreaElement>(null);
  const [emojiOpen, setEmojiOpen] = useState(false);
  const [emojiError, setEmojiError] = useState<string | null>(null);
  const [available, setAvailable] = useState(false);
  const fileInput = useRef<HTMLInputElement>(null);
  const { revision } = useChatAuthState();
  const checkStorage = useServerFn(getChatAttachmentAvailability);
  const upload = useServerFn(uploadChatAttachment);
  const discard = useServerFn(discardChatAttachment);
  const targetKey = `${revision}:${me.kind === "none" ? "none" : me.id}:${target?.roomId ?? target?.conversationId ?? "none"}`;
  const currentTarget = useRef(targetKey);
  currentTarget.current = targetKey;
  const queue = useAttachmentQueue({
    scope: targetKey,
    upload: async (file) => {
      const data = new FormData();
      data.set("file", file);
      if (target?.roomId) data.set("roomId", target.roomId);
      if (target?.conversationId) data.set("conversationId", target.conversationId);
      return upload({ data });
    },
    discard: (path) => discard({ data: { path } }),
  });
  useEffect(() => {
    let cancelled = false;
    setText("");
    textRef.current = "";
    setEmojiOpen(false);
    setEmojiError(null);
    setAvailable(false);
    if (me.kind === "user")
      void checkStorage()
        .then((result) => {
          if (!cancelled) setAvailable(result.available);
        })
        .catch(() => undefined);
    return () => {
      cancelled = true;
    };
  }, [targetKey, me.kind, checkStorage]);
  function selectFiles(selected: FileList | null) {
    if (!selected || !target || me.kind !== "user" || !available) return;
    queue.add(Array.from(selected));
    if (fileInput.current) fileInput.current.value = "";
  }
  const disabled =
    !enabled ||
    me.kind === "none" ||
    !target ||
    (!!target.conversationId && (me.kind !== "user" || canSend === false));
  const submit = () => {
    const body = textRef.current.trim();
    if ((!body && !queue.images.length) || disabled || queue.blocked) return;
    const uploads = queue.take();
    if (!uploads) return;
    setText("");
    textRef.current = "";
    void sendMessage(body, undefined, uploads);
  };
  return (
    <>
      <DraftImages
        images={queue.images}
        remove={queue.remove}
        retry={queue.retry}
        retryAll={queue.retryAll}
        clear={queue.clear}
      />
      {queue.error ? (
        <p role="alert" className="mx-auto mb-1 w-full min-w-0 text-xs text-alert">
          {queue.error}
          <Button
            type="button"
            variant="ghost"
            size="icon"
            className="ml-2 size-6"
            aria-label="Dismiss image error"
            title="Dismiss"
            onClick={queue.dismissError}
          >
            <X />
          </Button>
        </p>
      ) : null}
      {reply ? (
        <div className="mx-auto mb-1 flex w-full min-w-0 items-center gap-2 border-l-2 border-primary px-2">
          <span className="min-w-0 flex-1 truncate text-xs text-muted-foreground">
            Reply to {reply.senderName}: {reply.body}
          </span>
          <Button
            variant="ghost"
            size="icon"
            className="size-6"
            aria-label="Cancel reply"
            onClick={() => setReply(null)}
          >
            <X />
          </Button>
        </div>
      ) : null}
      {typing ? (
        <p role="status" className="mx-auto mb-1 w-full min-w-0 text-[10px] text-muted-foreground">
          Someone is typing…
        </p>
      ) : null}
      {error ? (
        <p
          role="alert"
          className="mx-auto mb-1.5 w-full min-w-0 px-1 text-[10px] font-semibold text-alert"
        >
          {error}
        </p>
      ) : null}
      {emojiError ? (
        <p role="alert" className="mx-auto w-full min-w-0 text-xs text-alert">
          {emojiError}
        </p>
      ) : null}
      <form
        onSubmit={(e) => {
          e.preventDefault();
          submit();
        }}
        className="chat-message-form flex w-full min-w-0 items-end gap-1.5 rounded-lg border border-border bg-surface-raised p-1.5 shadow-brand focus-within:border-primary/60"
      >
        <EmojiPicker
          disabled={disabled}
          open={emojiOpen}
          onOpenChange={setEmojiOpen}
          onSelect={(emoji) => {
            const input = textarea.current;
            const next = insertComposerEmoji(
              textRef.current,
              emoji,
              input?.selectionStart ?? textRef.current.length,
              input?.selectionEnd ?? textRef.current.length,
            );
            if (!next.inserted) {
              setEmojiError("Messages can contain at most 2,000 characters.");
              return;
            }
            setEmojiError(null);
            textRef.current = next.text;
            setText(next.text);
            notifyTyping();
            const scope = targetKey;
            requestAnimationFrame(() => {
              if (currentTarget.current !== scope) return;
              textarea.current?.focus();
              textarea.current?.setSelectionRange(next.cursor, next.cursor);
            });
          }}
        />
        <Button
          type="button"
          variant="ghost"
          size="icon"
          disabled={
            disabled ||
            me.kind !== "user" ||
            !available ||
            queue.images.length >= ATTACHMENT_MAX_COUNT
          }
          aria-label="Attach a file"
          title={available ? "Attach a file" : "Private file storage is unavailable"}
          onClick={() => fileInput.current?.click()}
          className="shrink-0 text-muted-foreground"
        >
          <Paperclip />
        </Button>
        <input
          ref={fileInput}
          type="file"
          accept="image/png,image/jpeg,image/webp,image/gif,image/heic,image/heif,video/mp4,video/webm,video/quicktime,video/x-matroska,audio/mpeg,audio/ogg,audio/wav,audio/mp4,audio/aac,application/pdf,application/zip"
          multiple
          hidden
          onChange={(event) => void selectFiles(event.target.files)}
        />
        <textarea
          ref={textarea}
          disabled={disabled}
          aria-label="Message"
          placeholder={
            me.kind === "none"
              ? "Join as a guest to chat"
              : target
                ? `Message ${target.title}`
                : "Choose a room"
          }
          rows={1}
          maxLength={2000}
          value={text}
          onChange={(e) => {
            setEmojiError(null);
            textRef.current = e.target.value;
            setText(e.target.value);
            notifyTyping();
          }}
          onKeyDown={(e) => {
            if (e.key === "Enter" && !e.shiftKey && !e.nativeEvent.isComposing) {
              e.preventDefault();
              submit();
            }
          }}
          className="max-h-28 min-h-11 min-w-0 flex-1 resize-none bg-transparent px-1 py-2 text-base text-foreground outline-none placeholder:text-muted-foreground disabled:cursor-not-allowed sm:text-sm"
        />
        <Button
          type="submit"
          size="icon"
          disabled={disabled || queue.blocked || (!text.trim() && !queue.images.length)}
          aria-label="Send message"
          className="accent-button shrink-0"
        >
          <Send />
        </Button>
      </form>
    </>
  );
}
