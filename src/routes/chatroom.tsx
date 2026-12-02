import { createFileRoute } from "@tanstack/react-router";

import { YaarzoChat } from "@/components/chat/yaarzo-screen";

export const Route = createFileRoute("/chatroom")({
  head: () => ({
    meta: [
      { title: "Yaarzo Chatroom — Community Space" },
      { name: "description", content: "Explore the Yaarzo community chatroom and social spaces." },
      { property: "og:title", content: "Yaarzo Chatroom — Community Space" },
      {
        property: "og:description",
        content: "Explore the Yaarzo community chatroom and social spaces.",
      },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: YaarzoChat,
});
