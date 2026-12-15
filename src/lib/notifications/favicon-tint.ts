import { alertPixel } from "./notification-state";

/** Recolours the active favicon red in the browser; the stored favicon and the logo are untouched. */
export async function alertFaviconUrl(href: string): Promise<string> {
  const image = new Image();
  image.src = href;
  await image.decode();
  const size = Math.max(image.naturalWidth, 16);
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = size;
  const context = canvas.getContext("2d");
  if (!context) throw new Error("canvas unavailable");
  context.drawImage(image, 0, 0, size, size);
  const pixels = context.getImageData(0, 0, size, size);
  const data = pixels.data;
  for (let at = 0; at < data.length; at += 4) {
    const [r, g, b] = alertPixel(data[at] ?? 0, data[at + 1] ?? 0, data[at + 2] ?? 0);
    data[at] = r;
    data[at + 1] = g;
    data[at + 2] = b;
  }
  context.putImageData(pixels, 0, 0);
  return canvas.toDataURL("image/png");
}
