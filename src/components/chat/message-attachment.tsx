import { useEffect, useRef, useState } from "react";
import { useServerFn } from "@tanstack/react-start";
import { Image as ImageIcon, FileText, Music, Video, RotateCw, X } from "lucide-react";
import { Button } from "@/components/ui/button";
import { getChatAttachmentUrl } from "@/lib/chat/chat.functions";
import { attachmentKind, attachmentLabel, type ChatAttachment } from "@/lib/chat/attachments";

export function MessageAttachment({ attachment }: { attachment: ChatAttachment }) {
  const kind = attachmentKind(attachment.mime);
  const label = attachmentLabel(attachment.mime);
  const Icon =
    kind === "image" ? ImageIcon : kind === "video" ? Video : kind === "audio" ? Music : FileText;
  const getUrl = useServerFn(getChatAttachmentUrl);
  const [url, setUrl] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const generation = useRef(0);
  useEffect(() => {
    const lifecycle = generation;
    lifecycle.current++;
    setUrl(null);
    setError(null);
    setBusy(false);
    return () => {
      lifecycle.current++;
    };
  }, [attachment.path, attachment.mime]);
  useEffect(() => {
    if (!url) return;
    const timer = setTimeout(() => setUrl(null), 25_000);
    return () => clearTimeout(timer);
  }, [url]);
  async function open() {
    const request = generation.current;
    setBusy(true);
    setError(null);
    try {
      const result = await getUrl({ data: { path: attachment.path } });
      if (request !== generation.current) return;
      if (result.ok) setUrl(result.data.url);
      else setError(result.error);
    } catch {
      if (request === generation.current) setError("Attachment could not be loaded. Try again.");
    } finally {
      if (request === generation.current) setBusy(false);
    }
  }
  return (
    <div className="mt-2 max-w-sm">
      {url ? (
        <div className="relative">
          {kind === "image" ? (
            <img
              src={url}
              alt="Chat attachment"
              referrerPolicy="no-referrer"
              className="max-h-64 w-full rounded-md object-contain"
              onError={() => {
                setUrl(null);
                setError("Image link expired. Open it again.");
              }}
            />
          ) : kind === "video" ? (
            <video
              src={url}
              controls
              preload="metadata"
              aria-label={label}
              className="max-h-64 w-full rounded-md"
              onError={() => {
                setUrl(null);
                setError("Video could not be played. Try again.");
              }}
            />
          ) : kind === "audio" ? (
            <audio
              src={url}
              controls
              preload="metadata"
              aria-label={label}
              className="w-full"
              onError={() => {
                setUrl(null);
                setError("Audio could not be played. Try again.");
              }}
            />
          ) : (
            <a
              href={url}
              target="_blank"
              rel="noopener noreferrer"
              download
              className="inline-block max-w-full break-words pr-10 text-sm text-primary underline"
            >
              {label}
            </a>
          )}
          <Button
            type="button"
            variant="outline"
            size="icon"
            aria-label="Close attachment"
            title="Close attachment"
            className="absolute right-1 top-1 size-7"
            onClick={() => setUrl(null)}
          >
            <X />
          </Button>
        </div>
      ) : (
        <Button
          type="button"
          variant="outline"
          size="sm"
          disabled={busy}
          onClick={() => void open()}
        >
          <Icon />
          {busy ? "Loading…" : kind === "image" ? "Open image" : label}
          <span className="text-muted-foreground">{Math.ceil(attachment.size / 1024)} KB</span>
          {error ? <RotateCw /> : null}
        </Button>
      )}
      {error ? (
        <p role="alert" className="mt-1 text-xs text-alert">
          {error}
        </p>
      ) : null}
    </div>
  );
}
