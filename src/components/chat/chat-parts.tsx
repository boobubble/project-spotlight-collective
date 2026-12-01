import { useEffect, useRef, useState, type FormEvent } from "react";
import { useServerFn } from "@tanstack/react-start";
import { Flag, LogOut, MessageCircle, MoreHorizontal, Paperclip, RotateCw, Send, ShieldOff, SmilePlus, Users } from "lucide-react";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { supabase } from "@/integrations/supabase/client";
import { openChatDm, reportChatMessage, setChatBlock } from "@/lib/chat/chat.functions";
import type { UiMessage } from "@/hooks/use-yaarzo-chat";
import { useChat } from "./chat-context";

const initials = (name: string) => name.trim().slice(0, 2).toUpperCase() || "YZ";
const REACTIONS = ["👍", "❤️", "😂", "🔥"];

function Avatar({ name, guest }: { name: string; guest?: boolean }) {
  return (
    <div className={`flex size-8 shrink-0 items-center justify-center rounded-full border text-[10px] font-extrabold ${guest ? "border-border bg-secondary text-muted-foreground" : "border-primary/50 bg-primary/15 text-primary"}`}>
      {initials(name)}
    </div>
  );
}

/* ---------- Sidebar account card ---------- */
export function ChatAccountCard({ onOpenProfile }: { onOpenProfile?: (() => void) | undefined }) {
  const { me, signOut } = useChat();
  const label = me.kind === "none" ? "Guest" : me.name;
  const sub = me.kind === "user" ? "Signed in" : me.kind === "guest" ? "Guest session" : "Not signed in";
  return (
    <div className="flex items-center gap-2 rounded-md border border-sidebar-border bg-background/35 px-2 py-1.5">
      <button type="button" onClick={onOpenProfile} className="flex min-w-0 flex-1 items-center gap-2 text-left" aria-label="Open my profile">
        {me.kind === "none" ? (
          <div className="flex size-8 items-center justify-center rounded-full border border-border bg-secondary text-muted-foreground"><Users className="size-4" /></div>
        ) : (
          <Avatar name={label} guest={me.kind === "guest"} />
        )}
        <div className="min-w-0 flex-1">
          <p className="truncate text-[11px] font-bold text-foreground">{label}</p>
          <p className="truncate text-[8px] text-muted-foreground">{sub}</p>
        </div>
      </button>
      {me.kind === "none" ? (
        <Button variant="ghost" size="icon" onClick={onOpenProfile} aria-label="Sign in or join as guest" title="Sign in or join as guest" className="size-8 text-muted-foreground"><MoreHorizontal /></Button>
      ) : (
        <Button variant="ghost" size="icon" onClick={() => void signOut()} aria-label="Sign out" title="Sign out" className="size-8 text-muted-foreground"><LogOut /></Button>
      )}
    </div>
  );
}

