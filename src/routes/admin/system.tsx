import { createFileRoute } from "@tanstack/react-router";
import { AdminWorkbench } from "@/components/social/admin-workspace";
export const Route = createFileRoute("/admin/system")({
  head: () => ({
    meta: [
      { title: "System Health — Yaarzo Admin" },
      {
        name: "description",
        content: "Internal Yaarzo system health administration and account-authorized operations.",
      },
      { property: "og:title", content: "System Health — Yaarzo Admin" },
      {
        property: "og:description",
        content: "Internal Yaarzo system health administration and account-authorized operations.",
      },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
      { name: "robots", content: "noindex, nofollow" },
      { name: "googlebot", content: "noindex, nofollow" },
    ],
  }),
  component: AdminPage,
});
function AdminPage() {
  return <AdminWorkbench section="system" title="System Health" />;
}
