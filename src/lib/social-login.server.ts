import {
  parseProviderAvailability,
  socialProviders,
  type ProviderAvailability,
} from "./social-login";

export async function readProviderAvailability(): Promise<ProviderAvailability> {
  const url = import.meta.env["VITE_SUPABASE_URL"] || process.env["SUPABASE_URL"];
  const key =
    import.meta.env["VITE_SUPABASE_PUBLISHABLE_KEY"] || process.env["SUPABASE_PUBLISHABLE_KEY"];
  const unavailable: ProviderAvailability = {
    checked: false,
    callbackUrl: null,
    providers: socialProviders.map((id) => ({ id, enabled: false })),
  };
  if (!url || !key) return unavailable;
  try {
    const response = await fetch(new URL("/auth/v1/settings", url), {
      headers: { apikey: key },
      cache: "no-store",
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) return unavailable;
    return parseProviderAvailability(await response.json(), url);
  } catch {
    return unavailable;
  }
}
