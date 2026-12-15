import { useEffect, useRef, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import { useServerFn } from "@tanstack/react-start";
import { RotateCcw, Save } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { useSocialIdentity } from "@/lib/social/identity";
import { getAdminFavicon, resetAdminFavicon, saveAdminFavicon } from "@/lib/favicon.functions";
import {
  FAVICON_SIZE,
  FAVICON_SOURCE_MAX_BYTES,
  bytesToBase64,
  faviconHref,
  faviconSourceKind,
  unsafeSvg,
  validateFaviconPng,
} from "@/lib/favicon";

/** Turns a PNG, ICO or SVG into a 48×48 PNG in the browser; the original file is never uploaded. */
async function toFaviconPng(file: File): Promise<Uint8Array | string> {
  if (file.size < 1 || file.size > FAVICON_SOURCE_MAX_BYTES)
    return "Choose a favicon file smaller than 512 KB.";
  const source = new Uint8Array(await file.arrayBuffer());
  const kind = faviconSourceKind(file.name, source);
  if (!kind) return "Choose a PNG, ICO or SVG file.";
  if (kind === "svg" && unsafeSvg(new TextDecoder().decode(source)))
    return "This SVG contains scripts or external content and cannot be used.";
  const type = kind === "svg" ? "image/svg+xml" : kind === "ico" ? "image/x-icon" : "image/png";
  const url = URL.createObjectURL(new Blob([source], { type }));
  try {
    const image = new Image();
    image.src = url;
    await image.decode();
    const { naturalWidth: width, naturalHeight: height } = image;
    if (kind !== "svg" && (!width || !height)) return "This image could not be read.";
    if (width && height && width !== height)
      return "Choose a square image, ideally 32×32 or 48×48 pixels.";
    if (kind !== "svg" && (width < 16 || width > 1024))
      return "Choose an image between 16 and 1024 pixels wide.";
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = FAVICON_SIZE;
    const context = canvas.getContext("2d");
    if (!context) return "This browser cannot prepare the favicon.";
    context.drawImage(image, 0, 0, FAVICON_SIZE, FAVICON_SIZE);
    const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, "image/png"));
    if (!blob) return "This image could not be converted safely.";
    const png = new Uint8Array(await blob.arrayBuffer());
    return validateFaviconPng(png) ?? png;
  } catch {
    return "This image could not be read or converted safely.";
  } finally {
    URL.revokeObjectURL(url);
  }
}