/* ---------- Profile panel body: sign in, sign up, guest ---------- */
export function ProfileAccount() {
  const { me, joinAsGuest, signOut } = useChat();
  const [mode, setMode] = useState<"guest" | "signin" | "signup">("guest");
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
        <p className="mt-1 text-[9px] text-muted-foreground">{me.kind === "user" ? "Signed in" : "Guest session · public rooms only"}</p>
        <Button onClick={() => void signOut()} className="accent-button mt-4 h-8 w-full text-[10px]">{me.kind === "user" ? "Sign out" : "End guest session"}</Button>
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
      } else if (mode === "signin") {
        const { error } = await supabase.auth.signInWithPassword({ email, password });
        if (error) setNote(error.message === "Invalid login credentials" ? "Email or password is incorrect." : error.message);
      } else {
        const { data, error } = await supabase.auth.signUp({
          email, password, options: { data: { display_name: displayName || email.split("@")[0] }, emailRedirectTo: window.location.origin },
        });
        if (error) setNote(error.message);
        else if (!data.session) setNote("Check your email to confirm your account, then sign in.");
      }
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
          <Button key={m} type="button" variant="ghost" onClick={() => { setMode(m); setNote(null); }} data-on={mode === m}
            className="h-7 rounded-md border border-border px-1 text-[9px] font-bold text-muted-foreground data-[on=true]:bg-secondary data-[on=true]:text-primary">
            {m === "guest" ? "Guest" : m === "signin" ? "Sign in" : "Sign up"}
          </Button>
        ))}
      </div>
      <div className="mt-3 space-y-2">
        {mode === "guest" ? (
          <>
            <Input aria-label="Nickname" placeholder="Nickname" value={nickname} onChange={(e) => setNickname(e.target.value)} className={field} required minLength={2} maxLength={24} />
            <Select value={gender} onValueChange={(v) => setGender(v as typeof gender)}>
              <SelectTrigger aria-label="Gender" className={`${field} w-full`}><SelectValue /></SelectTrigger>
              <SelectContent>
                <SelectItem value="male">Male</SelectItem>
                <SelectItem value="female">Female</SelectItem>
                <SelectItem value="other">Other</SelectItem>
              </SelectContent>
            </Select>
          </>
        ) : (
          <>
            {mode === "signup" ? <Input aria-label="Display name" placeholder="Display name" value={displayName} onChange={(e) => setDisplayName(e.target.value)} className={field} maxLength={40} /> : null}
            <Input aria-label="Email" type="email" placeholder="Email" value={email} onChange={(e) => setEmail(e.target.value)} className={field} required />
            <Input aria-label="Password" type="password" placeholder="Password" value={password} onChange={(e) => setPassword(e.target.value)} className={field} required minLength={6} />
          </>
        )}
      </div>
      {note ? <p role="status" className="mt-2 text-[10px] leading-4 text-alert">{note}</p> : null}
      <Button type="submit" disabled={busy} className="accent-button mt-3 h-8 w-full text-[10px]">
        {mode === "guest" ? "Join as guest" : mode === "signin" ? "Sign in" : "Create account"}
      </Button>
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
        <div className="mb-4 flex size-14 items-center justify-center rounded-full border border-border bg-secondary text-muted-foreground"><Users className="size-6" /></div>
        <h3 className="text-sm font-bold text-foreground">{me.kind === "none" ? "Join to see who's here" : "Members show in rooms"}</h3>
        <p className="mt-2 text-xs leading-5 text-muted-foreground">{me.kind === "none" ? "Sign in or join as a guest." : "Open a chatroom to see who's online."}</p>
      </div>
    );
  }
  return (
    <>
      <div className="border-b border-border p-2.5">
        <Input aria-label="Search room members" placeholder="Search members…" value={q} onChange={(e) => setQ(e.target.value)} className="h-8 bg-background/45 text-[9px]" />
      </div>
      <div className="min-h-0 flex-1 overflow-y-auto p-2" aria-label="Online members">
        <p className="mb-1 px-1 text-[8px] font-extrabold uppercase text-muted-foreground">Online · {list.length}</p>
        {list.map((p) => {
          const canDm = me.kind === "user" && !p.isGuest && p.userId && p.userId !== me.id;
          return (
            <div key={p.key} className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-2 rounded-md px-1 py-1.5 hover:bg-secondary/50">
              <Avatar name={p.name} guest={p.isGuest} />
              <div className="min-w-0">
                <p className="truncate text-[11px] font-bold text-foreground">{p.name}</p>
                <p className="truncate text-[8px] text-muted-foreground">{p.isGuest ? "Guest" : "Member"} · {p.status}</p>
              </div>
              {canDm ? (
                <Button variant="ghost" size="icon" onClick={() => onOpenDm(p.userId!, p.name)} aria-label={`Message ${p.name}`} title={`Message ${p.name}`} className="size-7 text-muted-foreground"><MessageCircle /></Button>
              ) : <span className="size-2 rounded-full bg-success" aria-hidden="true" />}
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
  const chip = "topic-chip h-6 shrink-0 rounded-full border-border bg-secondary/55 px-2.5 text-[9px] text-muted-foreground hover:text-foreground data-[on=true]:border-primary/60 data-[on=true]:text-primary";
  if (showDms) {
    if (me.kind !== "user") return <span className="text-[10px] text-muted-foreground">Sign in to use direct messages.</span>;
    if (!conversations.length) return <span className="text-[10px] text-muted-foreground">No conversations yet — tap the message icon next to a member.</span>;
    return (
      <>
        {conversations.map((c) => (
          <Button key={c.id} variant="outline" size="sm" data-on={target?.conversationId === c.id} onClick={() => setTarget({ roomId: null, conversationId: c.id, title: c.otherName })} className={chip}>
            {c.otherName}
          </Button>
        ))}
      </>
    );
  }
  return (
    <>
      {rooms.map((r) => (
        <Button key={r.id} variant="outline" size="sm" data-on={target?.roomId === r.id} onClick={() => setTarget({ roomId: r.id, conversationId: null, title: r.name })} className={chip}>
          {r.name}
        </Button>
      ))}
    </>
  );
}

/* ---------- Message feed ---------- */
function MessageRow({ m }: { m: UiMessage }) {
  const { me, toggleReaction, sendMessage, setError, refreshMe, setTarget } = useChat();
  const report = useServerFn(reportChatMessage);
  const block = useServerFn(setChatBlock);
  const openDm = useServerFn(openChatDm);
  const mine = (me.kind === "user" && m.senderUserId === me.id) || (me.kind === "guest" && m.senderGuestId === me.id);
  const isUser = me.kind === "user";
  return (
    <div className={`group grid grid-cols-[auto_minmax(0,1fr)_auto] gap-2 rounded-lg px-2 py-1.5 ${m.state === "failed" ? "bg-alert/10" : ""}`}>
      <Avatar name={m.senderName} guest={!!m.senderGuestId} />
      <div className="min-w-0">
        <div className="flex items-baseline gap-2">
          <span className="truncate text-[11px] font-extrabold text-foreground">{m.senderName}</span>
          {m.senderGuestId ? <span className="text-[8px] font-bold uppercase text-muted-foreground">Guest</span> : null}
          <time className="shrink-0 text-[9px] text-muted-foreground" dateTime={m.createdAt}>
            {new Date(m.createdAt).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })}
          </time>
        </div>
        <p className={`whitespace-pre-wrap break-words text-[12px] leading-5 ${m.deletedAt ? "italic text-muted-foreground" : "text-foreground"}`}>
          {m.deletedAt ? "Message removed" : m.body}
        </p>
        {m.state === "pending" ? <p className="text-[9px] text-muted-foreground">Sending…</p> : null}
        {m.state === "failed" ? (
          <button type="button" onClick={() => void sendMessage(m.body ?? "", m)} className="mt-0.5 inline-flex items-center gap-1 text-[9px] font-bold text-alert">
            <RotateCw className="size-3" /> Not sent — retry
          </button>
        ) : null}
        {m.reactions.length ? (
          <div className="mt-1 flex flex-wrap gap-1">
            {m.reactions.map((r) => (
              <button key={r.emoji} type="button" disabled={!isUser} onClick={() => void toggleReaction(m.id, r.emoji)}
                className={`rounded-full border px-1.5 text-[10px] ${r.mine ? "border-primary/60 bg-primary/15" : "border-border bg-secondary/55"}`}>
                {r.emoji} {r.count}
              </button>
            ))}
          </div>
        ) : null}
      </div>
      {!m.state && !m.deletedAt && isUser ? (
        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button variant="ghost" size="icon" aria-label="Message actions" className="size-7 text-muted-foreground"><SmilePlus /></Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            <div className="flex gap-1 px-1 py-1">
              {REACTIONS.map((e) => (
                <DropdownMenuItem key={e} onSelect={() => void toggleReaction(m.id, e)} className="px-2 text-base">{e}</DropdownMenuItem>
              ))}
            </div>
            {!mine && m.senderUserId ? (
              <>
                <DropdownMenuSeparator />
                <DropdownMenuItem onSelect={async () => {
                  const r = await openDm({ data: { userId: m.senderUserId! } });
                  if (!r.ok) return setError(r.error);
                  await refreshMe();
                  setTarget({ roomId: null, conversationId: r.data.conversationId, title: m.senderName });
                }}><MessageCircle /> Message {m.senderName}</DropdownMenuItem>
              </>
            ) : null}
            {!mine ? (
              <>
                <DropdownMenuItem onSelect={async () => {
                  const reason = window.prompt("Why are you reporting this message?");
                  if (!reason) return;
                  const r = await report({ data: { messageId: m.id, reason } });
                  setError(r.ok ? null : r.error);
                  if (r.ok) window.alert("Thanks — the moderators will review it.");
                }}><Flag /> Report message</DropdownMenuItem>
                {m.senderUserId ? (
                  <DropdownMenuItem onSelect={async () => {
                    if (!window.confirm(`Block ${m.senderName}? You won't see their messages.`)) return;
                    const r = await block({ data: { userId: m.senderUserId!, blocked: true } });
                    setError(r.ok ? null : r.error);
                  }}><ShieldOff /> Block {m.senderName}</DropdownMenuItem>
                ) : null}
              </>
            ) : null}
          </DropdownMenuContent>
        </DropdownMenu>
      ) : <span />}
    </div>
  );
}

export function ChatFeed() {
  const { messages, me, meLoaded, target } = useChat();
  const end = useRef<HTMLDivElement>(null);
  useEffect(() => end.current?.scrollIntoView({ block: "end" }), [messages.length]);

  if (meLoaded && me.kind === "none") {
    return (
      <div className="empty-state m-auto max-w-xs text-center">
        <div className="mx-auto mb-4 flex size-14 items-center justify-center rounded-xl border border-primary/45 bg-primary/10 text-primary shadow-brand"><MessageCircle className="size-6" /></div>
        <h2 className="text-base font-extrabold text-foreground">Join the conversation</h2>
        <p className="mt-2 text-[11px] leading-5 text-muted-foreground">Sign in or join as a guest from your profile to read and send messages.</p>
      </div>
    );
  }
  if (!messages.length) {
    return (
      <div className="empty-state m-auto max-w-xs text-center">
        <div className="mx-auto mb-4 flex size-14 items-center justify-center rounded-xl border border-primary/45 bg-primary/10 text-primary shadow-brand"><MessageCircle className="size-6" /></div>
        <h2 className="text-base font-extrabold text-foreground">{target ? `No messages in ${target.title} yet` : "Loading rooms…"}</h2>
        <p className="mt-2 text-[11px] leading-5 text-muted-foreground">Say hello to start the conversation.</p>
      </div>
    );
  }
  return (
    <div className="mx-auto w-full max-w-4xl space-y-0.5 self-end" aria-label="Messages" role="log">
      {messages.map((m) => <MessageRow key={m.id} m={m} />)}
      <div ref={end} />
    </div>
  );
}

/* ---------- Composer ---------- */
export function ChatComposer() {
  const { me, target, sendMessage, error } = useChat();
  const [text, setText] = useState("");
  const disabled = me.kind === "none" || !target || (!!target.conversationId && me.kind !== "user");
  const submit = () => {
    const body = text.trim();
    if (!body || disabled) return;
    setText("");
    void sendMessage(body);
  };
  return (
    <>
      {error ? <p role="alert" className="mx-auto mb-1.5 max-w-4xl px-1 text-[10px] font-semibold text-alert">{error}</p> : null}
      <form onSubmit={(e) => { e.preventDefault(); submit(); }} className="mx-auto flex max-w-4xl items-end gap-1.5 rounded-lg border border-border bg-surface-raised p-1.5 shadow-brand focus-within:border-primary/60">
        <Button type="button" variant="ghost" size="icon" disabled aria-label="Attach a file" title="Attachments are not available yet" className="shrink-0 text-muted-foreground"><Paperclip /></Button>
        <textarea
          disabled={disabled}
          aria-label="Message"
          placeholder={me.kind === "none" ? "Sign in or join as a guest to chat" : target ? `Message ${target.title}` : "Choose a room"}
          rows={1}
          maxLength={2000}
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => { if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); submit(); } }}
          className="max-h-28 min-h-9 flex-1 resize-none bg-transparent px-1 py-2 text-sm text-foreground outline-none placeholder:text-muted-foreground disabled:cursor-not-allowed"
        />
        <Button type="submit" size="icon" disabled={disabled || !text.trim()} aria-label="Send message" className="accent-button shrink-0"><Send /></Button>
      </form>
    </>
  );
}
