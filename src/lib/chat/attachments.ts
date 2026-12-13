// Physical V5 storage contract, not chat rate limits or administrator settings.
export const ATTACHMENT_BUCKET = "chat-attachments";
export const ATTACHMENT_MAX_BYTES = 5_242_880;
export const ATTACHMENT_MAX_COUNT = 4;
export const ATTACHMENT_MIMES = ["image/png", "image/jpeg", "image/webp", "image/gif"] as const;
export type AttachmentMime = (typeof ATTACHMENT_MIMES)[number];
export type ChatAttachment = { id: string; path: string; mime: string; size: number };
export type UploadedAttachment = { path: string; mime: AttachmentMime; size: number };

export function validateAttachment(type: string, size: number): string | null {
  if (!ATTACHMENT_MIMES.some((mime) => mime === type))
    return "Choose a PNG, JPEG, WebP or GIF image.";
  if (!Number.isInteger(size) || size < 1 || size > ATTACHMENT_MAX_BYTES)
    return "Images must be between 1 byte and 5 MB.";
  return null;
}

export function attachmentPath(userId: string, id: string, mime: string): string {
  const extension: Record<string, string> = {
    "image/png": "png",
    "image/jpeg": "jpg",
    "image/webp": "webp",
    "image/gif": "gif",
  };
  const ext = extension[mime];
  if (!ext) throw new Error("Invalid image type");
  return `u/${userId}/${id}.${ext}`;
}

export function ownsAttachmentPath(path: string, userId: string): boolean {
  const parts = path.split("/");
  return (
    parts.length === 3 &&
    parts[0] === "u" &&
    parts[1] === userId &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(png|jpg|webp|gif)$/i.test(
      parts[2] ?? "",
    )
  );
}

export function imageSignatureMatches(bytes: Uint8Array, mime: string): boolean {
  const starts = (signature: number[], offset = 0) =>
    signature.every((value, index) => bytes[offset + index] === value);
  if (mime === "image/png") return starts([137, 80, 78, 71, 13, 10, 26, 10]);
  if (mime === "image/jpeg") return starts([255, 216, 255]);
  if (mime === "image/webp") return starts([82, 73, 70, 70]) && starts([87, 69, 66, 80], 8);
  if (mime === "image/gif")
    return starts([71, 73, 70, 56, 55, 97]) || starts([71, 73, 70, 56, 57, 97]);
  return false;
}

// Rendering derives kind from persisted MIME, not a new database column.
export function attachmentKind(mime: string): "image" | "video" | "audio" | "file" {
  if (mime.startsWith("image/")) return "image";
  if (mime.startsWith("video/")) return "video";
  if (mime.startsWith("audio/")) return "audio";
  return "file";
}
export function attachmentLabel(mime: string): string {
  const labels: Record<string, string> = {
    "image/png": "PNG image",
    "image/jpeg": "JPEG image",
    "image/webp": "WebP image",
    "image/gif": "GIF image",
    "video/mp4": "MP4 video",
    "video/webm": "WebM video",
    "video/quicktime": "MOV video",
    "audio/mpeg": "MP3 audio",
    "audio/ogg": "OGG audio",
    "audio/wav": "WAV audio",
    "application/pdf": "PDF document",
    "application/zip": "ZIP archive",
  };
  return labels[mime] ?? "File attachment";
}
