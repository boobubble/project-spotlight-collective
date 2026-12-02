import { describe, expect, it } from "vitest";
import {
  ATTACHMENT_MAX_COUNT,
  attachmentPath,
  imageSignatureMatches,
  ownsAttachmentPath,
  validateAttachment,
} from "@/lib/chat/attachments";

describe("V5 attachment contract", () => {
  it("limits each image to 1 through 5242880 bytes", () => {
    expect(validateAttachment("image/png", 1)).toBeNull();
    expect(validateAttachment("image/png", 5_242_880)).toBeNull();
    expect(validateAttachment("image/png", 0)).not.toBeNull();
    expect(validateAttachment("image/png", 5_242_881)).not.toBeNull();
  });
  it("supports exactly PNG JPEG WebP and GIF", () => {
    for (const mime of ["image/png", "image/jpeg", "image/webp", "image/gif"])
      expect(validateAttachment(mime, 100)).toBeNull();
    expect(validateAttachment("image/svg+xml", 100)).not.toBeNull();
    expect(validateAttachment("application/pdf", 100)).not.toBeNull();
  });
  it("retains the four-image database contract", () => {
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
