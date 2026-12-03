import { RotateCw, X } from "lucide-react";
import { Button } from "@/components/ui/button";
import type { DraftImage } from "@/hooks/use-attachment-queue";

export function DraftImages({
  images,
  remove,
  retry,
}: {
  images: DraftImage[];
  remove: (id: string) => void;
  retry: (id: string) => void;
}) {
  if (!images.length) return null;
  return (
    <div
      className="mx-auto mb-2 grid max-w-4xl grid-cols-2 gap-2 sm:grid-cols-4"
      aria-label="Draft images"
    >
      {images.map((image) => (
        <article key={image.id} className="min-w-0 rounded-md border border-border p-2">
          <div className="relative aspect-[4/3] overflow-hidden rounded-sm bg-secondary">
            <img
              src={image.preview}
              alt={image.file.name}
              className="h-full w-full object-contain"
            />
            <Button
              type="button"
              variant="secondary"
              size="icon"
              className="absolute right-1 top-1 size-6"
              aria-label={`Remove ${image.file.name}`}
              title="Remove image"
              onClick={() => remove(image.id)}
            >
              <X />
            </Button>
          </div>
          <p className="mt-1 truncate text-xs text-muted-foreground">{image.file.name}</p>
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
  );
}
