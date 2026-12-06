import { Suspense, useEffect, useState, type ReactNode } from "react";
import { Link } from "@tanstack/react-router";
import { useServerFn } from "@tanstack/react-start";
import { useSuspenseQuery } from "@tanstack/react-query";
import {
  ChevronRight,
  Feather,
  Flame,
  MessageCircle,
  Plus,
  Radio,
  Search,
  Sparkles,
  Trophy,
  Users,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { useSocialIdentity } from "@/lib/social/identity";
import { getSocialPage } from "@/lib/social/social.functions";
import type { SocialPage } from "@/lib/social/contracts";

export function FeedWelcome() {
  return (
    <header className="feed-welcome relative flex min-h-28 items-center overflow-hidden rounded-lg border border-primary/30 px-5 py-5 sm:px-6">
      <div className="relative z-10 min-w-0">
        <h1 className="font-display text-xl font-bold sm:text-2xl">
          Welcome to Yaarzo <span aria-hidden="true">👋</span>
        </h1>
        <p className="mt-2 text-xs text-muted-foreground sm:text-sm">Share · Connect · Belong</p>
      </div>
      <svg
        className="feed-landscape pointer-events-none absolute inset-y-0 right-0 h-full w-2/3"
        viewBox="0 0 500 160"
        preserveAspectRatio="xMaxYMid slice"
        aria-hidden="true"
      >
        <circle
          cx="380"
          cy="60"
          r="42"
          className="fill-primary/20 stroke-highlight/40"
          strokeWidth="1"
        />
        <path
          d="M0 150 130 100 180 125 245 55 320 120 350 98 440 145 500 105V160H0Z"
          className="fill-primary/25"
        />
        <path
          d="M0 160 140 135 210 150 300 100 370 148 425 115 500 150V160Z"
          className="fill-highlight/20"
        />
        <path d="m220 85 25-30 38 47-37-18Z" className="fill-highlight/30" />
        <path
          d="M0 160 160 153 235 140 340 158 440 142 500 154V160Z"
          className="fill-background/80"
        />
      </svg>
    </header>
  );
}

export function FeedFilters() {
  return (
    <nav
      aria-label="Feed views"
      className="feed-filters flex items-center gap-2 overflow-x-auto rounded-lg border border-border bg-card p-2 scrollbar-none"
    >
      {[
        { section: "feed", label: "For You", icon: Sparkles },
        { section: "trending", label: "Trending", icon: Flame },
        { section: "poetry", label: "Poetry", icon: Feather },
        { section: "live-arena", label: "Live", icon: Radio },
      ].map(({ section, label, icon: Icon }) => (
        <Button
          key={section}
          size="sm"
          variant={section === "feed" ? "default" : "secondary"}
          className="shrink-0 rounded-full"
          asChild
        >
          <Link to="/social/$section" params={{ section }} search={{}}>
            <Icon />
            {label}
          </Link>
        </Button>
      ))}
    </nav>
  );
}

export function FeedAccountPrompt({ composeRequest }: { composeRequest: number }) {
  const [open, setOpen] = useState(false);
  useEffect(() => {
    if (composeRequest > 0) setOpen(true);
  }, [composeRequest]);
  return (
    <>
      <section className="feed-composer rounded-lg border border-border bg-card p-4">
        <div className="grid grid-cols-[auto_minmax(0,1fr)] items-center gap-3">
          <span className="flex size-10 shrink-0 items-center justify-center rounded-full border border-primary/40 bg-primary/10 text-primary">
            <Users className="size-5" />
          </span>
          <Button
            variant="outline"
            className="h-10 min-w-0 justify-start rounded-full text-xs text-muted-foreground"
            onClick={() => setOpen(true)}
          >
            What's on your mind?
          </Button>
        </div>
        <div className="mt-3 flex flex-wrap gap-1 border-t border-border pt-2">
          <Button variant="ghost" size="sm" asChild>
            <Link to="/social/$section" params={{ section: "poetry" }} search={{}}>
              <Feather className="text-highlight" />
              Poetry
            </Link>
          </Button>
          <Button variant="ghost" size="sm" asChild>
            <Link to="/social/$section" params={{ section: "live-arena" }} search={{}}>
              <Radio className="text-cyan" />
              Live
            </Link>
          </Button>
          <Button variant="ghost" size="sm" onClick={() => setOpen(true)}>
            <Plus className="text-success" />
            Post
          </Button>
        </div>
      </section>
      <FeedFilters />
      <section className="rounded-lg border border-border bg-card p-5 text-center">
        <MessageCircle className="mx-auto mb-3 size-6 text-primary" />
        <h2 className="text-sm font-bold">Your community is waiting</h2>
        <p className="mt-2 text-xs text-muted-foreground">
          Sign in to see your feed and share a post.
        </p>
        {open ? (
          <p role="status" className="mt-3 text-xs text-highlight">
            Sign in to create your post.
          </p>
        ) : null}
        <Button size="sm" className="mt-4" asChild>
          <Link to="/">Open my account</Link>
        </Button>
      </section>
    </>
  );
}

function Widget({
  title,
  section,
  icon,
  children,
}: {
  title: string;
  section: string;
  icon: ReactNode;
  children: ReactNode;
}) {
  return (
    <section className="feed-widget rounded-lg border border-border bg-card p-4">
      <div className="mb-4 grid grid-cols-[minmax(0,1fr)_auto] items-center gap-2">
        <h2 className="flex min-w-0 items-center gap-2 text-sm font-bold">
          {icon}
          <span className="truncate">{title}</span>
        </h2>
        <Button
          size="icon"
          variant="ghost"
          className="size-6 text-muted-foreground"
          aria-label={`Open ${title}`}
          title={`Open ${title}`}
          asChild
        >
          <Link to="/social/$section" params={{ section }} search={{}}>
            <ChevronRight />
          </Link>
        </Button>
      </div>
      {children}
    </section>
  );
}

function WidgetList({ pages }: { pages?: Record<string, SocialPage | null> }) {
  const xp = pages?.["wallet"];
  const friends = pages?.["find-friends"];
  const communities = pages?.["communities"];
  const live = pages?.["live-arena"];
  const trending = pages?.["trending"];
  const empty = (ready: boolean | undefined, label: string) => (
    <p className="text-xs leading-5 text-muted-foreground">
      {ready ? label : "Sign in to view your community activity."}
    </p>
  );
  return (
    <>
      <Widget
        title="My Progress"
        section="wallet"
        icon={<Trophy className="size-4 text-primary" />}
      >
        <div className="grid grid-cols-[auto_minmax(0,1fr)] items-center gap-3">
          <span className="flex size-12 items-center justify-center rounded-lg border border-primary/40 bg-primary/10 text-primary">
            <Sparkles className="size-6" />
          </span>
          <div className="min-w-0">
            <p className="text-xl font-bold text-amber">
              {xp?.ready ? xp.xp.toLocaleString() : "—"}{" "}
              <span className="text-xs text-muted-foreground">XP</span>
            </p>
            <p className="mt-1 text-xs text-muted-foreground">
              {xp?.ready ? "Your current XP" : "Account activity unavailable"}
            </p>
          </div>
        </div>
        <Button variant="secondary" size="sm" className="mt-4 w-full justify-between" asChild>
          <Link to="/social/$section" params={{ section: "wallet" }} search={{}}>
            XP history
            <ChevronRight />
          </Link>
        </Button>
      </Widget>
      <Widget
        title="Find Friends"
        section="find-friends"
        icon={<Users className="size-4 text-highlight" />}
      >
        {friends?.ready && friends.profiles.length ? (
          <div className="space-y-4">
            {friends.profiles.slice(0, 3).map((person) => (
              <div
                key={person.id}
                className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-2"
              >
                <span className="flex size-9 items-center justify-center overflow-hidden rounded-full border border-primary/40 bg-primary/10 text-xs font-bold text-primary">
                  {person.avatarUrl ? (
                    <img
                      src={person.avatarUrl}
                      alt={person.name}
                      className="size-full object-cover"
                    />
                  ) : (
                    person.name.slice(0, 2).toUpperCase()
                  )}
                </span>
                <div className="min-w-0">
                  <p className="truncate text-xs font-bold">{person.name}</p>
                  <p className="truncate text-[10px] capitalize text-muted-foreground">
                    {person.friendship === "none" ? "Yaarzo member" : person.friendship}
                  </p>
                </div>
                <Button variant="secondary" size="sm" asChild>
                  <Link to="/social/$section" params={{ section: "find-friends" }} search={{}}>
                    View
                  </Link>
                </Button>
              </div>
            ))}
          </div>
        ) : (
          empty(friends?.ready, "No suggestions yet.")
        )}
      </Widget>
      <Widget
        title="Live Arena"
        section="live-arena"
        icon={<Radio className="size-4 text-highlight" />}
      >
        {live?.ready && live.entries.length
          ? live.entries.slice(0, 1).map((entry) => (
              <div key={entry.id}>
                <p className="text-sm font-bold">{entry.title}</p>
                <p className="mt-2 text-xs text-muted-foreground">{entry.category}</p>
                <Button size="sm" className="mt-3" asChild>
                  <Link
                    to="/social/$section"
                    params={{ section: "live-arena" }}
                    search={{ entry: entry.id }}
                  >
                    View arena
                  </Link>
                </Button>
              </div>
            ))
          : empty(live?.ready, "No live events yet.")}
      </Widget>
      <Widget
        title="Communities"
        section="communities"
        icon={<Users className="size-4 text-cyan" />}
      >
        {communities?.ready && communities.entries.length ? (
          <div className="space-y-3">
            {communities.entries.slice(0, 3).map((entry) => (
              <Link
                className="block text-xs font-semibold hover:text-primary"
                key={entry.id}
                to="/social/$section"
                params={{ section: "communities" }}
                search={{ entry: entry.id }}
              >
                {entry.title}
              </Link>
            ))}
          </div>
        ) : (
          empty(communities?.ready, "No communities yet.")
        )}
      </Widget>
      <Widget
        title="Trending Hashtags"
        section="trending"
        icon={<Flame className="size-4 text-amber" />}
      >
        {trending?.ready && trending.topics.length ? (
          <div className="space-y-3">
            {trending.topics.slice(0, 5).map((topic) => (
              <div key={topic.name} className="grid grid-cols-[minmax(0,1fr)_auto] gap-2 text-xs">
                <span className="truncate">#{topic.name}</span>
                <span className="text-muted-foreground">{topic.posts} posts</span>
              </div>
            ))}
          </div>
        ) : (
          empty(trending?.ready, "No trending topics yet.")
        )}
      </Widget>
    </>
  );
}

function FeedWidgetData({ id, revision }: { id: string; revision: number }) {
  const load = useServerFn(getSocialPage);
  const { data } = useSuspenseQuery({
    queryKey: ["social", id, revision, "feed-widgets"],
    queryFn: async () =>
      Object.fromEntries(
        await Promise.all(
          ["wallet", "find-friends", "communities", "live-arena", "trending"].map(
            async (section) => {
              try {
                return [
                  section,
                  await load({
                    data: {
                      section,
                      page: 0,
                      search: "",
                      filter: section === "trending" ? "topics" : "all",
                      period: "all",
                      admin: false,
                    },
                  }),
                ] as const;
              } catch {
                return [section, null] as const;
              }
            },
          ),
        ),
      ),
    staleTime: 30_000,
    retry: false,
  });
  return <WidgetList pages={data} />;
}

export function FeedDashboard({ children }: { children: ReactNode }) {
  const { id, revision } = useSocialIdentity();
  const [expanded, setExpanded] = useState(false);
  const widgets = id ? (
    <Suspense fallback={<WidgetList />}>
      <FeedWidgetData key={`${id}:${revision}`} id={id} revision={revision} />
    </Suspense>
  ) : (
    <WidgetList />
  );
  return (
    <div className="feed-dashboard mx-auto grid w-full min-w-0 items-start gap-5 p-4 lg:p-5">
      <div className="feed-main min-w-0 space-y-4">
        <FeedWelcome />
        {children}
        <div className="feed-mobile-widgets xl:hidden">
          <Button
            variant="outline"
            className="w-full"
            aria-expanded={expanded}
            onClick={() => setExpanded((value) => !value)}
          >
            <Search />
            Community highlights
            <ChevronRight className={expanded ? "rotate-90" : ""} />
          </Button>
          {expanded ? <div className="mt-4 grid gap-4 sm:grid-cols-2">{widgets}</div> : null}
        </div>
      </div>
      <aside aria-label="Feed highlights" className="feed-right hidden min-w-0 space-y-4 xl:block">
        {widgets}
      </aside>
    </div>
  );
}
