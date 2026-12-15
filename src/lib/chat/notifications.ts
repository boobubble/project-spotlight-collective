// Browser notifications + favicon badge for unread messages.

export function requestNotificationPermission(): Promise<boolean> {
  if (typeof window === "undefined" || !("Notification" in window)) {
    return Promise.resolve(false);
  }
  if (Notification.permission === "granted") return Promise.resolve(true);
  if (Notification.permission === "denied") return Promise.resolve(false);
  return Notification.requestPermission().then((p) => p === "granted");
}

export function showNotification(title: string, options?: NotificationOptions) {
  if (typeof window === "undefined" || !("Notification" in window)) return;
  if (Notification.permission !== "granted") return;
  new Notification(title, options);
}

// Favicon badge using canvas.
let faviconBadgeTimeout: ReturnType<typeof setTimeout> | null = null;

export function setFaviconBadge(count: number) {
  if (typeof document === "undefined" || typeof HTMLCanvasElement === "undefined") return;
  if (faviconBadgeTimeout !== null) clearTimeout(faviconBadgeTimeout);

  const canvas = document.createElement("canvas");
  canvas.width = 32;
  canvas.height = 32;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;

  const img = document.createElement("img");
  img.crossOrigin = "anonymous";
  img.src = "/favicon.ico";
  img.onload = () => {
    ctx.drawImage(img, 0, 0, 32, 32);
    if (count > 0) {
      // Red badge with white number.
      ctx.fillStyle = "#ef4444";
      ctx.beginPath();
      ctx.arc(24, 8, 8, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = "#ffffff";
      ctx.font = "bold 12px sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText(count.toString(), 24, 8);
    }
    const link = document.querySelector('link[rel="icon"]') as HTMLLinkElement;
    if (link) link.href = canvas.toDataURL("image/png");
    faviconBadgeTimeout = setTimeout(() => {
      link.href = "/favicon.ico";
    }, 300_000); // reset after 5 minutes
  };
}

export function resetFaviconBadge() {
  if (typeof document === "undefined") return;
  if (faviconBadgeTimeout !== null) clearTimeout(faviconBadgeTimeout);
  const link = document.querySelector('link[rel="icon"]') as HTMLLinkElement;
  if (link) link.href = "/favicon.ico";
}
