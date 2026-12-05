# Kit: macOS smoke test

1. Run `make install`; check that the icon appears in the menu bar and that there is no Dock icon. Grant Accessibility access to test pasting.
2. In TextEdit, copy 11 different plain-text strings in sequence, waiting about a second between copies. Press ⌥ Space: the panel should open in the center of the display containing the pointer and show the 10 most recent entries with their dates and times. Check light and dark appearance, multiline text, arrow keys, and Esc.
3. In TextEdit, place the cursor somewhere new, open the panel, select an older entry, and press Enter. The full text should be pasted into TextEdit; the history should remain unchanged. Copy the same text manually: the entry should move to the top without creating a duplicate.
4. Restart Kit, then run `make install` again: check that history is preserved, the app restarts, pasting still works, and the Launch at Login setting is retained. To test launch at login, log out and back in.
5. If a password manager is available, use test data only: its concealed clipboard entry should not appear in history. A password that the source app does not mark as sensitive may go undetected; the filter is not a guarantee.
6. Observe Kit in Activity Monitor for a minute without copying anything and with the panel closed. Resource usage measurements depend on the system.
