import {
  Component,
  Suspense,
  useEffect,
  useRef,
  useState,
  type FormEvent,
  type ReactNode,
} from "react";
import { useSuspenseQuery, useMutation, useQueryClient } from "@tanstack/react-query";
import { useServerFn } from "@tanstack/react-start";
import { Link, useNavigate } from "@tanstack/react-router";
import {
  ArrowLeft,
  ArrowRight,
  Bookmark,
  Check,
  Flag,
  Heart,
  MessageCircle,
  MoreHorizontal,
  Pencil,
  Plus,
  RefreshCw,
  Search,
  Share2,
  Shield,
  Trash2,
  Trophy,
  UserPlus,
  Users,
  Wallet,
  X,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Switch } from "@/components/ui/switch";
import { getSocialPage, changeSocial } from "@/lib/social/social.functions";
import { useSocialIdentity } from "@/lib/social/identity";
import {
  actionSchema,
  canVote,
  safeInternalLink,
  sectionLabels,
  type SocialAction,
  type SocialEntry,
  type SocialPage,
  type SocialProfile,
  type SocialSection,
  type EntryKind,
} from "@/lib/social/contracts";
import { CommunityDetail } from "./community-detail";
import { FeatureSettings } from "./feature-settings";
import { saveChatProfile } from "@/lib/chat/chat.functions";

const kinds: Record<string, EntryKind> = {
  feed: "post",
  poetry: "poem",
  confessions: "confession",
  competitions: "competition",
  communities: "community",
  "live-arena": "live",
  radio: "live",
  notifications: "announcement",
  games: "game",
  blog: "post",
  "landing-pages": "post",
};
const friendly = (error: unknown) =>
  error instanceof Error && /Unauthorized|Administrator/.test(error.message)
    ? "Sign in with an authorized account to continue."
    : "This section could not be loaded. Please retry.";
class WorkspaceBoundary extends Component<
  { children: ReactNode; retry: () => void },
  { failed: boolean }