export function FaviconSettings() {
  const identity = useSocialIdentity();
  const router = useRouter();
  const load = useServerFn(getAdminFavicon);
  const save = useServerFn(saveAdminFavicon);
  const reset = useServerFn(resetAdminFavicon);
  const current = useRef(identity);
  current.current = identity;
  const [draft, setDraft] = useState<{ png: Uint8Array; url: string; name: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState<{ text: string; error: boolean } | null>(null);
  const query = useQuery({
    queryKey: ["admin", "favicon", identity.id, identity.revision],
    queryFn: () => load(),
    enabled: !!identity.id,
    retry: false,
  });
  useEffect(
    () => () => {
      if (draft) URL.revokeObjectURL(draft.url);
    },
    [draft],
  );
  const same = (started: typeof identity) =>
    current.current.id === started.id && current.current.revision === started.revision;

  async function choose(file: File | undefined) {
    if (!file) return;
    const started = identity;
    setBusy(true);
    setNote(null);
    const result = await toFaviconPng(file);
    if (!same(started)) return;
    setBusy(false);
    if (typeof result === "string") {
      setDraft(null);
      setNote({ text: result, error: true });
      return;
    }
    setDraft({
      png: result,
      url: URL.createObjectURL(new Blob([result.buffer as ArrayBuffer], { type: "image/png" })),
      name: file.name,
    });
  }
  async function run(action: "save" | "reset") {
    const started = identity;
    setBusy(true);
    setNote(null);
    try {
      if (action === "save") {
        if (!draft) return;
        await save({ data: { png: bytesToBase64(draft.png) } });
      } else await reset();
      if (!same(started)) return;
      setDraft(null);
      setNote({
        text:
          action === "save"
            ? "Favicon saved. The website logo is unchanged."
            : "Custom favicon removed. The default Yaarzo favicon is active.",
        error: false,
      });
      await Promise.all([query.refetch(), router.invalidate()]);
    } catch (error) {
      if (same(started))
        setNote({
          text:
            error instanceof Error && /favicon/i.test(error.message)
              ? error.message
              : "The favicon could not be updated. Please retry.",
          error: true,
        });
    } finally {
      if (same(started)) setBusy(false);
    }
  }

  if (!query.data)
    return query.isError ? (
      <p role="alert" className="rounded-lg border border-border p-5">
        Favicon settings could not be loaded.
      </p>
    ) : null;
  const active = faviconHref(query.data);
  return (
    <article
      className="rounded-xl border border-border bg-card p-6"
      aria-labelledby="favicon-title"
    >
      <p className="text-xs uppercase text-muted-foreground">Settings → Branding</p>
      <h2 id="favicon-title" className="mt-1 text-xl font-extrabold">
        Favicon
      </h2>
      <p className="mt-2 text-sm text-muted-foreground">
        The browser-tab icon is saved separately from the website logo. Changing one never changes
        the other.
      </p>
      <div className="mt-5 grid gap-6 sm:grid-cols-2">
        <div>
          <h3 className="font-bold">Currently active favicon</h3>
          <div className="mt-3 flex items-end gap-4 rounded-lg border border-border bg-background p-4">
            {[16, 32, 48].map((size) => (
              <img
                key={size}
                src={active}
                width={size}
                height={size}
                alt={`Active favicon at ${size} pixels`}
              />
            ))}
          </div>
          <p className="mt-2 text-xs text-muted-foreground">
            {query.data.custom ? "Custom favicon" : "Default Yaarzo favicon"}
          </p>
        </div>
        <div>
          <h3 className="font-bold">New favicon preview</h3>
          <div className="mt-3 flex min-h-[82px] items-end gap-4 rounded-lg border border-border bg-background p-4">
            {draft ? (
              [16, 32, 48].map((size) => (
                <img
                  key={size}
                  src={draft.url}
                  width={size}
                  height={size}
                  alt={`New favicon at ${size} pixels`}
                />
              ))
            ) : (
              <p className="text-xs text-muted-foreground">Choose a file to preview it here.</p>
            )}
          </div>
          <p className="mt-2 break-words text-xs text-muted-foreground">
            {draft ? `${draft.name} · not saved yet` : "Nothing selected"}
          </p>
        </div>
      </div>
      <label htmlFor="favicon-file" className="mt-6 block text-sm font-semibold">
        Upload favicon
      </label>
      <p className="text-xs text-muted-foreground">
        PNG, ICO or SVG · square · 32×32 or 48×48 recommended · maximum 512 KB. It is saved as a
        48×48 PNG.
      </p>
      <Input
        id="favicon-file"
        type="file"
        accept=".png,.ico,.svg,image/png,image/x-icon,image/vnd.microsoft.icon,image/svg+xml"
        className="mt-2 max-w-md"
        disabled={busy}
        onChange={(event) => {
          const file = event.target.files?.[0];
          event.target.value = "";
          void choose(file);
        }}
      />
      <div className="mt-4 flex flex-wrap gap-2">
        <Button disabled={busy || !draft} onClick={() => void run("save")}>
          <Save size={16} />
          {busy ? "Working…" : "Save favicon"}
        </Button>
        <Button
          variant="outline"
          disabled={busy || !query.data.custom}
          onClick={() => void run("reset")}
        >
          <RotateCcw size={16} />
          Remove and restore default
        </Button>
      </div>
      {note && (
        <p role={note.error ? "alert" : "status"} className="mt-3 text-sm">
          {note.text}
        </p>
      )}
    </article>
  );
}
