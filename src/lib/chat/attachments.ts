// Physical V5 storage contract.
export const ATTACHMENT_BUCKET = "chat-attachments";
export const ATTACHMENT_MAX_BYTES = 50_000_000; // 50 MB
export const ATTACHMENT_MAX_COUNT = 4;
export const ATTACHMENT_MIMES = [
  "image/png","image/jpeg","image/webp","image/gif","image/heic","image/heif",
  "video/mp4","video/webm","video/quicktime","video/x-matroska",
  "audio/mpeg","audio/ogg","audio/webm","audio/mp4","audio/aac","audio/m4a","audio/wav",
  "application/pdf",
  "application/zip","application/x-rar-compressed",
] as const;
export type AttachmentMime = (typeof ATTACHMENT_MIMES)[number];
export type ChatAttachment = { id: string; path: string; mime: string; size: number; kind: string };
export type UploadedAttachment = { path: string; mime: AttachmentMime; size: number };

const MIME_TO_EXT: Record<string, string> = {
  "image/png":"png","image/jpeg":"jpg","image/webp":"webp","image/gif":"gif",
  "image/heic":"heic","image/heif":"heif",
  "video/mp4":"mp4","video/webm":"webm","video/quicktime":"mov","video/x-matroska":"mkv",
  "audio/mpeg":"mp3","audio/ogg":"ogg","audio/webm":"webm","audio/mp4":"m4a","audio/aac":"aac","audio/m4a":"m4a","audio/wav":"wav",
  "application/pdf":"pdf","application/zip":"zip","application/x-rar-compressed":"rar",
};

const MIME_TO_KIND: Record<string, string> = {
  "image/png":"image","image/jpeg":"image","image/webp":"image","image/gif":"image","image/heic":"image","image/heif":"image",
  "video/mp4":"video","video/webm":"video","video/quicktime":"video","video/x-matroska":"video",
  "audio/mpeg":"audio","audio/ogg":"audio","audio/webm":"audio","audio/mp4":"audio","audio/aac":"audio","audio/m4a":"audio","audio/wav":"audio",
  "application/pdf":"file","application/zip":"file","application/x-rar-compressed":"file",
};

// Extensions that attachmentPath() can produce — the only paths V5 may
// attach or delete. Anything else (including traversal or .svg) is refused.
const ALLOWED_EXTENSIONS = new Set(Object.values(MIME_TO_EXT));

export function attachmentKind(mime: string): string {
  return MIME_TO_KIND[mime] ?? "file";
}

const EXT_TO_KIND: Record<string, string> = {
  png: "image", jpg: "image", jpeg: "image", webp: "image", gif: "image", heic: "image", heif: "image",
  mp4: "video", webm: "video", mov: "video", mkv: "video",
  mp3: "audio", ogg: "audio", m4a: "audio", aac: "audio", wav: "audio",
  pdf: "file", zip: "file", rar: "file",
};

/** Derive attachment kind from a storage path like `u/{userId}/{uuid}.{ext}`. */
export function kindFromPath(path: string): string {
  const ext = (path.split(".").pop() ?? "").toLowerCase();
  return EXT_TO_KIND[ext] ?? "file";
}

export function attachmentLabel(mime: string): string {
  const map: Record<string,string> = {
    "image/png":"PNG image","image/jpeg":"JPEG image","image/webp":"WebP image","image/gif":"GIF image",
    "video/mp4":"MP4 video","video/webm":"WebM video","video/quicktime":"MOV video",
    "audio/mpeg":"MP3 audio","audio/ogg":"OGG audio","audio/wav":"WAV audio",
    "application/pdf":"PDF document","application/zip":"ZIP archive",
  };
  return map[mime] ?? mime;
}

export function validateAttachment(type: string, size: number): string | null {
  if (!ATTACHMENT_MIMES.some((mime) => mime === type))
    return "Unsupported file type.";
  if (!Number.isInteger(size) || size < 1 || size > ATTACHMENT_MAX_BYTES)
    return `File must be between 1 byte and ${Math.round(ATTACHMENT_MAX_BYTES / 1048576)} MB.`;
  return null;
}

export function attachmentPath(userId: string, id: string, mime: string): string {
  const ext = MIME_TO_EXT[mime] ?? "bin";
  return `u/${userId}/${id}.${ext}`;
}

export function ownsAttachmentPath(path: string, userId: string): boolean {
  const parts = path.split("/");
  if (parts.length !== 3 || parts[0] !== "u" || parts[1] !== userId) return false;
  const name = parts[2] ?? "";
  const uuidOk = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(name.split(".")[0]);
  if (!uuidOk) return false;
  // Only extensions produced by attachmentPath() are deletable/attachable.
  const ext = (name.split(".").pop() ?? "").toLowerCase();
  return ALLOWED_EXTENSIONS.has(ext);
}

// Magic-byte signatures for the file types we accept.
const MAGIC: Record<string, { sig: number[]; offset?: number }> = {
  "image/png":        { sig: [137,80,78,71,13,10,26,10] },
  "image/jpeg":       { sig: [255,216,255] },
  "image/webp":       { sig: [87,69,66,80], offset: 8 },  // "WEBP" after RIFF header
  "image/gif":        { sig: [71,73,70,56] },              // "GIF8"
  "image/heic":       { sig: [102,116,121,112,104,101,105,99], offset: 4 }, // "heic" after ftyp
  "image/heif":       { sig: [102,116,121,112,104,101,105,102], offset: 4 }, // "heif" after ftyp
  "video/mp4":        { sig: [109,112,52,32], offset: 4 }, // "mp4 " after ftyp
  "video/webm":       { sig: [0x1A,0x45,0xDF,0xA3] },
  "video/quicktime":  { sig: [109,111,118,105], offset: 4 }, // "mov" after ftyp
  "video/x-matroska": { sig: [0x1A,0x45,0xDF,0xA3] },
  "audio/mpeg":       { sig: [255,251] },
  "audio/ogg":        { sig: [79,103,103,83] },             // "OggS"
  "audio/webm":       { sig: [0x1A,0x45,0xDF,0xA3] },
  "audio/mp4":        { sig: [105,115,111,109], offset: 4 }, // "isom" after ftyp
  "audio/aac":        { sig: [255,241] },
  "audio/m4a":        { sig: [105,115,111,109], offset: 4 }, // "isom" after ftyp
  "audio/wav":        { sig: [87,65,86,69], offset: 8 },    // "WAVE" after RIFF header
  "application/pdf":  { sig: [37,80,68,70] },               // "%PDF"
  "application/zip":  { sig: [80,75,3,4] },                 // "PK"
};

export function imageSignatureMatches(bytes: Uint8Array, mime: string): boolean {
  const entry = MAGIC[mime];
  if (!entry) return true; // no signature check for unrecognized types
  const offset = entry.offset ?? 0;
  if (bytes.length < offset + entry.sig.length) return false;
  return entry.sig.every((v, i) => bytes[offset + i] === v);
}
