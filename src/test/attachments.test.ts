import { describe, expect, it } from "vitest";
import {
  ATTACHMENT_MAX_COUNT,
  attachmentPath,
  attachmentKind,
  imageSignatureMatches,
  ownsAttachmentPath,
  validateAttachment,
} from "@/lib/chat/attachments";

describe("V5 attachment contract", () => {
  it("limits each file to 1 through 50000000 bytes", () => {
    expect(validateAttachment("image/png", 1)).toBeNull();
    expect(validateAttachment("video/mp4", 50_000_000)).toBeNull();
    expect(validateAttachment("image/png", 0)).not.toBeNull();
    expect(validateAttachment("image/png", 50_000_001)).not.toBeNull();
  });
  it("supports images, video, audio and documents", () => {
    for (const mime of [
      "image/png", "image/jpeg", "image/webp", "image/gif", "image/heic",
      "video/mp4", "video/webm", "video/quicktime",
      "audio/mpeg", "audio/ogg", "audio/wav",
      "application/pdf", "application/zip",
    ])
      expect(validateAttachment(mime, 100)).toBeNull();
    expect(validateAttachment("image/svg+xml", 100)).not.toBeNull();
    expect(validateAttachment("text/html", 100)).not.toBeNull();
  });
  it("maps attachment kinds by mime type", () => {
    expect(attachmentKind("image/png")).toBe("image");
    expect(attachmentKind("video/mp4")).toBe("video");
    expect(attachmentKind("audio/mpeg")).toBe("audio");
    expect(attachmentKind("application/pdf")).toBe("file");
    expect(attachmentKind("application/x-rar-compressed")).toBe("file");
  });
  it("retains the four-file database contract", () => {
    expect(ATTACHMENT_MAX_COUNT).toBe(4);
  });
  it("validates image signatures rather than trusting file labels", () => {
    expect(
      imageSignatureMatches(new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]), "image/png"),
    ).toBe(true);
    expect(imageSignatureMatches(new Uint8Array([255, 216, 255]), "image/jpeg")).toBe(true);
    expect(imageSignatureMatches(new Uint8Array([71, 73, 70, 56, 57, 97]), "image/gif")).toBe(true);
    expect(
      imageSignatureMatches(
        new Uint8Array([82, 73, 70, 70, 0, 0, 0, 0, 87, 69, 66, 80]),
        "image/webp",
      ),
    ).toBe(true);
    expect(
      imageSignatureMatches(new TextEncoder().encode("<script>alert(1)</script>"), "image/png"),
    ).toBe(false);
  });
  it("prevents other owners and path traversal from being attached or deleted", () => {
    const owner = "11111111-1111-4111-8111-111111111111";
    const id = "22222222-2222-4222-8222-222222222222";
    const path = attachmentPath(owner, id, "image/jpeg");
    expect(path).toBe(`u/${owner}/${id}.jpg`);
    expect(ownsAttachmentPath(path, owner)).toBe(true);
    expect(ownsAttachmentPath(path, id)).toBe(false);
    expect(ownsAttachmentPath(`u/${owner}/../${id}.jpg`, owner)).toBe(false);
    expect(ownsAttachmentPath(`u/${owner}/${id}.svg`, owner)).toBe(false);
  });
});
