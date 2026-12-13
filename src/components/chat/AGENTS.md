# Chat presentation
- Keep the chat viewport a min-height-zero flex column and its central pane unrestricted in width; optional sidebars alone consume horizontal space.
- Chatroom viewport sizing follows visualViewport only after mount, with safe-area insets and independently scrolling history; never change transport or authorization to fix layout.
- Verify sessions before rendering public entry destinations; redirect only entry pages, never valid deep links. Keep public login separate from signup-only chat controls and clear private queries before registered logout replaces history with the public homepage.
- Mobile Chatrooms use one room-aware header with secondary controls in a popover; desktop presentation is unchanged, and viewport resizing follows the bottom only for readers already there.
