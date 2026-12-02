import { useEffect, useRef, useState, type FormEvent } from "react";
import {
  CheckCheck,
  LogOut,
  MessageCircle,
  MoreHorizontal,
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
import type { UiMessage } from "@/hooks/use-yaarzo-chat";
import { useChat } from "./chat-context";
import { MessageActions, ProfileSettings } from "./chat-tools";
import { MessageAttachment } from "./message-attachment";
import { useServerFn } from "@tanstack/react-start";
import {
  discardChatAttachment,
  getChatAttachmentAvailability,
  uploadChatAttachment,
} from "@/lib/chat/chat.functions";
import {
  ATTACHMENT_MAX_COUNT,
  validateAttachment,
  type UploadedAttachment,
} from "@/lib/chat/attachments";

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
      {me.kind === "none" ? (
        <Button
          variant="ghost"
          size="icon"
          onClick={onOpenProfile}
          aria-label="Sign in or join as guest"
          title="Sign in or join as guest"
          className="size-8 text-muted-foreground"
        >
          <MoreHorizontal />
        </Button>
      ) : (
        <Button
          variant="ghost"
          size="icon"
          onClick={() => void signOut()}
          aria-label="Sign out"
          title="Sign out"
          className="size-8 text-muted-foreground"
        >
          <LogOut />
        </Button>
      )}
    </div>
  );
}

/* ---------- Profile panel body: sign in, sign up, guest ---------- */
export function ProfileAccount() {
  const { me, joinAsGuest, signOut } = useChat();
  const [mode, setMode] = useState<"guest" | "signin" | "signup" | "forgot">("guest");
  const [nickname, setNickname] = useState("");
  const [gender, setGender] = useState<"male" | "female" | "other">("other");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState<string | null>(null);

  if (me.kind !== "none") {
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
          {me.kind === "user" ? "Sign out" : "End guest session"}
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
            emailRedirectTo: window.location.origin,
          },
        });
        if (error) setNote(error.message);
        else if (!data.session) setNote("Check your email to confirm your account, then sign in.");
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
      <h2 className="text-center text-sm font-extrabold text-foreground">Join Yaarzo</h2>
      <div className="mt-3 grid grid-cols-3 gap-1">
        {(["guest", "signin", "signup"] as const).map((m) => (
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
            {m === "guest" ? "Guest" : m === "signin" ? "Sign in" : "Sign up"}
          </Button>
        ))}
      </div>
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
            ? "Sign in or join as a guest."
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
        <span className="text-[10px] text-muted-foreground">Sign in to use direct messages.</span>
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
function MessageRow({ m }: { m: UiMessage }) {
  const { me, toggleReaction, sendMessage, messages, receipts } = useChat();
  const quoted = m.replyToId ? messages.find((q) => q.id === m.replyToId) : null;
  const mine =
    (me.kind === "user" && m.senderUserId === me.id) ||
    (me.kind === "guest" && m.senderGuestId === me.id);
  const isUser = me.kind === "user";
  return (
    <div
      className={`group grid grid-cols-[auto_minmax(0,1fr)_auto] gap-2 rounded-lg px-2 py-1.5 ${m.state === "failed" ? "bg-alert/10" : ""}`}
    >
      <Avatar name={m.senderName} guest={!!m.senderGuestId} />
      <div className="min-w-0">
        <div className="flex items-baseline gap-2">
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
          className={`whitespace-pre-wrap break-words text-[12px] leading-5 ${m.deletedAt ? "italic text-muted-foreground" : "text-foreground"}`}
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
        {mine && !m.state && receipts.some((p) => p.last_read_seq >= m.seq) ? (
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
}

export function ChatFeed({ showDms = false }: { showDms?: boolean }) {
  const { messages, me, meLoaded, target, hasOlder, loadingOlder, loadOlder } = useChat();
  const end = useRef<HTMLDivElement>(null);
  useEffect(() => {
    // Modern browsers may return a Promise from scrollIntoView. It is not
    // an effect cleanup function, so do not return that value to React.
    end.current?.scrollIntoView({ block: "end" });
  }, [messages.length]);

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
          Sign in or join as a guest from your profile to read and send messages.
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
    <div className="mx-auto w-full max-w-4xl space-y-0.5" aria-label="Messages" role="log">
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
        <MessageRow key={m.id} m={m} />
      ))}
      <div ref={end} />
    </div>
  );
}

