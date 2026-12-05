# Kit: macOS smoke test

1. Run `make install`; check that the icon appears in the menu bar and that there is no Dock icon. Grant Accessibility access to test pasting.
2. In TextEdit, copy 11 different plain-text strings in sequence, waiting about a second between copies. Press ⌥ Space: the panel should open in the center of the display containing the pointer and show the 10 most recent entries with their dates and times. Check light and dark appearance, multiline text, arrow keys, and Esc.
3. In TextEdit, place the cursor somewhere new, open the panel, select an older entry, and press Enter. The full text should be pasted into TextEdit; the history should remain unchanged. Copy the same text manually: the entry should move to the top without creating a duplicate.
4. Restart Kit, then run `make install` again: check that history is preserved, the app restarts, pasting still works, and the Launch at Login setting is retained. To test launch at login, log out and back in.
5. If a password manager is available, use test data only: its concealed clipboard entry should not appear in history. A password that the source app does not mark as sensitive may go undetected; the filter is not a guarantee.
6. Observe Kit in Activity Monitor for a minute without copying anything and with the panel closed. Resource usage measurements depend on the system.

## Window Switcher

1. With Accessibility denied, press ⌥ Tab and check that Kit shows how to grant access. Grant it, reopen, and check that ⌘ Tab still opens the native app switcher.
2. Open two differently named TextEdit documents and two windows in another app. Press ⌥ Tab from a document. Type part of a title and an app name without clicking first. Confirm only matching windows remain, identical titles remain distinct, and an unmatched query shows an empty state without switching apps.
3. Clear the query, use ↑/↓ and repeated ⌥ Tab (or ⌥ ⇧ Tab), and press Enter. Confirm that the exact selected window is frontmost, not just its app. Try a minimized window. Check Esc restores the source app and clicking away does not steal focus back.
4. With two displays, put different windows on each. Check the switcher opens on the pointer's display, both displays are listed, and ←/→ jumps between groups. Check ↑/↓ also traverses groups. Move a window across the boundary and reopen; the window should appear under the display containing most of it.
5. Check native text editing, a non-Latin search, and input method candidate handling. Open the clipboard picker and the window switcher in succession and verify only one is visible. Check clipboard pasting still works after a window switch.
6. If ⌥ Tab is in use, verify Window Switcher remains reachable through Kit's menu. Try other Spaces/full-screen windows for app-specific Accessibility limitations; don't treat this as guaranteed support.