> {
  override state = { failed: false };
  static getDerivedStateFromError() {
    return { failed: true };
  }
  override render() {
    return this.state.failed ? (
      <div role="alert" className="mx-auto max-w-xl py-12 text-center">
        <Shield className="mx-auto mb-4 size-8 text-primary" />
        <h2 className="font-bold">Unable to load this section</h2>
        <p className="mt-2 text-sm text-muted-foreground">
          Your account may not have access, or the service is temporarily unavailable.
        </p>
        <Button
          className="mt-4"
          variant="outline"
          onClick={() => {
            this.props.retry();
            this.setState({ failed: false });
          }}
        >
          <RefreshCw />
          Retry
        </Button>
      </div>
    ) : (
      this.props.children
    );
  }
}
export function CommunityWorkspace({
  section,
  admin = false,
  entryId,
}: {
  section: string;
  admin?: boolean;
  entryId?: string | undefined;
}) {
  const { id, revision } = useSocialIdentity();
  const client = useQueryClient();
  const title =
    sectionLabels[section as SocialSection] ??
    section
      .split("-")
      .map((s) => s.charAt(0).toUpperCase() + s.slice(1))
      .join(" ");
  return (
    <div className="mx-auto flex w-full max-w-5xl flex-col gap-5 p-4 sm:p-6">
      <div className="flex items-center gap-3">
        <div className="flex size-10 items-center justify-center rounded-lg border border-primary/40 bg-primary/10">
          <Users className="size-5 text-primary" />
        </div>
        <div>
          <p className="text-xs font-semibold uppercase text-muted-foreground">
            {admin ? "Yaarzo Control Center" : "Yaarzo Community"}
          </p>
          <h1 className="text-xl font-extrabold">
            {section === "dashboard" ? "Dashboard" : title}
          </h1>
        </div>
      </div>
      {id === undefined ? (
        <LoadingWorkspace />
      ) : id === null ? (
        <div className="border-y border-border py-10 text-center">
          <h2 className="font-semibold">Sign in to continue</h2>
          <p className="mt-2 text-sm text-muted-foreground">
            {admin
              ? "An administrator account is required."
              : "Your community, conversations and activity belong to your account."}
          </p>
          <Button className="mt-5" asChild>
            <Link to="/">Open my account</Link>
          </Button>
        </div>
      ) : (
        <WorkspaceBoundary
          key={`${id}:${revision}:${section}`}
          retry={() => client.removeQueries({ queryKey: ["social", id, revision, section] })}
        >
          <Suspense fallback={<LoadingWorkspace />}>
            <WorkspaceData
              key={`${id}:${revision}:${section}`}
              section={section}
              admin={admin}
              userId={id}
              revision={revision}
              entryId={entryId}
            />
          </Suspense>
        </WorkspaceBoundary>
      )}
    </div>
  );
}
function LoadingWorkspace() {
  return (
    <div role="status" aria-label="Loading community" className="space-y-4 py-6">
      {[0, 1, 2].map((n) => (
        <div
          key={n}
          className="h-24 animate-pulse rounded-md bg-secondary motion-reduce:animate-none"
        />
      ))}
    </div>
  );
}
function WorkspaceData({
  section,
  admin,
  userId,
  revision,
  entryId,
}: {
  section: string;
  admin: boolean;
  userId: string;
  revision: number;
  entryId?: string | undefined;
}) {
  const [search, setSearch] = useState("");
  const [query, setQuery] = useState("");
  const [page, setPage] = useState(0);
  const [filter, setFilter] = useState("all");
  const [period, setPeriod] = useState<"all" | "week" | "month">("all");
  const [editing, setEditing] = useState<SocialEntry | null>(null);
  const [compose, setCompose] = useState(false);
  const [detail, setDetail] = useState<string | null>(entryId ?? null);
  useEffect(() => {
    setDetail(entryId ?? null);
  }, [entryId]);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const load = useServerFn(getSocialPage);
  const change = useServerFn(changeSocial);
  const client = useQueryClient();
  const navigate = useNavigate();
  const identity = useSocialIdentity();
  const alive = useRef({ userId, revision });
  alive.current = { userId: identity.id ?? "", revision: identity.revision };
  const { data, refetch } = useSuspenseQuery({
    queryKey: ["social", userId, revision, section, query, page, filter, period, admin],
    queryFn: () => load({ data: { section, search: query, page, filter, period, admin } }),
    retry: false,
    staleTime: 15000,
  });
  const mutation = useMutation({
    mutationFn: (value: SocialAction) => change({ data: actionSchema.parse(value) }),
    onSuccess: (r) => {
      if (alive.current.userId !== userId || alive.current.revision !== revision) return;
      if (!r.ok) {
        setError(r.error);
        return;
      }
      setNotice("Saved.");
      setError(null);
      setCompose(false);
      setEditing(null);
      void client.invalidateQueries({ queryKey: ["social", userId, revision] });
    },
    onError: (e) => {
      if (alive.current.userId === userId && alive.current.revision === revision)
        setError(friendly(e));
    },
  });
  const retryKeys = useRef(new Map<string, string>());
  const run = async (value: Omit<SocialAction, "requestId">): Promise<boolean> => {
    if (mutation.isPending) return false;
    setError(null);
    setNotice(null);
    const signature = JSON.stringify(value);
    const requestId = retryKeys.current.get(signature) ?? crypto.randomUUID();
    retryKeys.current.set(signature, requestId);
    try {
      const result = await mutation.mutateAsync({ ...value, requestId });
      if (alive.current.userId !== userId || alive.current.revision !== revision) return false;
      if (result.ok) retryKeys.current.delete(signature);
      return result.ok;
    } catch {
      return false;
    }
  };
  const kind = kinds[section];
  const canCreate =
    !!kind && (!["competition", "announcement", "game", "live"].includes(kind) || admin);
  function openDetail(id: string) {
    setDetail(id);
    if (!admin)
      void navigate({
        to: "/social/$section",
        params: { section },
        search: { entry: id },
        replace: true,
      });
  }
  return (
    <>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          setQuery(search);
          setPage(0);
        }}
        className="flex flex-wrap items-center gap-2"
      >
        <div className="relative min-w-0 flex-1 basis-48">
          <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
          <Input
            aria-label="Search this section"
            placeholder="Search…"
            className="pl-9"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            maxLength={100}
          />
        </div>
        <Button type="submit" variant="outline" size="icon" aria-label="Search" title="Search">
          <Search />
        </Button>
        <Button
          type="button"
          variant="outline"
          size="icon"
          title="Refresh"
          aria-label="Refresh"
          onClick={() => void refetch().catch((e) => setError(friendly(e)))}
        >
          <RefreshCw />
        </Button>
        {canCreate ? (
          <Button
            type="button"
            onClick={() => {
              setEditing(null);
              setCompose(true);
            }}
          >
            <Plus />
            {kind === "confession"
              ? "Submit anonymously"
              : kind === "competition"
                ? "Create competition"
                : kind === "community"
                  ? "Create community"
                  : "Create"}
          </Button>
        ) : null}
      </form>
      <div className="flex flex-wrap items-center gap-3">
        {[
          "feed",
          "poetry",
          "confessions",
          "competitions",
          "communities",
          "friend-requests",
        ].includes(section) ? (
          <Select
            value={filter}
            onValueChange={(v) => {
              setFilter(v);
              setPage(0);
            }}
          >
            <SelectTrigger className="w-40" aria-label="Content filter">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              {[
                "all",
                "mine",
                ...(admin ? ["pending", "published", "closed"] : []),
                ...(section === "friend-requests" ? ["incoming", "outgoing", "friends"] : []),
              ].map((v) => (
                <SelectItem value={v} key={v}>
                  {v.charAt(0).toUpperCase() + v.slice(1)}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
        ) : null}
        {section === "trending" ? (
          <Select
            value={filter}
            onValueChange={(value) => {
              setFilter(value);
              setPage(0);
            }}
          >
            <SelectTrigger className="w-40" aria-label="Trending category">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">Posts</SelectItem>
              <SelectItem value="users">People</SelectItem>
              <SelectItem value="topics">Topics</SelectItem>
            </SelectContent>
          </Select>
        ) : null}
        {["trending", "leaderboard"].includes(section) ? (
          <Select
            value={period}
            onValueChange={(v) => {
              setPeriod(v as typeof period);
              setPage(0);
            }}
          >
            <SelectTrigger className="w-40" aria-label="Ranking period">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="all">All time</SelectItem>
              <SelectItem value="month">This month</SelectItem>
              <SelectItem value="week">This week</SelectItem>
            </SelectContent>
          </Select>
        ) : null}
      </div>
      {data.message ? (
        <div
          role="status"
          className="flex items-start gap-3 border-y border-border py-4 text-sm text-muted-foreground"
        >
          <Shield className="mt-0.5 size-4 shrink-0 text-amber" />
          {data.message}
        </div>
      ) : null}
      {error ? (
        <p role="alert" className="text-sm text-alert">
          {error}
        </p>
      ) : null}
      {notice ? (
        <p role="status" className="text-sm text-success">
          {notice}
        </p>
      ) : null}
      {section === "home" ? <HomeOverview data={data} /> : null}
      {admin && ["features", "settings"].includes(section) ? (
        <FeatureSettings data={data} run={run} busy={mutation.isPending} />
      ) : null}
      {section === "profile" ? (
        <ProfileEditor
          profile={data.profiles.find((p) => p.id === userId)}
          onSaved={() => void refetch()}
          revision={revision}
        />
      ) : null}
      {["find-friends", "friend-requests", "leaderboard", "users", "profiles"].includes(section) ||
      (section === "trending" && filter === "users") ? (
        <div className="divide-y divide-border">
          {data.profiles.map((p, index) => (
            <ProfileRow
              key={p.id}
              profile={p}
              rank={
                section === "leaderboard" || section === "trending" ? page * 30 + index + 1 : null
              }
              current={p.id === userId}
              available={data.ready}
              busy={mutation.isPending}
              run={run}
            />
          ))}
        </div>
      ) : null}
      {section === "trending" && filter === "topics" ? (
        <div className="divide-y divide-border">
          {data.topics.map((topic) => (
            <article key={topic.name} className="flex items-center justify-between gap-3 py-4">
              <h2 className="min-w-0 break-words font-bold text-primary">#{topic.name}</h2>
              <span className="shrink-0 text-xs text-muted-foreground">
                {topic.posts} posts · {Math.round(topic.score)} activity
              </span>
            </article>
          ))}
        </div>
      ) : null}
      {section === "wallet" || section === "rewards" || section === "levels" ? (
        <WalletView data={data} admin={admin} run={run} busy={mutation.isPending} />
      ) : null}
      {section === "notifications" ? (
        <div className="divide-y divide-border">
          {data.notifications.map((n) => (
            <article key={n.id} className="flex items-start gap-3 py-4">
              <div className="min-w-0 flex-1">
                <h2 className="font-semibold">{n.title}</h2>
                <p className="mt-1 break-words text-sm text-muted-foreground">{n.body}</p>
                <time className="text-xs text-muted-foreground">
                  {new Date(n.createdAt).toLocaleString()}
                </time>
                {safeInternalLink(n.link) ? (
                  <Button variant="link" asChild>
                    <a href={safeInternalLink(n.link) ?? "/"}>Open</a>
                  </Button>
                ) : null}
              </div>
              <Button
                size="icon"
                variant="ghost"
                title="Mark read"
                aria-label="Mark read"
                disabled={!!n.readAt || mutation.isPending}
                onClick={() => run({ action: "mark-read", id: n.id })}
              >
                <Check />
              </Button>
            </article>
          ))}
          <NotificationPreferences data={data} run={run} busy={mutation.isPending} />
        </div>
      ) : null}
      {section === "live-arena" || section === "radio" ? (
        <p className="text-sm text-muted-foreground">
          Live audio and video are unavailable until an authorized media provider is connected.
        </p>
      ) : null}
      {section === "games" ? (
        <p className="text-sm text-muted-foreground">
          No game provider or reward issuer is currently connected. No multiplayer or XP reward is
          simulated.
        </p>
      ) : null}
      <div className="divide-y divide-border">
        {data.entries.map((entry) => (
          <EntryRow
            key={entry.id}
            entry={entry}
            userId={userId}
            admin={admin}
            available={data.ready}
            busy={mutation.isPending}
            run={run}
            detail={() => openDetail(entry.id)}
            edit={() => {
              setEditing(entry);
              setCompose(true);
            }}
          />
        ))}
      </div>
      {!data.entries.length &&
      !data.profiles.length &&
      !data.notifications.length &&
      !data.transactions.length &&
      data.ready ? (
        <p className="py-10 text-center text-sm text-muted-foreground">No results yet.</p>
      ) : null}
      <div className="flex items-center justify-between gap-3 border-t border-border pt-4">
        <Button
          variant="outline"
          disabled={page === 0}
          onClick={() => setPage((p) => Math.max(0, p - 1))}
        >
          <ArrowLeft />
          Previous
        </Button>
        <span className="text-xs text-muted-foreground">Page {page + 1}</span>
        <Button variant="outline" disabled={!data.hasMore} onClick={() => setPage((p) => p + 1)}>
          Next
          <ArrowRight />
        </Button>
      </div>
      <ContentComposer
        open={compose}
        onOpenChange={setCompose}
        entry={editing}
        kind={kind ?? "post"}
        available={data.ready}
        busy={mutation.isPending}
        run={run}
      />
      <Dialog
        open={detail !== null}
        onOpenChange={(v) => {
          if (!v) {
            setDetail(null);
            if (!admin)
              void navigate({
                to: "/social/$section",
                params: { section },
                search: {},
                replace: true,
              });
          }
        }}
      >
        <DialogContent className="max-h-[85dvh] max-w-2xl overflow-y-auto">
          <DialogHeader>
            <DialogTitle>Conversation</DialogTitle>
            <DialogDescription>Comments and replies</DialogDescription>
          </DialogHeader>
          {detail ? (
            <Suspense fallback={<LoadingWorkspace />}>
              <EntryConversation
                id={detail}
                section={section}
                userId={userId}
                revision={revision}
                admin={admin}
                busy={mutation.isPending}
                run={run}
              />
            </Suspense>
          ) : null}
        </DialogContent>
      </Dialog>
    </>
  );
}
function HomeOverview({ data }: { data: SocialPage }) {
  return (
    <div className="space-y-5">
      <div className="grid grid-cols-2 gap-4 sm:grid-cols-4">
        {Object.entries(data.stats).map(([key, value]) => (
          <div key={key} className="border-l-2 border-primary pl-4">
            <p className="text-2xl font-extrabold">{value.toLocaleString()}</p>
            <p className="text-xs capitalize text-muted-foreground">{key.replaceAll("_", " ")}</p>
          </div>
        ))}
      </div>
      <div className="flex flex-wrap gap-2">
        {["feed", "find-friends", "friend-requests", "notifications", "wallet", "communities"].map(
          (section) => (
            <Button variant="outline" asChild key={section}>
              <Link to="/social/$section" params={{ section }} search={{}}>
                {sectionLabels[section as SocialSection]}
              </Link>
            </Button>
          ),
        )}
      </div>
    </div>
  );
}
function ProfileRow({
  profile: p,
  rank,
  current,
  available,
  busy,
  run,
}: {
  profile: SocialProfile;
  rank: number | null;
  current: boolean;
  available: boolean;
  busy: boolean;
  run: (d: Omit<SocialAction, "requestId">) => Promise<boolean>;
}) {
  return (
    <article className="flex flex-wrap items-center gap-3 py-4">
      {rank ? <span className="w-7 text-center font-extrabold text-primary">{rank}</span> : null}
      <div className="flex size-10 items-center justify-center rounded-full border border-primary/40 bg-primary/10 font-bold text-primary">
        {p.name.slice(0, 2).toUpperCase()}
      </div>
      <div className="min-w-0 flex-1 basis-32">
        <h2 className="break-words font-semibold">{p.name}</h2>
        <p className="break-words text-xs text-muted-foreground">
          {p.username ? `@${p.username}` : p.bio}
        </p>
        {rank ? (
          <p className="text-sm text-amber">
            {p.trendingScore > 0
              ? `${p.trendingScore.toLocaleString()} activity`
              : `${p.xp.toLocaleString()} XP`}
          </p>
        ) : null}
      </div>
      {!current && !rank ? (
        <div className="flex gap-1">
          {p.friendship === "incoming" ? (
            <>
              <Button
                disabled={!available || busy}
                onClick={() => run({ action: "friend-accept", id: p.id })}
              >
                <Check />
                Accept
              </Button>
              <Button
                variant="outline"
                disabled={!available || busy}
                onClick={() => run({ action: "friend-reject", id: p.id })}
              >
                Decline
              </Button>
            </>
          ) : p.friendship === "friends" ? (
            <Button
              variant="outline"
              disabled={!available || busy}
              onClick={() => run({ action: "friend-remove", id: p.id })}
            >
              Remove friend
            </Button>
          ) : p.friendship === "outgoing" ? (
            <Button
              variant="outline"
              disabled={!available || busy}
              onClick={() => run({ action: "friend-cancel", id: p.id })}
            >
              Cancel request
            </Button>
          ) : (
            <Button
              variant="outline"
              disabled={!available || busy}
              onClick={() => run({ action: "friend-request", targetUserId: p.id })}
            >
              <UserPlus />
              Add friend
            </Button>
          )}
        </div>
      ) : null}
    </article>
  );
}
function EntryRow({
  entry: e,
  userId,
  admin,
  available,
  busy,
  run,
  detail,
  edit,
}: {
  entry: SocialEntry;
  userId: string;
  admin: boolean;
  available: boolean;
  busy: boolean;
  run: (v: Omit<SocialAction, "requestId">) => Promise<boolean>;
  detail: () => void;
  edit: () => void;
}) {
  const [report, setReport] = useState(false);
  const [reason, setReason] = useState("");
  const owned = e.owned || e.authorId === userId;
  const safe = available && !busy;
  return (
    <article className="min-w-0 py-5">
      <div className="flex items-start gap-3">
        <div className="min-w-0 flex-1">
          <p className="text-xs text-muted-foreground">
            {e.authorName} · {new Date(e.createdAt).toLocaleDateString()} · {e.status}
          </p>
          {e.title ? <h2 className="mt-2 break-words text-lg font-bold">{e.title}</h2> : null}
          <p className="mt-2 whitespace-pre-wrap break-words text-sm leading-6">{e.body}</p>
          <div className="mt-2 flex flex-wrap gap-2 text-xs text-primary">
            {e.category ? <span>#{e.category}</span> : null}
            {e.language ? <span>{e.language}</span> : null}
          </div>
          {e.endsAt ? (
            <p className="mt-2 text-xs text-muted-foreground">
              Closes {new Date(e.endsAt).toLocaleString()} · {e.reward} coins
            </p>
          ) : null}
          {e.winnerId ? (
            <p className="mt-2 break-all text-sm text-success">Winner · {e.winnerId}</p>
          ) : null}
        </div>
        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button
              size="icon"
              variant="ghost"
              title="Content actions"
              aria-label="Content actions"
            >
              <MoreHorizontal />
            </Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            {owned ? (
              <>
                <DropdownMenuItem onSelect={edit}>
                  <Pencil />
                  Edit
                </DropdownMenuItem>
                <DropdownMenuItem
                  disabled={!safe}
                  onSelect={() => run({ action: "delete", id: e.id })}
                >
                  <Trash2 />
                  Delete
                </DropdownMenuItem>
              </>
            ) : null}
            <DropdownMenuItem onSelect={() => setReport(true)}>
              <Flag />
              Report
            </DropdownMenuItem>
            {admin ? (
              <>
                <DropdownMenuItem
                  disabled={!safe}
                  onSelect={() => run({ action: "publish", id: e.id })}
                >
                  Publish
                </DropdownMenuItem>
                <DropdownMenuItem
                  disabled={!safe}
                  onSelect={() => run({ action: "close", id: e.id })}
                >
                  Close
                </DropdownMenuItem>
                {e.kind === "competition" ? (
                  <DropdownMenuItem
                    disabled={!safe || !!e.winnerId}
                    onSelect={() => run({ action: "calculate-results", id: e.id })}
                  >
                    Calculate results
                  </DropdownMenuItem>
                ) : null}
              </>
            ) : null}
          </DropdownMenuContent>
        </DropdownMenu>
      </div>
      <div className="mt-4 flex flex-wrap items-center gap-1">
        <Button
          variant="ghost"
          size="sm"
          disabled={!safe}
          className={e.liked ? "text-highlight" : "text-muted-foreground"}
          aria-label={e.liked ? "Unlike" : "Like"}
          onClick={() => run({ action: "like", id: e.id })}
        >
          <Heart />
          {e.likes}
        </Button>
        <Button size="sm" variant="ghost" onClick={detail}>
          <MessageCircle />
          {e.comments}
        </Button>
        <Button
          size="icon"
          variant="ghost"
          title="Bookmark"
          aria-label="Bookmark"
          disabled={!safe}
          className={e.bookmarked ? "text-primary" : "text-muted-foreground"}
          onClick={() => run({ action: "bookmark", id: e.id })}
        >
          <Bookmark />
        </Button>
        <Button
          size="icon"
          variant="ghost"
          title="Share"
          aria-label="Share"
          onClick={() => {
            const url = new URL(
              `/social/${{ post: "feed", poem: "poetry", confession: "confessions", competition: "competitions", community: "communities", live: "live-arena", game: "games", announcement: "home" }[e.kind]}`,
              window.location.origin,
            );
            url.searchParams.set("entry", e.id);
            if (navigator.share)
              void navigator.share({ url: url.href, title: e.title }).catch(() => undefined);
            else if (navigator.clipboard)
              void navigator.clipboard.writeText(url.href).catch(() => undefined);
          }}
        >
          <Share2 />
        </Button>
        {e.kind === "community" ? (
          <Button
            variant="outline"
            size="sm"
            disabled={!safe}
            onClick={() => run({ action: e.member ? "leave" : "join", id: e.id })}
          >
            <Users />
            {e.member ? "Leave" : "Join"}
          </Button>
        ) : null}
        {e.kind === "competition" && e.status === "published" ? (
          <Button variant="outline" size="sm" disabled={!safe} onClick={detail}>
            <Trophy />
            Enter competition
          </Button>
        ) : null}
        {e.parentId && e.kind === "post" ? (
          <Button
            variant="outline"
            size="sm"
            disabled={!safe || !canVote(Date.now(), e.endsAt, e.voted)}
            onClick={() => run({ action: "vote", id: e.id })}
          >
            <Trophy />
            {e.voted ? "Voted" : "Vote"} · {e.votes}
          </Button>
        ) : null}
      </div>
      <Dialog open={report} onOpenChange={setReport}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Report content</DialogTitle>
            <DialogDescription>Send this content to the moderation queue.</DialogDescription>
          </DialogHeader>
          <Label htmlFor="report-reason">Reason</Label>
          <Textarea
            id="report-reason"
            maxLength={500}
            value={reason}
            onChange={(v) => setReason(v.target.value)}
          />
          <Button
            disabled={!safe || reason.trim().length < 3}
            onClick={async () => {
              if (await run({ action: "report", id: e.id, reason })) setReport(false);
            }}
          >
            Submit report
          </Button>
        </DialogContent>
      </Dialog>
    </article>
  );
}
function ContentComposer({
  open,
  onOpenChange,
  entry,
  kind,
  available,
  busy,
  run,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  entry: SocialEntry | null;
  kind: EntryKind;
  available: boolean;
  busy: boolean;
  run: (v: Omit<SocialAction, "requestId">) => Promise<boolean>;
}) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[85dvh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>
            {entry
              ? "Edit content"
              : kind === "confession"
                ? "Anonymous confession"
                : "Create content"}
          </DialogTitle>
          <DialogDescription>
            {kind === "confession"
              ? "Your identity is not included with the published confession."
              : "Save your contribution to Yaarzo."}
          </DialogDescription>
        </DialogHeader>
        <ComposeForm
          key={`${entry?.id ?? kind}:${open}`}
          entry={entry}
          kind={kind}
          available={available}
          busy={busy}
          run={run}
        />
      </DialogContent>
    </Dialog>
  );
}
function ComposeForm({
  entry,
  kind,
  available,
  busy,
  run,
}: {
  entry: SocialEntry | null;
  kind: EntryKind;
  available: boolean;
  busy: boolean;
  run: (v: Omit<SocialAction, "requestId">) => Promise<boolean>;
}) {
  const [title, setTitle] = useState(entry?.title ?? "");
  const [body, setBody] = useState(entry?.body ?? "");
  const [category, setCategory] = useState(entry?.category ?? "");
  const [language, setLanguage] = useState(entry?.language ?? "");
  const localTime = (value: string | null | undefined) => {
    if (!value) return "";
    const date = new Date(value);
    return new Date(date.getTime() - date.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
  };
  const [start, setStart] = useState(localTime(entry?.startsAt));
  const [end, setEnd] = useState(localTime(entry?.endsAt));
  const [reward, setReward] = useState(entry?.reward ?? 0);
  const [error, setError] = useState<string | null>(null);
  function submit(e: FormEvent) {
    e.preventDefault();
    const value = {
      action: entry ? ("edit" as const) : ("create" as const),
      kind,
      title,
      body,
      category,
      language,
      ...(entry ? { id: entry.id } : {}),
      ...(start ? { startsAt: new Date(start).toISOString() } : {}),
      ...(end ? { endsAt: new Date(end).toISOString() } : {}),
      reward,
    };
    const checked = actionSchema.safeParse({ ...value, requestId: crypto.randomUUID() });
    if (!checked.success) {
      setError(checked.error.issues[0]?.message ?? "Check the content.");
      return;
    }
    run(value);
  }
  return (
    <form onSubmit={submit} className="space-y-3">
      <Label htmlFor="content-title">Title</Label>
      <Input
        id="content-title"
        maxLength={160}
        value={title}
        onChange={(e) => setTitle(e.target.value)}
      />
      <Label htmlFor="content-body">{kind === "poem" ? "Poetry" : "Content"}</Label>
      <Textarea
        id="content-body"
        required
        maxLength={5000}
        rows={7}
        value={body}
        onChange={(e) => setBody(e.target.value)}
      />
      <div className="grid grid-cols-2 gap-3">
        <div>
          <Label htmlFor="content-category">Category</Label>
          <Input
            id="content-category"
            maxLength={40}
            value={category}
            onChange={(e) => setCategory(e.target.value)}
          />
        </div>
        <div>
          <Label htmlFor="content-language">Language</Label>
          <Input
            id="content-language"
            maxLength={40}
            value={language}
            onChange={(e) => setLanguage(e.target.value)}
          />
        </div>
      </div>
      {kind === "competition" ? (
        <>
          <Label htmlFor="content-start">Opening time</Label>
          <Input
            id="content-start"
            type="datetime-local"
            required
            value={start}
            onChange={(e) => setStart(e.target.value)}
          />
          <Label htmlFor="content-end">Closing time</Label>
          <Input
            id="content-end"
            type="datetime-local"
            required
            value={end}
            onChange={(e) => setEnd(e.target.value)}
          />
          <Label htmlFor="content-reward">Coin reward</Label>
          <Input
            id="content-reward"
            type="number"
            min={0}
            max={1000000}
            step={1}
            value={reward}
            onChange={(e) => setReward(Number(e.target.value))}
          />
        </>
      ) : null}
      {!available ? (
        <p className="text-sm text-muted-foreground">
          Saving is unavailable until this service is enabled.
        </p>
      ) : null}
      {error ? (
        <p role="alert" className="text-sm text-alert">
          {error}
        </p>
      ) : null}
      <Button type="submit" disabled={!available || busy}>
        {busy ? "Saving…" : "Save"}
      </Button>
    </form>
  );
}
function EntryConversation({
  id,
  section,
  userId,
  revision,
  admin,
  busy,
  run,
}: {
  id: string;
  section: string;
  userId: string;
  revision: number;
  admin: boolean;
  busy: boolean;
  run: (v: Omit<SocialAction, "requestId">) => Promise<boolean>;
}) {
  const load = useServerFn(getSocialPage);
  const [body, setBody] = useState("");
  const [reply, setReply] = useState<string | null>(null);
  const [page, setPage] = useState(0);
  const { data } = useSuspenseQuery({
    queryKey: ["social", userId, revision, section, "detail", id, page],
    queryFn: () =>
      load({
        data: { section, search: "", page, filter: "all", period: "all", admin, entryId: id },
      }),
    retry: false,
  });
  const entry = data.entries.find((e) => e.id === id);
  return (
    <div className="space-y-4">
      {entry ? (
        <div>
          <h2 className="font-bold">{entry.title}</h2>
          <p className="whitespace-pre-wrap break-words text-sm">{entry.body}</p>
        </div>
      ) : null}
      {data.message ? (
        <p role="status" className="text-sm text-muted-foreground">
          {data.message}
        </p>
      ) : null}
      {entry?.kind === "community" ? (
        <CommunityDetail entry={entry} data={data} userId={userId} busy={busy} run={run} />
      ) : null}
      {data.comments.map((c) => (
        <article key={c.id} className={`border-l-2 border-border pl-3 ${c.parentId ? "ml-4" : ""}`}>
          <h3 className="text-sm font-semibold">{c.authorName}</h3>
          <p className="whitespace-pre-wrap break-words text-sm">{c.body}</p>
          <div className="flex gap-2">
            <Button size="sm" variant="ghost" onClick={() => setReply(c.id)}>
              Reply
            </Button>
            {c.authorId === userId ? (
              <Button
                size="sm"
                variant="ghost"
                onClick={() => run({ action: "delete-comment", id: c.id })}
              >
                Delete
              </Button>
            ) : null}
          </div>
        </article>
      ))}
      {data.entries
        .filter((e) => e.parentId === id)
        .map((e) => (
          <article key={e.id} className="border-t border-border py-3">
            <h3 className="font-semibold">{e.authorName}</h3>
            <p className="whitespace-pre-wrap break-words text-sm">{e.body}</p>
            <Button
              variant="outline"
              size="sm"
              disabled={
                busy ||
                !data.ready ||
                e.authorId === userId ||
                entry?.status !== "published" ||
                (entry.startsAt !== null && Date.now() < Date.parse(entry.startsAt)) ||
                !canVote(Date.now(), e.endsAt, e.voted)
              }
              onClick={() => run({ action: "vote", id: e.id })}
            >
              <Trophy />
              {e.voted ? "Voted" : "Vote"} · {e.votes}
            </Button>
          </article>
        ))}
      <div className="flex justify-between">
        <Button variant="outline" disabled={!page} onClick={() => setPage((p) => p - 1)}>
          <ArrowLeft />
          Previous
        </Button>
        <span className="text-xs">Page {page + 1}</span>
        <Button variant="outline" disabled={!data.hasMore} onClick={() => setPage((p) => p + 1)}>
          Next
          <ArrowRight />
        </Button>
      </div>
      {entry && entry.kind !== "community" ? (
        <form
          onSubmit={async (e) => {
            e.preventDefault();
            const saved = await run({
              action: entry?.kind === "competition" ? "submit" : "comment",
              id,
              body,
              ...(reply ? { parentId: reply } : {}),
            });
            if (saved) {
              setBody("");
              setReply(null);
            }
          }}
          className="space-y-2"
        >
          {reply ? (
            <Button size="sm" variant="ghost" onClick={() => setReply(null)}>
              <X />
              Cancel reply
            </Button>
          ) : null}
          <Label htmlFor="comment-body">
            {entry?.kind === "competition" ? "Your submission" : "Comment"}
          </Label>
          <Textarea
            id="comment-body"
            value={body}
            maxLength={5000}
            onChange={(e) => setBody(e.target.value)}
          />
          <Button
            disabled={
              !data.ready ||
              busy ||
              !body.trim() ||
              entry.status !== "published" ||
              (entry.kind === "competition" &&
                (!entry.endsAt ||
                  Date.now() >= Date.parse(entry.endsAt) ||
                  (!!entry.startsAt && Date.now() < Date.parse(entry.startsAt)) ||
                  data.entries.some(
                    (submission) =>
                      submission.parentId === entry.id && submission.authorId === userId,
                  )))
            }
          >
            Submit
          </Button>
        </form>
      ) : null}
    </div>
  );
}
function ProfileEditor({
  profile,
  onSaved,
  revision,
}: {
  profile: SocialProfile | undefined;
  onSaved: () => void;
  revision: number;
}) {
  const save = useServerFn(saveChatProfile);
  const [error, setError] = useState<string | null>(null);
  const [saved, setSaved] = useState(false);
  const [busy, setBusy] = useState(false);
  const current = useSocialIdentity();
  const ref = useRef(current);
  ref.current = current;
  if (!profile)
    return <p className="text-sm text-muted-foreground">Your profile could not be found.</p>;
  return (
    <form
      key={profile.id}
      onSubmit={async (e) => {
        e.preventDefault();
        setBusy(true);
        setError(null);
        setSaved(false);
        const form = new FormData(e.currentTarget);
        try {
          const gender = form.get("gender");
          const r = await save({
            data: {
              displayName: String(form.get("name")),
              username: String(form.get("username")) || null,
              bio: String(form.get("bio")),
              gender:
                gender === "male" || gender === "female" || gender === "other" ? gender : null,
            },
          });
          if (ref.current.id !== profile.id || ref.current.revision !== revision) return;
          if (!r.ok) {
            setError(r.error);
            return;
          }
          setSaved(true);
          onSaved();
        } catch {
          if (ref.current.id === profile.id && ref.current.revision === revision)
            setError("Your profile could not be saved. Please retry.");
        } finally {
          if (ref.current.id === profile.id && ref.current.revision === revision) setBusy(false);
        }
      }}
      className="max-w-xl space-y-3"
    >
      <Label htmlFor="profile-name">Display name</Label>
      <Input id="profile-name" name="name" defaultValue={profile.name} required maxLength={40} />
      <Label htmlFor="profile-username">Username</Label>
      <Input
        id="profile-username"
        name="username"
        defaultValue={profile.username ?? ""}
        pattern="[A-Za-z0-9_]{3,20}"
      />
      <Label htmlFor="profile-bio">Bio</Label>
      <Textarea id="profile-bio" name="bio" maxLength={280} defaultValue={profile.bio ?? ""} />
      <input type="hidden" name="gender" value={profile.gender ?? ""} />
      <p className="text-xs text-muted-foreground">
        Profile visibility follows your existing account access rules. Avatar and cover uploads are
        unavailable until private media storage is approved.
      </p>
      {error ? (
        <p role="alert" className="text-sm text-alert">
          {error}
        </p>
      ) : null}
      {saved ? (
        <p role="status" className="text-sm text-success">
          Profile saved.
        </p>
      ) : null}
      <Button disabled={busy}>{busy ? "Saving…" : "Save profile"}</Button>
    </form>
  );
}
function NotificationPreferences({
  data,
  run,
  busy,
}: {
  data: SocialPage;
  run: (v: Omit<SocialAction, "requestId">) => Promise<boolean>;
  busy: boolean;
}) {
  return (
    <div className="space-y-3 border-t border-border pt-5">
      <h2 className="font-semibold">Notification preferences</h2>
      {["friend_requests", "messages", "feed", "competitions", "announcements"].map((key) => (
        <div key={key} className="flex items-center justify-between gap-3">
          <Label htmlFor={`pref-${key}`} className="capitalize">
            {key.replaceAll("_", " ")}
          </Label>
          <Switch
            id={`pref-${key}`}
            checked={data.preferences[key] ?? true}
            disabled={!data.ready || busy}
            onCheckedChange={(v) =>
              run({ action: "preferences", preferences: { ...data.preferences, [key]: v } })
            }
          />
        </div>
      ))}
    </div>
  );
}
function WalletView({
  data,
  admin,
  run,
  busy,
}: {
  data: SocialPage;
  admin: boolean;
  run: (v: Omit<SocialAction, "requestId">) => Promise<boolean>;
  busy: boolean;
}) {
  const [target, setTarget] = useState("");
  const [currency, setCurrency] = useState<"coins" | "xp">("coins");
  const [amount, setAmount] = useState(0);
  const [reason, setReason] = useState("");
  return (
    <div className="space-y-5">
      {data.ready ? (
        <div className="grid grid-cols-2 gap-4">
          <div className="border-l-2 border-amber pl-4">
            <Wallet className="mb-2 text-amber" />
            <p className="text-3xl font-extrabold">{data.balance.toLocaleString()}</p>
            <p className="text-xs text-muted-foreground">Coins</p>
          </div>
          <div className="border-l-2 border-primary pl-4">
            <Trophy className="mb-2 text-primary" />
            <p className="text-3xl font-extrabold">{data.xp.toLocaleString()}</p>
            <p className="text-xs text-muted-foreground">XP</p>
          </div>
        </div>
      ) : null}
      <div className="overflow-x-auto">
        <table className="w-full text-left text-sm">
          <thead>
            <tr className="border-b border-border">
              <th className="py-3">Date</th>
              <th>Reason</th>
              <th className="text-right">Amount</th>
            </tr>
          </thead>
          <tbody>
            {data.transactions.map((t) => (
              <tr key={t.id} className="border-b border-border">
                <td className="py-3 pr-3 whitespace-nowrap">
                  {new Date(t.createdAt).toLocaleDateString()}
                </td>
                <td className="min-w-32 break-words">{t.reason}</td>
                <td className="whitespace-nowrap text-right">
                  {t.amount > 0 ? "+" : ""}
                  {t.amount} {t.currency}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {admin ? (
        <form
          className="max-w-lg space-y-3"
          onSubmit={(e) => {
            e.preventDefault();
            run({
              action: currency === "xp" ? "adjust-xp" : "adjust-wallet",
              targetUserId: target,
              amount,
              reason,
            });
          }}
        >
          <h2 className="font-semibold">Audited adjustment</h2>
          <Label htmlFor="wallet-user">User ID</Label>
          <Input
            id="wallet-user"
            required
            value={target}
            onChange={(e) => setTarget(e.target.value)}
          />
          <Select
            value={currency}
            onValueChange={(value) => {
              if (value === "coins" || value === "xp") setCurrency(value);
            }}
          >
            <SelectTrigger aria-label="Adjustment currency">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="coins">Coins</SelectItem>
              <SelectItem value="xp">XP</SelectItem>
            </SelectContent>
          </Select>
          <Label htmlFor="wallet-amount">Amount</Label>
          <Input
            id="wallet-amount"
            type="number"
            step={1}
            min={-1000000}
            max={1000000}
            value={amount}
            onChange={(e) => setAmount(Number(e.target.value))}
          />
          <Label htmlFor="wallet-reason">Reason</Label>
          <Textarea
            id="wallet-reason"
            required
            minLength={3}
            maxLength={500}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
          />
          <Button disabled={!data.ready || busy || amount === 0}>Record adjustment</Button>
        </form>
      ) : null}
    </div>
  );
}