/* ---------- Composer ---------- */
export function ChatComposer({ enabled = true }: { enabled?: boolean }) {
  const { me, target, sendMessage, error, notifyTyping, typing, reply, setReply } = useChat();
  const [text, setText] = useState("");
  const [files, setFiles] = useState<UploadedAttachment[]>([]);
  const [uploading, setUploading] = useState(false);
  const [fileError, setFileError] = useState<string | null>(null);
  const [available, setAvailable] = useState(false);
  const fileInput = useRef<HTMLInputElement>(null);
  const draft = useRef<UploadedAttachment[]>([]);
  const generation = useRef(0);
  const checkStorage = useServerFn(getChatAttachmentAvailability);
  const upload = useServerFn(uploadChatAttachment);
  const discard = useServerFn(discardChatAttachment);
  const targetKey = `${me.kind === "none" ? "none" : me.id}:${target?.roomId ?? target?.conversationId ?? "none"}`;
  useEffect(() => {
    let cancelled = false;
    generation.current++;
    setFiles([]);
    setText("");
    setFileError(null);
    setAvailable(false);
    const old = draft.current;
    draft.current = [];
    for (const file of old) void discard({ data: { path: file.path } }).catch(() => undefined);
    if (me.kind === "user")
      void checkStorage()
        .then((result) => {
          if (!cancelled) setAvailable(result.available);
        })
        .catch(() => undefined);
    return () => {
      cancelled = true;
      generation.current++;
      for (const file of draft.current)
        void discard({ data: { path: file.path } }).catch(() => undefined);
      draft.current = [];
    };
  }, [targetKey, me.kind, checkStorage, discard]);
  async function selectFiles(selected: FileList | null) {
    if (!selected || !target || uploading || me.kind !== "user") return;
    const request = generation.current;
    const chosen = Array.from(selected);
    if (chosen.length + draft.current.length > ATTACHMENT_MAX_COUNT)
      return setFileError("Attach up to four images per message.");
    const invalid = chosen.map((file) => validateAttachment(file.type, file.size)).find(Boolean);
    if (invalid) return setFileError(invalid);
    setUploading(true);
    setFileError(null);
    try {
      for (const file of chosen) {
        if (request !== generation.current) break;
        const data = new FormData();
        data.set("file", file);
        if (target.roomId) data.set("roomId", target.roomId);
        if (target.conversationId) data.set("conversationId", target.conversationId);
        const result = await upload({ data });
        if (!result.ok) {
          if (request === generation.current) setFileError(result.error);
          break;
        }
        if (request !== generation.current) {
          await discard({ data: { path: result.data.path } });
          break;
        }
        draft.current = [...draft.current, result.data];
        setFiles(draft.current);
      }
    } catch {
      if (request === generation.current) setFileError("Image upload failed. Please try again.");
    } finally {
      setUploading(false);
      if (fileInput.current) fileInput.current.value = "";
    }
  }
  function removeFile(path: string) {
    draft.current = draft.current.filter((file) => file.path !== path);
    setFiles(draft.current);
    void discard({ data: { path } })
      .then((result) => {
        if (!result.removed)
          setFileError("Image could not be removed from storage. Please try again.");
      })
      .catch(() => setFileError("Image cleanup failed. Please try again."));
  }
  const disabled =
    !enabled || me.kind === "none" || !target || (!!target.conversationId && me.kind !== "user");
  const submit = () => {
    const body = text.trim();
    if ((!body && !files.length) || disabled || uploading) return;
    const uploads = draft.current;
    draft.current = [];
    setFiles([]);
    setText("");
    void sendMessage(body, undefined, uploads);
  };
  return (
    <>
      {files.length ? (
        <div className="mx-auto mb-2 flex max-w-4xl flex-wrap gap-2">
          {files.map((file, index) => (
            <div key={file.path} className="flex items-center gap-2 text-xs text-muted-foreground">
              <Paperclip className="size-3" />
              <span>
                Image {index + 1} · {Math.ceil(file.size / 1024)} KB
              </span>
              <Button
                type="button"
                variant="ghost"
                size="icon"
                className="size-6"
                title="Remove image"
                aria-label={`Remove image ${index + 1}`}
                disabled={uploading}
                onClick={() => removeFile(file.path)}
              >
                <X />
              </Button>
            </div>
          ))}
        </div>
      ) : null}
      {uploading ? (
        <p role="status" className="mx-auto mb-1 max-w-4xl text-xs text-muted-foreground">
          Uploading image…
        </p>
      ) : null}
      {fileError ? (
        <p role="alert" className="mx-auto mb-1 max-w-4xl text-xs text-alert">
          {fileError}
        </p>
      ) : null}
      {reply ? (
        <div className="mx-auto mb-1 flex max-w-4xl items-center gap-2 border-l-2 border-primary px-2">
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
        <p role="status" className="mx-auto mb-1 max-w-4xl text-[10px] text-muted-foreground">
          Someone is typing…
        </p>
      ) : null}
      {error ? (
        <p
          role="alert"
          className="mx-auto mb-1.5 max-w-4xl px-1 text-[10px] font-semibold text-alert"
        >
          {error}
        </p>
      ) : null}
      <form
        onSubmit={(e) => {
          e.preventDefault();
          submit();
        }}
        className="mx-auto flex max-w-4xl items-end gap-1.5 rounded-lg border border-border bg-surface-raised p-1.5 shadow-brand focus-within:border-primary/60"
      >
        <Button
          type="button"
          variant="ghost"
          size="icon"
          disabled={
            disabled ||
            me.kind !== "user" ||
            !available ||
            uploading ||
            files.length >= ATTACHMENT_MAX_COUNT
          }
          aria-label="Attach a file"
          title={available ? "Attach an image" : "Private image storage is unavailable"}
          onClick={() => fileInput.current?.click()}
          className="shrink-0 text-muted-foreground"
        >
          <Paperclip />
        </Button>
        <input
          ref={fileInput}
          type="file"
          accept="image/png,image/jpeg,image/webp,image/gif"
          multiple
          hidden
          onChange={(event) => void selectFiles(event.target.files)}
        />
        <textarea
          disabled={disabled}
          aria-label="Message"
          placeholder={
            me.kind === "none"
              ? "Sign in or join as a guest to chat"
              : target
                ? `Message ${target.title}`
                : "Choose a room"
          }
          rows={1}
          maxLength={2000}
          value={text}
          onChange={(e) => {
            setText(e.target.value);
            notifyTyping();
          }}
          onKeyDown={(e) => {
            if (e.key === "Enter" && !e.shiftKey) {
              e.preventDefault();
              submit();
            }
          }}
          className="max-h-28 min-h-9 flex-1 resize-none bg-transparent px-1 py-2 text-sm text-foreground outline-none placeholder:text-muted-foreground disabled:cursor-not-allowed"
        />
        <Button
          type="submit"
          size="icon"
          disabled={disabled || uploading || (!text.trim() && !files.length)}
          aria-label="Send message"
          className="accent-button shrink-0"
        >
          <Send />
        </Button>
      </form>
    </>
  );
}
