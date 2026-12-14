import { useState } from "react";
import { Expand, FileText, Music, RotateCw, Trash2, Video, X } from "lucide-react";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
} from "@/components/ui/dialog";
import type { DraftImage } from "@/hooks/use-attachment-queue";
import { attachmentKind } from "@/lib/chat/attachments";

function FileTile({ image, onPreview }: { image: DraftImage; onPreview: (id: string) => void }) {
  const kind = attachmentKind(image.file.type);
  if (kind === "image") {
    return (
      <div className="relative aspect-[4/3] overflow-hidden rounded-sm bg-secondary">
        <img src={image.preview} alt={image.file.name} className="h-full w-full object-contain" />
        <Button
          type="button"
          variant="secondary"
          size="icon"
          className="absolute bottom-1 right-1 size-6"
          aria-label={`Preview ${image.file.name}`}
          title="Preview"
          onClick={() => onPreview(image.id)}
        >
          <Expand />
        </Button>
      </div>
    );
  }
  const Icon = kind === "video" ? Video : kind === "audio" ? Music : FileText;
  return (
    <div className="flex aspect-[4/3] items-center justify-center rounded-sm bg-secondary">
      <Icon className="size-8 text-muted-foreground" />
    </div>
  );
}

export function DraftImages({
  images,
  remove,
  retry,
  retryAll,
  clear,
}: {
  images: DraftImage[];
  remove: (id: string) => void;
  retry: (id: string) => void;
  retryAll: () => void;
  clear: () => void;
}) {
  const [previewId, setPreviewId] = useState<string | null>(null);
  const preview = images.find((image) => image.id === previewId);
  if (!images.length) return null;
  return (
    <>
      <div className="mx-auto mb-2 flex max-w-4xl flex-wrap items-center justify-between gap-2">
        <p role="status" className="text-xs text-muted-foreground">
          {images.length}/4 files · {images.filter((image) => image.state === "ready").length}{" "}
          ready
        </p>
        <div className="flex gap-1">
          {images.some((image) => image.state === "failed") ? (
            <Button type="button" variant="ghost" size="sm" onClick={retryAll}>
              <RotateCw />
              Retry failed
            </Button>
          ) : null}
          <Button
            type="button"
            variant="ghost"
            size="icon"
            aria-label="Remove all files"
            title="Remove all"
            onClick={clear}
          >
            <Trash2 />
          </Button>
        </div>
      </div>
      <div
        className="mx-auto mb-2 grid max-w-4xl grid-cols-2 gap-2 sm:grid-cols-4"
        aria-label="Draft files"
      >
        {images.map((image) => (
          <article key={image.id} className="min-w-0 rounded-md border border-border p-2">
            <FileTile image={image} onPreview={setPreviewId} />
            <div className="mt-1 flex items-center justify-between gap-1">
              <p className="truncate text-xs text-muted-foreground">{image.file.name}</p>
              <Button
                type="button"
                variant="secondary"
                size="icon"
                className="size-6 shrink-0"
                aria-label={`Remove ${image.file.name}`}
                title="Remove"
                onClick={() => remove(image.id)}
              >
                <X />
              </Button>
            </div>
            <p role="status" className="text-xs text-muted-foreground">
              {image.state === "ready"
                ? "Ready"
                : image.state === "failed"
                  ? "Upload failed"
                  : image.state === "queued"
                    ? "Queued"
                    : "Uploading…"}
            </p>
            {image.error ? (
              <p role="alert" className="break-words text-xs text-alert">
                {image.error}
              </p>
            ) : null}
            {image.state === "failed" ? (
              <Button type="button" variant="ghost" size="sm" onClick={() => retry(image.id)}>
                <RotateCw />
                Retry
              </Button>
            ) : null}
          </article>
        ))}
      </div>
      <Dialog
        open={!!preview}
        onOpenChange={(open) => {
          if (!open) setPreviewId(null);
        }}
      >
        <DialogContent className="max-h-[90dvh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle className="break-all">{preview?.file.name}</DialogTitle>
            <DialogDescription>
              {preview ? `${(preview.file.size / 1024).toFixed(1)} KB · ${preview.state}` : ""}
            </DialogDescription>
          </DialogHeader>
          {preview && attachmentKind(preview.file.type) === "image" ? (
            <img
              src={preview.preview}
              alt={preview.file.name}
              className="max-h-[60dvh] w-full object-contain"
            />
          ) : preview ? (
            <div className="flex flex-col items-center gap-3 py-8">
              <FileText className="size-16 text-muted-foreground" />
              <p className="text-sm text-muted-foreground">{preview.file.type || "Unknown file type"}</p>
            </div>
          ) : null}
        </DialogContent>
      </Dialog>
    </>
  );
}
